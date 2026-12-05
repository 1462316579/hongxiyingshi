#!/usr/bin/env bash
# macOS 端 (Flutter macOS Desktop) 打包脚本
# 用法: ./sh/macOS.sh [dmg|zip|all]
#
# 环境要求:
#   - Flutter SDK (stable, macOS desktop enabled)
#   - Xcode + Command Line Tools
#   - fastforge: dart pub global activate fastforge
#
# 混淆: 通过 fastforge 传递 --obfuscate 与 --split-debug-info。
#       符号文件输出到 build/symbols/macos/，请妥善保存用于崩溃还原。

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$APP_DIR"

TARGET="${1:-dmg}"
API_BASE_URL="${API_BASE_URL:-}"

export PATH="$PATH:$HOME/.pub-cache/bin"

SYMBOL_DIR="build/symbols/macos"
mkdir -p "$SYMBOL_DIR"

if ! command -v fastforge >/dev/null 2>&1; then
  echo "==> 未找到 fastforge，尝试安装..."
  dart pub global activate fastforge
  export PATH="$PATH:$HOME/.pub-cache/bin"
fi

echo "==> flutter pub get"
flutter pub get

case "$TARGET" in
  dmg|zip) TARGETS="$TARGET" ;;
  all) TARGETS="dmg,zip" ;;
  *) echo "未知目标: $TARGET (支持: dmg|zip|all)" >&2; exit 1 ;;
esac

EXTRA_ARGS=(--flutter-build-args "obfuscate,split-debug-info=$SYMBOL_DIR")
if [[ -n "$API_BASE_URL" ]]; then
  EXTRA_ARGS+=(--build-dart-define="API_BASE_URL=$API_BASE_URL")
fi

echo "==> fastforge package --platform macos --targets $TARGETS"
fastforge package --platform macos --targets "$TARGETS" --no-version-check "${EXTRA_ARGS[@]}"

echo "==> 产物目录: dist/"
echo "==> 符号目录: $SYMBOL_DIR (请妥善保存)"
