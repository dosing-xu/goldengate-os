#!/usr/bin/env bash
# GoldenGate OS — 软件包清单（Arch 官方仓库）
# shellcheck shell=bash

# 所有系统共同的基础 + 桌面软件（全部来自 Arch 官方仓库，无需 AUR）
gg_common_packages() {
  cat <<'EOF'
base
linux
linux-firmware
sudo
networkmanager
wpa_supplicant
pipewire
pipewire-pulse
pipewire-alsa
wireplumber
alsa-utils
sof-firmware
bluez
bluez-utils
plasma-meta
sddm
sddm-kcm
kvantum
qt6-tools
dolphin
konsole
kate
ark
gwenview
okular
kcalc
haruna
spectacle
xdg-desktop-portal-kde
plasma-systemmonitor
kde-gtk-config
libnotify
fastfetch
zram-generator
packagekit
firefox
firefox-i18n-zh-cn
fcitx5
fcitx5-configtool
fcitx5-gtk
fcitx5-qt
fcitx5-chinese-addons
noto-fonts
noto-fonts-cjk
noto-fonts-emoji
inter-font
ttf-jetbrains-mono
xdg-user-dirs
xdg-utils
mesa
kio-admin
gvfs
gvfs-smb
udisks2
exfatprogs
ntfs-3g
man-db
nano
vim
git
curl
wget
openssh
rsync
unzip
zip
7zip
htop
bash-completion
# ---- 第三方中文应用（WPS Office / 微信 / QQ）的运行时依赖 ----
# WPS Office
fontconfig
xorg-mkfontscale
libxrender
desktop-file-utils
shared-mime-info
glu
sdl2
hicolor-icon-theme
libxss
sqlite
libtool
libxslt
libjpeg-turbo
cups
pango
# 微信 Linux 版
at-spi2-core
bubblewrap
flatpak-xdg-utils
pipewire-jack
libpulse
libxcomposite
libxdamage
libxkbcommon-x11
libxrandr
xcb-util-image
xcb-util-keysyms
xcb-util-renderutil
xcb-util-wm
xdg-desktop-portal
# QQ Linux 版
nss
alsa-lib
gtk3
gjs
openjpeg2
openslide
libayatana-appindicator
EOF
}

# 安装到硬盘时额外需要的引导/文件系统工具
# 用法: gg_boot_packages <uefi|bios> <intel|amd|none>
gg_boot_packages() {
  local firmware="$1" cpu="$2"
  echo "dosfstools"
  echo "e2fsprogs"
  if [[ "$firmware" == "uefi" ]]; then
    echo "efibootmgr"
    echo "mtools"
  else
    echo "grub"
  fi
  case "$cpu" in
    intel) echo "intel-ucode" ;;
    amd)   echo "amd-ucode" ;;
  esac
}

# Live ISO 额外需要的工具（安装器、虚拟机增强）
gg_live_packages() {
  cat <<'EOF'
arch-install-scripts
mkinitcpio-archiso
syslinux
gptfdisk
parted
util-linux
qemu-guest-agent
open-vm-tools
virtualbox-guest-utils-nox
intel-ucode
amd-ucode
EOF
}

# 输出单行、去重、去空行的完整包列表
# 用法: gg_package_list <live|target> [firmware] [cpu]
gg_package_list() {
  local mode="${1:-target}" firmware="${2:-uefi}" cpu="${3:-none}"
  {
    gg_common_packages
    if [[ "$mode" == "live" ]]; then
      gg_live_packages
    else
      gg_boot_packages "$firmware" "$cpu"
    fi
  } | sed '/^[[:space:]]*$/d' | awk '!seen[$0]++'
}