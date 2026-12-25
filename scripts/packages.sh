#!/usr/bin/env bash
# GoldenGate OS 2.0 — 软件包清单（Arch 官方仓库；Aurora 以固定版本本地包安装）
# shellcheck shell=bash

# 所有系统共同的基础 + KDE Plasma 6 + Aurora 依赖 + 中文环境
gg_common_packages() {
  cat <<'PKGEOF'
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
kscreen
sddm
sddm-kcm
ksshaskpass
kvantum
qt6-tools
dolphin
dolphin-plugins
konsole
kate
ark
gwenview
okular
kcalc
haruna
spectacle
kinfocenter
xdg-desktop-portal
xdg-desktop-portal-kde
plasma-nm
plasma-pa
plasma5support
milou
powerdevil
bluez-qt
plasma-systemmonitor
kde-gtk-config
libnotify
fastfetch
zram-generator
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
ttf-jetbrains-mono-nerd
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
pciutils
bash-completion
# ---- Aurora 1.5.2 依赖（与上游 PKGBUILD 对齐）----
qt6-base
qt6-declarative
qt6-svg
qt6-5compat
qt6-shadertools
kconfig
kcoreaddons
kcrash
kdbusaddons
kglobalaccel
ki18n
kiconthemes
kio
kitemmodels
kjobwidgets
knotifications
kparts
kfilemetadata
purpose
kpackage
krunner
kservice
kstatusnotifieritem
kwindowsystem
kxmlgui
kcmutils
solid
kirigami
kirigami-addons
kdeclarative
ksvg
kquickcharts
plasma-workspace
plasma-activities
libplasma
kwin
kdecoration
layer-shell-qt
wayland
ktexteditor
dconf
xsettingsd
fontconfig
systemd
plymouth
dbus
python
python-pillow
python-gobject
python-cairo
gtk3
appmenu-gtk-module
docker
docker-compose
docker-buildx
archlinux-appstream-data
tar
pacman-contrib
glibc
libgcc
PKGEOF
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
    # UEFI 回退引导（systemd-boot 安装失败时用 GRUB）与双系统 Windows 探测
    echo "grub"
    echo "os-prober"
  else
    echo "grub"
    echo "os-prober"
  fi
  case "$cpu" in
    intel) echo "intel-ucode" ;;
    amd)   echo "amd-ucode" ;;
  esac
}

# Live ISO 额外需要的工具（安装器、虚拟机增强）
# 注意：install.sh 在 Live 环境会预检以下命令，提供它们的软件包必须在这里列全，
# 否则安装会直接报“缺少安装所需工具”中止：
#   pacstrap/genfstab/arch-chroot → arch-install-scripts
#   sgdisk                       → gptfdisk
#   parted/partprobe             → parted
#   mkfs.fat                     → dosfstools
#   mkfs.ext4                    → e2fsprogs
#   blkid/lsblk/mkswap/fallocate → util-linux（base 依赖，显式列出防止被裁剪）
#   rsync                        → gg_common_packages 已列出
gg_live_packages() {
  cat <<'PKGEOF'
arch-install-scripts
dosfstools
e2fsprogs
mkinitcpio-archiso
mkinitcpio-nfs-utils
nbd
syslinux
gptfdisk
parted
util-linux
qemu-guest-agent
open-vm-tools
virtualbox-guest-utils-nox
intel-ucode
amd-ucode
PKGEOF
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
  } | sed -E 's/#.*$//' | sed 's/^[[:space:]]*//; s/[[:space:]]*$//' | sed '/^$/d' | awk '!seen[$0]++'
}
