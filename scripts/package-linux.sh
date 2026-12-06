#!/usr/bin/env bash
set -euo pipefail

# 本地打包 Linux 安装包（deb/rpm/appimage）
# 用法：
#   bash scripts/package-linux.sh                 # 打包当前主机架构
#   bash scripts/package-linux.sh all             # 尝试打包所有支持架构（x64/arm64）
#   bash scripts/package-linux.sh x64             # 仅打包 x64
#   bash scripts/package-linux.sh arm64           # 仅打包 arm64
#   bash scripts/package-linux.sh all --targets deb,rpm,appimage
#
# 说明：
# - Flutter Linux 桌面目前支持 x64 / arm64。
# - Linux 桌面构建不支持跨架构交叉编译；非本机架构需要在对应架构主机/容器上执行。

ROOT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT_DIR"

export PUB_HOSTED_URL="${PUB_HOSTED_URL:-https://mirrors.tuna.tsinghua.edu.cn/dart-pub}"
export FLUTTER_STORAGE_BASE_URL="${FLUTTER_STORAGE_BASE_URL:-https://storage.flutter-io.cn}"
export PATH="$PATH:$HOME/.pub-cache/bin"

SUPPORTED_ARCHES=(x64 arm64)
TARGETS_CSV="deb,rpm,appimage"
ARCH_ARG="host"

usage() {
  cat <<'EOF'
Usage: bash scripts/package-linux.sh [host|all|x64|arm64|x64,arm64] [--targets deb,rpm,appimage]

Examples:
  bash scripts/package-linux.sh
  bash scripts/package-linux.sh all
  bash scripts/package-linux.sh x64 --targets deb
  bash scripts/package-linux.sh arm64 --targets deb,rpm
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    host|all|x64|arm64|amd64|aarch64|arm64v8)
      ARCH_ARG="$1"
      shift
      ;;
    x64,arm64|arm64,x64)
      ARCH_ARG="all"
      shift
      ;;
    --targets)
      TARGETS_CSV="${2:-}"
      shift 2
      ;;
    --targets=*)
      TARGETS_CSV="${1#*=}"
      shift
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      echo "Unknown argument: $1" >&2
      usage
      exit 2
      ;;
  esac
done

normalize_arch() {
  case "$1" in
    x86_64|amd64|x64) echo "x64" ;;
    aarch64|arm64|arm64v8) echo "arm64" ;;
    *) echo "$1" ;;
  esac
}

HOST_ARCH="$(normalize_arch "$(uname -m)")"
VERSION="$(grep '^version:' pubspec.yaml | head -n1 | awk '{print $2}' | tr -d '\r')"
VERSION="${VERSION:-0.0.0}"

if [[ "$ARCH_ARG" == "host" ]]; then
  ARCHES=("$HOST_ARCH")
elif [[ "$ARCH_ARG" == "all" ]]; then
  ARCHES=("${SUPPORTED_ARCHES[@]}")
else
  IFS=',' read -r -a ARCHES <<< "$ARCH_ARG"
  for i in "${!ARCHES[@]}"; do
    ARCHES[$i]="$(normalize_arch "${ARCHES[$i]}")"
  done
fi

IFS=',' read -r -a TARGETS <<< "$TARGETS_CSV"
for i in "${!TARGETS[@]}"; do
  TARGETS[$i]="$(echo "${TARGETS[$i]}" | tr '[:upper:]' '[:lower:]' | xargs)"
done

contains_target() {
  local needle="$1"
  for t in "${TARGETS[@]}"; do
    [[ "$t" == "$needle" ]] && return 0
  done
  return 1
}

echo "==> Host arch: $HOST_ARCH"
echo "==> Version: $VERSION"
echo "==> Target arches: ${ARCHES[*]}"
echo "==> Targets: ${TARGETS[*]}"

echo "==> Flutter deps"
flutter pub get
flutter config --enable-linux-desktop

echo "==> Install fastforge (if needed)"
if ! command -v fastforge >/dev/null 2>&1; then
  dart pub global activate fastforge
fi

mkdir -p dist

copy_outputs() {
  local arch="$1"
  local out_dir="dist/linux-$arch"
  mkdir -p "$out_dir"

  # 复制 fastforge 产物并补充带架构名的副本
  while IFS= read -r f; do
    [[ -z "$f" ]] && continue
    base="$(basename "$f")"
    src_path="$(realpath "$f")"
    dst_path="$(realpath -m "dist/$base")"
    if [[ "$src_path" != "$dst_path" ]]; then
      cp -f "$f" "dist/$base"
    fi
    case "$f" in
      *.deb)
        target="$out_dir/宏曦影视-${VERSION}-linux-${arch}.deb"
        ;;
      *.rpm)
        target="$out_dir/宏曦影视-${VERSION}-linux-${arch}.rpm"
        ;;
      *.AppImage)
        target="$out_dir/宏曦影视-${VERSION}-linux-${arch}.AppImage"
        ;;
      *)
        target=""
        ;;
    esac
    if [[ -n "$target" ]]; then
      target_path="$(realpath -m "$target")"
      if [[ "$src_path" != "$target_path" ]]; then
        cp -f "$f" "$target"
      fi
    fi
  done < <(find dist -maxdepth 2 -type f \( -name '*.deb' -o -name '*.rpm' -o -name '*.AppImage' \) | sort)
}

FAILED_ARCHES=()
BUILT_ARCHES=()

for ARCH in "${ARCHES[@]}"; do
  ARCH="$(normalize_arch "$ARCH")"
  echo ""
  echo "========== Linux package: $ARCH =========="

  if [[ "$ARCH" != "x64" && "$ARCH" != "arm64" ]]; then
    echo "!! $ARCH 不是 Flutter Linux 官方已支持架构（官方支持: x64 arm64）。将仅在本机架构匹配时尝试构建。" >&2
  fi

  if [[ "$ARCH" != "$HOST_ARCH" ]]; then
    echo "!! Skip $ARCH: 当前主机是 $HOST_ARCH，Flutter Linux 暂不支持跨架构交叉编译。" >&2
    echo "   请在 $ARCH 主机/容器上执行：bash scripts/package-linux.sh $ARCH --targets $TARGETS_CSV" >&2
    FAILED_ARCHES+=("$ARCH(needs-$ARCH-host)")
    continue
  fi

  echo "==> Build Linux release ($ARCH)"
  flutter build linux --release

  BUNDLE_DIR="build/linux/${ARCH}/release/bundle"
  if [[ ! -d "$BUNDLE_DIR" ]]; then
    BUNDLE_DIR="$(find build/linux -maxdepth 3 -type d -name bundle | head -n 1 || true)"
  fi
  if [[ -z "$BUNDLE_DIR" || ! -d "$BUNDLE_DIR" ]]; then
    echo "bundle not found for $ARCH" >&2
    FAILED_ARCHES+=("$ARCH(bundle-missing)")
    continue
  fi
  echo "==> Bundle: $BUNDLE_DIR"

  if contains_target deb; then
    echo "==> package deb ($ARCH)"
    fastforge package --platform linux --targets deb --skip-clean || echo "deb package failed ($ARCH)"
  fi
  if contains_target rpm; then
    echo "==> package rpm ($ARCH)"
    fastforge package --platform linux --targets rpm --skip-clean || echo "rpm package failed ($ARCH)"
  fi
  if contains_target appimage; then
    echo "==> package appimage ($ARCH)"
    fastforge package --platform linux --targets appimage --skip-clean || echo "appimage package failed ($ARCH)"
  fi

  copy_outputs "$ARCH"
  BUILT_ARCHES+=("$ARCH")
done

echo ""
echo "==> Built arches: ${BUILT_ARCHES[*]:-none}"
if [[ ${#FAILED_ARCHES[@]} -gt 0 ]]; then
  echo "==> Skipped/failed arches: ${FAILED_ARCHES[*]}" >&2
fi

echo "==> dist outputs"
find dist -maxdepth 3 -type f \( -name '*.deb' -o -name '*.rpm' -o -name '*.AppImage' \) | sort

# 兼容旧路径：x64 构建时保留固定命名副本
if [[ " ${BUILT_ARCHES[*]} " == *" x64 "* ]]; then
  if [[ -f "dist/linux-x64/宏曦影视-${VERSION}-linux-x64.deb" ]]; then
    : # already in place
  fi
fi
