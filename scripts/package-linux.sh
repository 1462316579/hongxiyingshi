#!/usr/bin/env bash
set -euo pipefail

# 本地打包 Linux（deb/rpm/appimage/tar.gz/zip）
# 用法：在 maccms10-app 目录执行：bash scripts/package-linux.sh

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

export PUB_HOSTED_URL="${PUB_HOSTED_URL:-https://mirrors.tuna.tsinghua.edu.cn/dart-pub}"
export FLUTTER_STORAGE_BASE_URL="${FLUTTER_STORAGE_BASE_URL:-https://storage.flutter-io.cn}"
export PATH="$PATH:$HOME/.pub-cache/bin"

ARCH="$(uname -m)"
case "$ARCH" in
  x86_64|amd64) ARCH_NAME="x64" ;;
  aarch64|arm64) ARCH_NAME="arm64" ;;
  *) ARCH_NAME="$ARCH" ;;
esac

echo "==> Flutter deps"
flutter pub get
flutter config --enable-linux-desktop

echo "==> Build Linux release ($ARCH_NAME)"
flutter build linux --release

mkdir -p dist

BUNDLE_DIR="build/linux/${ARCH_NAME}/release/bundle"
if [ ! -d "$BUNDLE_DIR" ]; then
  # 兼容某些环境输出目录
  BUNDLE_DIR="$(find build/linux -maxdepth 3 -type d -name bundle | head -n 1 || true)"
fi
if [ -z "$BUNDLE_DIR" ] || [ ! -d "$BUNDLE_DIR" ]; then
  echo "bundle not found" >&2
  exit 1
fi

echo "==> Generic packages"
tar -C "$(dirname "$BUNDLE_DIR")" -czf "dist/idsfun-linux-${ARCH_NAME}.tar.gz" "$(basename "$BUNDLE_DIR")"
rm -f "dist/idsfun-linux-${ARCH_NAME}.zip"
if command -v zip >/dev/null 2>&1; then
  (cd "$(dirname "$BUNDLE_DIR")" && zip -qry "$ROOT_DIR/dist/idsfun-linux-${ARCH_NAME}.zip" "$(basename "$BUNDLE_DIR")")
else
  python3 - "$BUNDLE_DIR" "$ROOT_DIR/dist/idsfun-linux-${ARCH_NAME}.zip" <<'PYZIP'
import os, zipfile, sys
root = sys.argv[1]
out = sys.argv[2]
base = os.path.basename(root)
with zipfile.ZipFile(out, 'w', zipfile.ZIP_DEFLATED) as z:
    for dp, _, fns in os.walk(root):
        for fn in fns:
            full = os.path.join(dp, fn)
            rel = os.path.join(base, os.path.relpath(full, root))
            z.write(full, rel)
print('zip created:', out)
PYZIP
fi

echo "==> Install fastforge (if needed)"
if ! command -v fastforge >/dev/null 2>&1; then
  dart pub global activate fastforge
fi

echo "==> deb/rpm/appimage (best effort)"
fastforge package --platform linux --targets deb --skip-clean || echo "deb package failed"
fastforge package --platform linux --targets rpm --skip-clean || echo "rpm package failed"
fastforge package --platform linux --targets appimage --skip-clean || echo "appimage package failed"

echo "==> dist"
ls -lh dist/
