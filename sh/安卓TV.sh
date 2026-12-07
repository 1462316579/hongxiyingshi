#!/usr/bin/env bash
# 安卓 TV 端 (原生 Android TV) 打包脚本
# 用法: ./sh/安卓TV.sh [release|debug]
#   release - 生成签名 release APK (默认)
#   debug   - 生成 debug APK
#
# 环境要求:
#   - JDK 17+
#   - Android SDK (ANDROID_HOME 或 ANDROID_SDK_ROOT)
#   - 签名(release): lib/tv/key.properties + keystore 文件
#     或环境变量 ANDROID_KEY_ALIAS / ANDROID_KEY_PASSWORD /
#     ANDROID_KEYSTORE_PATH / ANDROID_KEYSTORE_PASSWORD
#
# 混淆: release 已启用 R8 minify + shrinkResources，规则见
#       lib/tv/app/proguard-rules.pro。

set -euo pipefail

# Flutter 国内镜像（可在外部覆盖）
export PUB_HOSTED_URL="${PUB_HOSTED_URL:-https://pub.flutter-io.cn}"
export FLUTTER_STORAGE_BASE_URL="${FLUTTER_STORAGE_BASE_URL:-https://storage.flutter-io.cn}"


SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
APP_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
TV_DIR="$APP_DIR/lib/tv"

TARGET="${1:-release}"

if [[ ! -d "$TV_DIR" ]]; then
  echo "未找到 TV 项目目录: $TV_DIR" >&2
  exit 1
fi

cd "$TV_DIR"

# 可选: 自动探测常见 JDK/Android SDK 位置（不覆盖已设置的环境变量）
if [[ -z "${JAVA_HOME:-}" ]]; then
  for jdk in /usr/lib/jvm/jdk-17* /usr/lib/jvm/java-17*; do
    if [[ -d "$jdk" ]]; then export JAVA_HOME="$jdk"; break; fi
  done
fi
if [[ -z "${ANDROID_HOME:-}" && -z "${ANDROID_SDK_ROOT:-}" ]]; then
  for sdk in "$HOME/.local/share/android-sdk" "$HOME/Android/Sdk"; do
    if [[ -d "$sdk" ]]; then export ANDROID_HOME="$sdk"; break; fi
  done
fi

echo "==> JAVA_HOME=${JAVA_HOME:-<unset>}"
echo "==> ANDROID_HOME=${ANDROID_HOME:-${ANDROID_SDK_ROOT:-<unset>}}"

case "$TARGET" in
  release)
    echo "==> ./gradlew :app:assembleRelease"
    ./gradlew :app:assembleRelease
    echo "==> APK: lib/tv/app/build/outputs/apk/release/app-release.apk"
    ;;
  debug)
    echo "==> ./gradlew :app:assembleDebug"
    ./gradlew :app:assembleDebug
    echo "==> APK: lib/tv/app/build/outputs/apk/debug/app-debug.apk"
    ;;
  *)
    echo "未知目标: $TARGET (支持: release|debug)" >&2
    exit 1
    ;;
esac

echo "==> 完成"
