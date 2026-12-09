#!/usr/bin/env bash
# macOS 端 (Flutter macOS Desktop) 打包脚本
# 用法: ./sh/macOS.sh [app|dmg|pkg|all|zip]
#
# 产物:
#   dist/<AppName>.app                         (app)
#   dist/<AppName>-<version>-macos.dmg         (dmg)
#   dist/<AppName>-<version>-macos.pkg         (pkg)
#
# 环境要求:
#   - macOS + Xcode + Command Line Tools
#   - Flutter SDK (启用 macOS desktop: flutter config --enable-macos-desktop)
#   - 可选: fastforge (仅 zip 目标需要): dart pub global activate fastforge
#
# 可选环境变量:
#   API_BASE_URL=https://api.example.com
#   NO_CODESIGN=1    # 构建时传 --no-codesign（CI/无证书场景）

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$APP_DIR"

TARGET="${1:-all}"
API_BASE_URL="${API_BASE_URL:-}"
NO_CODESIGN="${NO_CODESIGN:-0}"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "错误: macOS 打包必须在 macOS 上运行（当前: $(uname -s)）。" >&2
  echo "请在 Mac 上执行: bash sh/macOS.sh $TARGET" >&2
  exit 1
fi

export PATH="$PATH:$HOME/.pub-cache/bin"

SYMBOL_DIR="build/symbols/macos"
mkdir -p "$SYMBOL_DIR" dist

VERSION_LINE="$(grep '^version:' pubspec.yaml | head -n1 | awk '{print $2}' | tr -d '\r')"
FULL_VERSION="${VERSION_LINE:-1.0.0+1}"
MARKETING_VERSION="${FULL_VERSION%%+*}"
BUILD_NUMBER="${FULL_VERSION#*+}"
if [[ "$BUILD_NUMBER" == "$FULL_VERSION" ]]; then
  BUILD_NUMBER="1"
fi

APP_NAME="$(awk -F'= *' '/^PRODUCT_NAME[[:space:]]*=/{print $2; exit}' macos/Runner/Configs/AppInfo.xcconfig | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
BUNDLE_ID="$(awk -F'= *' '/^PRODUCT_BUNDLE_IDENTIFIER[[:space:]]*=/{print $2; exit}' macos/Runner/Configs/AppInfo.xcconfig | sed 's/^[[:space:]]*//;s/[[:space:]]*$//')"
APP_NAME="${APP_NAME:-app}"
BUNDLE_ID="${BUNDLE_ID:-com.example.app}"

usage() {
  cat <<'EOF'
Usage: bash sh/macOS.sh [app|dmg|pkg|zip|all]

Targets:
  app   仅构建并导出 .app
  dmg   构建并打包 .dmg（含 /Applications 拖拽安装）
  pkg   构建并打包 .pkg（pkgbuild 组件安装包）
  zip   通过 fastforge 打包 zip
  all   生成 .app + .dmg + .pkg（默认）
EOF
}

contains_target() {
  local needle="$1"
  shift
  for t in "$@"; do
    [[ "$t" == "$needle" ]] && return 0
  done
  return 1
}

case "$TARGET" in
  app) TARGETS=(app) ;;
  dmg) TARGETS=(app dmg) ;;
  pkg) TARGETS=(app pkg) ;;
  zip) TARGETS=(zip) ;;
  all) TARGETS=(app dmg pkg) ;;
  -h|--help) usage; exit 0 ;;
  *) echo "未知目标: $TARGET (支持: app|dmg|pkg|zip|all)" >&2; usage; exit 1 ;;
esac

echo "==> App: $APP_NAME"
echo "==> Bundle ID: $BUNDLE_ID"
echo "==> Version: $MARKETING_VERSION ($BUILD_NUMBER)"
echo "==> Targets: ${TARGETS[*]}"

need_flutter_build=false
for t in "${TARGETS[@]}"; do
  if [[ "$t" == "app" || "$t" == "dmg" || "$t" == "pkg" ]]; then
    need_flutter_build=true
    break
  fi
done

if $need_flutter_build; then
  echo "==> flutter pub get"
  flutter pub get
  flutter config --enable-macos-desktop >/dev/null

  BUILD_ARGS=(build macos --release --obfuscate "--split-debug-info=$SYMBOL_DIR")
  if [[ -n "$API_BASE_URL" ]]; then
    BUILD_ARGS+=("--dart-define=API_BASE_URL=$API_BASE_URL")
  fi
  if [[ "$NO_CODESIGN" == "1" ]]; then
    BUILD_ARGS+=(--no-codesign)
  fi

  echo "==> flutter ${BUILD_ARGS[*]}"
  flutter "${BUILD_ARGS[@]}"
fi

APP_PATH=""
find_app() {
  local candidate="build/macos/Build/Products/Release/${APP_NAME}.app"
  if [[ -d "$candidate" ]]; then
    APP_PATH="$candidate"
    return 0
  fi
  candidate="$(find build/macos/Build/Products/Release -maxdepth 1 -type d -name '*.app' | head -n 1 || true)"
  if [[ -n "$candidate" && -d "$candidate" ]]; then
    APP_PATH="$candidate"
    return 0
  fi
  return 1
}

if $need_flutter_build; then
  if ! find_app; then
    echo "错误: 未找到构建产物 .app（build/macos/Build/Products/Release/*.app）" >&2
    exit 1
  fi
  echo "==> Built app: $APP_PATH"
fi

DIST_APP="dist/${APP_NAME}.app"
DMG_PATH="dist/${APP_NAME}-${MARKETING_VERSION}-macos.dmg"
PKG_PATH="dist/${APP_NAME}-${MARKETING_VERSION}-macos.pkg"

if contains_target app "${TARGETS[@]}"; then
  echo "==> 导出 .app -> $DIST_APP"
  rm -rf "$DIST_APP"
  ditto "$APP_PATH" "$DIST_APP"
fi

if contains_target dmg "${TARGETS[@]}"; then
  echo "==> 打包 .dmg -> $DMG_PATH"
  command -v hdiutil >/dev/null 2>&1 || { echo "错误: 未找到 hdiutil（需要 macOS Command Line Tools）" >&2; exit 1; }
  STAGE_DIR="$(mktemp -d "${TMPDIR:-/tmp}/macos-dmg.XXXXXX")"
  cleanup_stage() { rm -rf "$STAGE_DIR"; }
  trap cleanup_stage EXIT
  ditto "$APP_PATH" "$STAGE_DIR/$(basename "$APP_PATH")"
  ln -s /Applications "$STAGE_DIR/Applications"
  rm -f "$DMG_PATH"
  hdiutil create -volname "$APP_NAME" -srcfolder "$STAGE_DIR" -ov -format UDZO "$DMG_PATH"
  cleanup_stage
  trap - EXIT
fi

if contains_target pkg "${TARGETS[@]}"; then
  echo "==> 打包 .pkg -> $PKG_PATH"
  command -v pkgbuild >/dev/null 2>&1 || { echo "错误: 未找到 pkgbuild（需要 macOS Command Line Tools）" >&2; exit 1; }
  rm -f "$PKG_PATH"
  pkgbuild \
    --component "$APP_PATH" \
    --install-location /Applications \
    --identifier "$BUNDLE_ID" \
    --version "$MARKETING_VERSION" \
    "$PKG_PATH"
fi

if contains_target zip "${TARGETS[@]}"; then
  if ! command -v fastforge >/dev/null 2>&1; then
    echo "==> 未找到 fastforge，尝试安装..."
    dart pub global activate fastforge
  fi
  EXTRA_ARGS=(--flutter-build-args "obfuscate,split-debug-info=$SYMBOL_DIR")
  if [[ -n "$API_BASE_URL" ]]; then
    EXTRA_ARGS+=(--build-dart-define="API_BASE_URL=$API_BASE_URL")
  fi
  echo "==> fastforge package --platform macos --targets zip"
  fastforge package --platform macos --targets zip --no-version-check "${EXTRA_ARGS[@]}"
fi

echo ""
echo "==> 完成，产物："
ls -lah dist 2>/dev/null | sed -n '1,120p' || true
echo "==> 符号目录: $SYMBOL_DIR (请妥善保存)"
