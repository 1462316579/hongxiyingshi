#!/usr/bin/env bash
# 安卓端 (Flutter Android) 打包脚本
# 用法: ./sh/安卓.sh [apk|aab|all]
#   apk  - 生成 release APK (默认)
#   aab  - 生成 release AAB (Google Play)
#   all  - 同时生成 APK 和 AAB
#
# 环境要求:
#   - Flutter SDK (stable)
#   - Android SDK + ANDROID_HOME/ANDROID_SDK_ROOT
#   - JDK 17+
#   - 签名: android/key.properties 或环境变量 ANDROID_KEY_ALIAS /
#     ANDROID_KEY_PASSWORD / ANDROID_KEYSTORE_PATH / ANDROID_KEYSTORE_PASSWORD
#
# 混淆: 已启用 Dart --obfuscate 与 Android R8(minify+shrinkResources)。
#       符号文件输出到 build/symbols/android/，请妥善保存用于崩溃还原。

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
cd "$APP_DIR"

TARGET="${1:-apk}"
# 可通过环境变量覆盖后端地址，例如:
#   API_BASE_URL="https://your-domain.com/api" ./sh/安卓.sh apk
API_BASE_URL="${API_BASE_URL:-}"

DART_DEFINES=()
if [[ -n "$API_BASE_URL" ]]; then
  DART_DEFINES+=(--dart-define="API_BASE_URL=$API_BASE_URL")
fi

COMMON_ARGS=(
  --release
  --obfuscate
  --split-debug-info=build/symbols/android
  "${DART_DEFINES[@]}"
)

echo "==> flutter pub get"
flutter pub get

build_apk() {
  echo "==> flutter build apk ${COMMON_ARGS[*]}"
  flutter build apk "${COMMON_ARGS[@]}"
  echo "==> APK: build/app/outputs/flutter-apk/app-release.apk"
}

build_aab() {
  echo "==> flutter build appbundle ${COMMON_ARGS[*]}"
  flutter build appbundle "${COMMON_ARGS[@]}"
  echo "==> AAB: build/app/outputs/bundle/release/app-release.aab"
}

case "$TARGET" in
  apk) build_apk ;;
  aab) build_aab ;;
  all) build_apk; build_aab ;;
  *)
    echo "未知目标: $TARGET (支持: apk|aab|all)" >&2
    exit 1
    ;;
esac

echo "==> 完成"
