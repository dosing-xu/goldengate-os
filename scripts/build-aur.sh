#!/usr/bin/env bash
# ============================================================================
# GoldenGate OS — 构建第三方中文应用（AUR 二进制重打包配方）
#
# 产出（安装到 ISO 的 /opt/goldengate/aurpkgs，Live 与安装到硬盘时本地安装）：
#   - WPS Office 12（wps-office + wps-office-mime，金山官方 Linux 原生版）
#   - 微信 Linux 版 4.x（wechat-universal-bwrap，腾讯官方 Linux 原生版）
#   - QQ Linux 版 3.x（linuxqq，腾讯官方 Linux 原生版）
#
# 用法（需要 Arch Linux / archlinux 容器 + root）：
#   sudo bash scripts/build-aur.sh [输出目录]
# ============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${1:-$ROOT/iso/profile/airootfs/opt/goldengate/aurpkgs}"

if [[ "$(id -u)" -ne 0 ]]; then
  echo "build-aur.sh 需要 root 权限（makepkg 需要普通用户，脚本会自动创建 builder 用户）" >&2
  exit 1
fi

echo "==> [1/4] 准备 AUR 构建环境"
# 构建工具 + 三款应用的运行时依赖（一次性装进构建容器，makepkg 使用 --nodeps 离线打包）
pacman -Syu --noconfirm --needed \
  base-devel sudo file git curl libarchive xz zstd patchelf dpkg desktop-file-utils \
  fontconfig xorg-mkfontscale libxrender shared-mime-info xdg-utils glu sdl2 \
  hicolor-icon-theme libxss sqlite libtool libxslt libjpeg-turbo cups pango \
  at-spi2-core bubblewrap flatpak-xdg-utils pipewire-jack libpulse libxcomposite \
  libxdamage libxkbcommon-x11 libxrandr xcb-util-image xcb-util-keysyms \
  xcb-util-renderutil xcb-util-wm xdg-desktop-portal xdg-user-dirs \
  nss alsa-lib gtk3 gjs openjpeg2 openslide libayatana-appindicator >/dev/null
if ! id builder >/dev/null 2>&1; then
  useradd -m -s /bin/bash builder
fi
echo 'builder ALL=(ALL) NOPASSWD: ALL' >/etc/sudoers.d/90-goldengate-builder
chmod 440 /etc/sudoers.d/90-goldengate-builder

BUILD_ROOT=/tmp/gg-aur-build
REPO_DIR="$BUILD_ROOT/repo"
rm -rf "$BUILD_ROOT"
mkdir -p "$REPO_DIR" "$BUILD_ROOT/src"
chown -R builder:builder "$BUILD_ROOT"

# 逐个从 AUR 拉取 PKGBUILD，由普通用户 makepkg 下载厂商官方安装包并重打包
build_aur() {
  local pkg="$1"
  echo "==> 构建 AUR 包: $pkg"
  local dir="$BUILD_ROOT/src/$pkg"
  git clone --depth 1 "https://aur.archlinux.org/${pkg}.git" "$dir"
  chown -R builder:builder "$dir"
  (
    cd "$dir"
    runuser -u builder -- env \
      HOME=/home/builder \
      WECHAT_ALIAS_ICON=yes \
      PKGDEST="$REPO_DIR" \
      makepkg -d -f --noconfirm --noprogressbar --cleanbuild --clean
  )
  # 每构建完一个就清理源码/中间文件，节约 runner 磁盘
  rm -rf "$dir"
}

echo "==> [2/4] 构建 WPS Office / 微信 / QQ"
build_aur wps-office
build_aur linuxqq
build_aur wechat-universal-bwrap

echo "==> [3/4] 校验产物"
mkdir -p "$OUT"
rm -f "$OUT"/*.pkg.tar.zst
cp -f "$REPO_DIR"/*.pkg.tar.zst "$OUT"/
ls -lh "$OUT"

for expect in wps-office- linuxqq- wechat-universal-bwrap-; do
  if ! ls "$OUT"/${expect}*.pkg.tar.zst >/dev/null 2>&1; then
    echo "缺少预期的第三方应用包: $expect" >&2
    exit 1
  fi
done

echo "==> [4/4] 清理构建缓存"
rm -rf "$BUILD_ROOT" /var/cache/pacman/pkg/*
echo "第三方应用打包完成：$(ls "$OUT"/*.pkg.tar.zst | wc -l) 个包 -> $OUT"