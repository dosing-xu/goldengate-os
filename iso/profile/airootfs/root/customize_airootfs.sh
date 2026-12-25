#!/usr/bin/env bash
# ============================================================================
# GoldenGate OS 2.0 — archiso 构建期 chroot 定制
# 底座 Arch Linux + KDE Plasma 6 Wayland；桌面层为自研 GoldenGate Shell（macOS 12 Monterey 视觉基线）
# ============================================================================
set -euo pipefail

SRC=/opt/goldengate/src
UPSTREAM=/opt/goldengate/upstream

echo "[Goldengate 2.0] customize_airootfs: 时区 / 中文 / Live 用户 / 自研 Shell 集成 ..."

# ---- 时区与语言 ----
ln -sf /usr/share/zoneinfo/Asia/Shanghai /etc/localtime
sed -i 's/^#en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen
sed -i 's/^#zh_CN.UTF-8 UTF-8/zh_CN.UTF-8 UTF-8/' /etc/locale.gen
locale-gen
echo 'LANG=zh_CN.UTF-8' > /etc/locale.conf
echo 'KEYMAP=us' > /etc/vconsole.conf

# ---- Live 桌面用户（uid 1000，SDDM 自动登录）----
if ! id -u goldengate >/dev/null 2>&1; then
  useradd -m -u 1000 -c "GoldenGate" -s /bin/bash goldengate
fi
echo 'goldengate:goldengate' | chpasswd
for g in wheel video audio storage input power rfkill network optical scanner lp render kvm; do
  if getent group "$g" >/dev/null 2>&1; then
    usermod -aG "$g" goldengate || true
  fi
done
chown -R goldengate:goldengate /home/goldengate

# ---- 可选：仅当 ISO 额外放入 /opt/goldengate/aurpkgs 时才安装国产应用离线包 ----
if compgen -G "/opt/goldengate/aurpkgs/*.pkg.tar.zst" >/dev/null; then
  echo "[Goldengate 2.0] 检测到离线应用包，安装中 ..."
  PACMAN_NOSPACE=/tmp/pacman-nospace-apps.conf
  cp /etc/pacman.conf "$PACMAN_NOSPACE"
  sed -i 's/^CheckSpace/#CheckSpace/' "$PACMAN_NOSPACE"
  pacman -U --config "$PACMAN_NOSPACE" --noconfirm --needed /opt/goldengate/aurpkgs/*.pkg.tar.zst
  rm -f "$PACMAN_NOSPACE"
  update-desktop-database /usr/share/applications >/dev/null 2>&1 || true
  update-mime-database /usr/share/mime >/dev/null 2>&1 || true
fi

# ---- 自研 GoldenGate Shell 壳层 + 首次登录初始化 + 橙子素材 ----
bash "$SRC/scripts/setup-goldengate-integration.sh" \
  --user goldengate --home /home/goldengate --src "$SRC" --upstream "$UPSTREAM"

# ---- XDG 用户目录 ----
runuser -u goldengate -- env HOME=/home/goldengate xdg-user-dirs-update >/dev/null 2>&1 || true

# ---- 安装器入口（桌面/应用菜单）----
mkdir -p /usr/share/applications
cat > /usr/share/applications/goldengate-install-live.desktop <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=安装 GoldenGate OS
Name[en]=Install GoldenGate OS
Comment=把 GoldenGate OS 2.0 安装到硬盘（会清空所选磁盘）
Exec=/usr/local/bin/goldengate-install-live
Icon=drive-harddisk
Terminal=false
Categories=System;Installer;
DESKTOP
chmod 644 /usr/share/applications/goldengate-install-live.desktop

cat > /usr/share/applications/goldengate-install-dualboot.desktop <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=安装 GoldenGate OS（双系统，保留 Windows）
Name[en]=Install GoldenGate OS (Dual Boot)
Comment=在 Windows 磁盘的未分配空间安装 GoldenGate OS，保留 Windows 分区与现有 ESP
Exec=/usr/local/bin/goldengate-install-live --dual-boot
Icon=drive-harddisk
Terminal=false
Categories=System;Installer;
DESKTOP
chmod 644 /usr/share/applications/goldengate-install-dualboot.desktop

# 桌面快捷方式（双击运行，终端中保留输出）
install -d -o goldengate -g goldengate -m 755 /home/goldengate/Desktop
install -m 755 -o goldengate -g goldengate /usr/share/applications/goldengate-install-live.desktop \
  "/home/goldengate/Desktop/安装 GoldenGate OS.desktop"
install -m 755 -o goldengate -g goldengate /usr/share/applications/goldengate-install-dualboot.desktop \
  "/home/goldengate/Desktop/安装 GoldenGate OS（双系统）.desktop"
rm -f /home/goldengate/Desktop/goldengate-install.desktop
update-desktop-database /usr/share/applications >/dev/null 2>&1 || true

# ---- 校验 Live 环境具备硬盘安装器所需的全部磁盘工具 ----
# install.sh 在分区/格式化前会预检这些命令；这里在构建期就卡住，缺任何一个都直接让构建失败，
# 不再产出“能进桌面但点安装就报缺工具”的 ISO。
missing_tools=()
for t in pacstrap genfstab arch-chroot sgdisk mkfs.fat mkfs.ext4 blkid lsblk parted rsync mkswap fallocate partprobe udevadm findmnt swapoff; do
  command -v "$t" >/dev/null 2>&1 || missing_tools+=("$t")
done
if (( ${#missing_tools[@]} > 0 )); then
  echo "[Goldengate 2.0] 错误: Live 环境缺少安装必需工具: ${missing_tools[*]}（请检查 scripts/packages.sh 的 gg_live_packages）" >&2
  exit 1
fi
echo "[Goldengate 2.0] 安装器磁盘工具校验通过: pacstrap/genfstab/arch-chroot/sgdisk/mkfs.fat/mkfs.ext4/parted/rsync"

# ---- 校验 Plymouth 主题、启动背景、联网向导已安装到 Live 系统 ----
[[ -f /usr/share/plymouth/themes/goldengate/goldengate.plymouth ]] || { echo "[Goldengate 2.0] 错误: 缺少 Plymouth 主题" >&2; exit 1; }
[[ -x /usr/local/bin/goldengate-net-setup ]] || { echo "[Goldengate 2.0] 错误: 缺少联网向导 goldengate-net-setup" >&2; exit 1; }
ply_frames="$(find /usr/share/plymouth/themes/goldengate -maxdepth 1 -name 'animation-*.png' | wc -l)"
[[ "$ply_frames" -ge 96 ]] || { echo "[Goldengate 2.0] 错误: Plymouth 动画帧不足 ($ply_frames)" >&2; exit 1; }
grep -q '^Theme=goldengate$' /etc/plymouth/plymouthd.conf || { echo "[Goldengate 2.0] 错误: plymouthd.conf 未设置 goldengate" >&2; exit 1; }

# ---- 重建 Live initramfs（确保 Plymouth 主题和钩子打进 initramfs）----
if command -v plymouth-set-default-theme >/dev/null 2>&1; then
  ply_theme="$(plymouth-set-default-theme 2>/dev/null || true)"
  echo "[Goldengate 2.0] Plymouth 主题: ${ply_theme:-<空>}"
  if [[ "$ply_theme" != "goldengate" ]]; then
    echo "[Goldengate 2.0] 错误: Plymouth 默认主题不是 goldengate" >&2
    exit 1
  fi
fi
if command -v mkinitcpio >/dev/null 2>&1; then
  echo "[Goldengate 2.0] 重建 Live initramfs（包含 Plymouth 橙子启动画面）..."
  mkinitcpio -P || { echo "[Goldengate 2.0] 错误: mkinitcpio -P 失败" >&2; exit 1; }
fi

# ---- 清理构建缓存，减小 ISO 体积 ----
rm -rf /var/cache/pacman/pkg/*

echo "[Goldengate 2.0] customize_airootfs 完成"
