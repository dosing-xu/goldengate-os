#!/usr/bin/env bash
# ============================================================================
# GoldenGate OS 2.0 — 获取固定版本的 Aurora 桌面包（GPL-3.0，保留作者归属）
# 用法: bash scripts/fetch-aurora.sh [输出目录]
# 产物: <输出目录>/aurora-theme.pkg.tar.zst + NOTICE.md + UPSTREAM.md
# ============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
DEST="${1:-$ROOT/iso/profile/airootfs/opt/aurora}"
VERSION="${AURORA_VERSION:-1.5.2-1}"
URL="${AURORA_PKG_URL:-https://gitlab.com/api/v4/projects/89607786/packages/generic/repo/latest/aurora-theme-${VERSION}-x86_64.pkg.tar.zst}"
SHA256="${AURORA_PKG_SHA256:-6011d7843ddc749c7aea60398c0b3daacd38b7c9afa1584260bfb3b471270f64}"
PKG="$DEST/aurora-theme.pkg.tar.zst"

mkdir -p "$DEST"
if [[ -f "$PKG" ]] && echo "$SHA256  $PKG" | sha256sum -c - >/dev/null 2>&1; then
  echo "Aurora 包已存在且校验通过: $PKG"
else
  echo "==> 下载 Aurora 桌面包 $VERSION"
  rm -f "$PKG"
  curl -fsSL --retry 3 --retry-delay 2 -o "$PKG" "$URL"
  echo "$SHA256  $PKG" | sha256sum -c -
fi
cp -f "$ROOT/third_party/aurora/NOTICE.md" "$DEST/NOTICE.md"
cp -f "$ROOT/third_party/aurora/UPSTREAM.md" "$DEST/UPSTREAM.md"
echo "Aurora 包就绪: $(du -h "$PKG" | awk '{print $1}')"
