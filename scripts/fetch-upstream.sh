#!/usr/bin/env bash
# GoldenGate OS — 下载并校验上游主题源码（固定提交，保证可复现）
# 用法: fetch-upstream.sh <目标目录>
#   WhiteSur-kde        : Plasma 桌面主题（含 WhiteSurLiquid 液态玻璃变体、Aurorae 窗口装饰、Kvantum、SDDM 主题）
#   WhiteSur-icon-theme : macOS Monterey 风格应用图标（WhiteSur）
#   MacTahoe-icon-theme : 鼠标指针（仅保留指针部分）
set -euo pipefail

DEST="${1:?用法: fetch-upstream.sh <目标目录>}"
mkdir -p "$DEST"

WHITESUR_KDE_SHA="cf4df59ce91004f7ea39358b1b8ff917d5c329f7"
WHITESUR_ICON_SHA="73d8040da51a9ed74e47c7366e7e9ff437601a5c"
MACTAHOE_ICON_SHA="839848b9a8a38a92a6936e30c4abe35cc6f2546d"

fetch_repo() {
  local name="$1" repo="$2" sha="$3"
  local target="$DEST/$name"
  if [[ -f "$target/.goldengate-sha" ]] && [[ "$(cat "$target/.goldengate-sha")" == "$sha" ]]; then
    echo "  [skip] $name 已存在且版本匹配 ($sha)"
    return 0
  fi
  rm -rf "$target"
  local tmp
  tmp="$(mktemp -d)"
  echo "  [fetch] $name @ ${sha:0:10}"
  if curl -fsSL --retry 3 --connect-timeout 20 -m 900 \
        "https://codeload.github.com/$repo/tar.gz/$sha" -o "$tmp/src.tar.gz" \
     && tar -xzf "$tmp/src.tar.gz" -C "$tmp"; then
    mv "$tmp/${repo#*/}-$sha" "$target"
  else
    echo "  [warn] tarball 下载失败，改用 git clone ..." >&2
    rm -rf "$tmp"
    git init -q "$target"
    git -C "$target" remote add origin "https://github.com/$repo.git"
    git -C "$target" fetch -q --depth 1 origin "$sha"
    git -C "$target" checkout -q FETCH_HEAD
    rm -rf "$target/.git"
  fi
  rm -rf "$tmp"
  printf '%s' "$sha" >"$target/.goldengate-sha"
}

mkdir -p "$DEST"
fetch_repo "WhiteSur-kde"        "vinceliuice/WhiteSur-kde"        "$WHITESUR_KDE_SHA"
fetch_repo "WhiteSur-icon-theme" "vinceliuice/WhiteSur-icon-theme" "$WHITESUR_ICON_SHA"
fetch_repo "MacTahoe-icon-theme" "vinceliuice/MacTahoe-icon-theme" "$MACTAHOE_ICON_SHA"

# 校验关键文件确实存在，避免上游改名导致半途失败
missing=0
for f in \
  "WhiteSur-kde/install.sh" \
  "WhiteSur-kde/plasma/desktoptheme/WhiteSurLiquid/metadata.desktop" \
  "WhiteSur-kde/plasma/desktoptheme/WhiteSurLiquid-dark/metadata.desktop" \
  "WhiteSur-kde/plasma/look-and-feel/com.github.vinceliuice.WhiteSurLiquid/metadata.json" \
  "WhiteSur-kde/plasma/look-and-feel/com.github.vinceliuice.WhiteSurLiquid-dark/metadata.json" \
  "WhiteSur-kde/Kvantum/WhiteSur/WhiteSurLiquid.kvconfig" \
  "WhiteSur-kde/Kvantum/WhiteSur/WhiteSurLiquidDark.kvconfig" \
  "WhiteSur-kde/sddm/install.sh" \
  "WhiteSur-icon-theme/install.sh" \
  "WhiteSur-icon-theme/src/apps/scalable/view-app-grid.svg" \
  "MacTahoe-icon-theme/cursors/install.sh"; do
  if [[ ! -e "$DEST/$f" ]]; then
    echo "  [缺少] $DEST/$f" >&2
    missing=1
  fi
done
[[ "$missing" -eq 0 ]] || { echo "上游主题源码不完整：$DEST" >&2; exit 1; }
echo "上游主题源码就绪：$DEST"