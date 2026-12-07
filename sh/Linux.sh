#!/usr/bin/env bash
# Linux 端 (Flutter Linux Desktop) 打包脚本
# 用法: ./sh/Linux.sh [deb|zip|tar.gz|all]
#   deb    - 仅生成 deb
#   zip    - 仅生成 zip
#   tar.gz - 仅生成 tar.gz
#   all    - 生成 deb + zip + tar.gz (默认)
#
# 环境要求:
#   - Flutter SDK (stable, Linux desktop enabled)
#   - clang, cmake, ninja-build, pkg-config, libgtk-3-dev
#   - libmpv-dev, libasound2-dev (media_kit/volume_controller 依赖)
#   - fastforge: dart pub global activate fastforge
#   - deb 打包依赖 dpkg-deb; rpm 需 rpmbuild; appimage 需 appimagetool
#
# 混淆: 通过 fastforge 传递 --obfuscate 与 --split-debug-info。
#       符号文件输出到 build/symbols/linux/，请妥善保存用于崩溃还原。

set -euo pipefail

# Flutter 国内镜像（可在外部覆盖）
export PUB_HOSTED_URL="${PUB_HOSTED_URL:-https://pub.flutter-io.cn}"
export FLUTTER_STORAGE_BASE_URL="${FLUTTER_STORAGE_BASE_URL:-https://storage.flutter-io.cn}"


SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$APP_DIR"

TARGET="${1:-all}"
API_BASE_URL="${API_BASE_URL:-}"

export PATH="$PATH:$HOME/.pub-cache/bin"

SYMBOL_DIR="build/symbols/linux"
mkdir -p "$SYMBOL_DIR"

if ! command -v fastforge >/dev/null 2>&1; then
  echo "==> 未找到 fastforge，尝试安装..."
  dart pub global activate fastforge
  export PATH="$PATH:$HOME/.pub-cache/bin"
fi

echo "==> flutter pub get"
flutter pub get

case "$TARGET" in
  deb|zip|tar.gz)
    TARGETS="$TARGET"
    ;;
  all)
    TARGETS="deb,zip,tar.gz"
    ;;
  *)
    echo "未知目标: $TARGET (支持: deb|zip|tar.gz|all)" >&2
    exit 1
    ;;
esac

EXTRA_ARGS=(--flutter-build-args "obfuscate,split-debug-info=$SYMBOL_DIR")
if [[ -n "$API_BASE_URL" ]]; then
  EXTRA_ARGS+=(--build-dart-define="API_BASE_URL=$API_BASE_URL")
fi

echo "==> fastforge package --platform linux --targets $TARGETS"
fastforge package --platform linux --targets "$TARGETS" --no-version-check "${EXTRA_ARGS[@]}"

echo "==> 产物目录: dist/"
ls -lh dist/*/ 2>/dev/null || true
echo "==> 符号目录: $SYMBOL_DIR (请妥善保存)"
