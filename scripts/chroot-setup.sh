#!/usr/bin/env bash
# shellcheck disable=SC2034,SC1111
# ============================================================================
# GoldenGate OS — 在 arch-chroot 目标系统内执行的配置脚本（由 install.sh 调用）
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

USER_NAME="goldengate"
USER_PASSWORD="goldengate"
HOST_NAME="goldengate"
TIMEZONE="Asia/Shanghai"
APPEARANCE="light"
FIRMWARE="uefi"
DISK=""
ROOT_PART=""
ROOT_PARTUUID=""
ESP_PART=""
ESP_PARTUUID=""
BOOT_PART=""
BOOT_PARTUUID=""
DUAL_BOOT=0
SRC="/opt/goldengate/src"
UPSTREAM="/opt/goldengate/upstream"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --user) USER_NAME="${2:?}"; shift 2 ;;
    --password) USER_PASSWORD="${2:?}"; shift 2 ;;
    --hostname) HOST_NAME="${2:?}"; shift 2 ;;
    --timezone) TIMEZONE="${2:?}"; shift 2 ;;
    --appearance) APPEARANCE="${2:?}"; shift 2 ;;
    --firmware) FIRMWARE="${2:?}"; shift 2 ;;
    --disk) DISK="${2:?}"; shift 2 ;;
    --root-part) ROOT_PART="${2:?}"; shift 2 ;;
    --root-partuuid) ROOT_PARTUUID="${2:?}"; shift 2 ;;
    --esp-part) ESP_PART="${2:-}"; shift 2 ;;
    --esp-partuuid) ESP_PARTUUID="${2:-}"; shift 2 ;;
    --dual-boot) DUAL_BOOT=1; shift ;;
    --boot-part) BOOT_PART="${2:-}"; shift 2 ;;
    --boot-partuuid) BOOT_PARTUUID="${2:-}"; shift 2 ;;
    --src) SRC="${2:?}"; shift 2 ;;
    --upstream) UPSTREAM="${2:?}"; shift 2 ;;
    --aurora) shift 2 ;; # 兼容旧参数；自研 Shell 不再使用 Aurora
    *) gg_die "chroot-setup: 未知参数 $1" ;;
  esac
done

[[ "$(id -u)" -eq 0 ]] || gg_die "chroot-setup 必须以 root 运行"

# ---- 1. 时区 / 区域 / 主机名 ----
gg_step "[chroot 1/8] 时区、语言、主机名"
ln -sf "/usr/share/zoneinfo/$TIMEZONE" /etc/localtime
hwclock --systohc 2>/dev/null || true

sed -i 's/^#en_US.UTF-8 UTF-8/en_US.UTF-8 UTF-8/' /etc/locale.gen
sed -i 's/^#zh_CN.UTF-8 UTF-8/zh_CN.UTF-8 UTF-8/' /etc/locale.gen
locale-gen >/dev/null
echo "LANG=zh_CN.UTF-8" >/etc/locale.conf
echo "KEYMAP=us" >/etc/vconsole.conf

echo "$HOST_NAME" >/etc/hostname
cat >/etc/hosts <<EOF
127.0.0.1  localhost
::1        localhost
127.0.1.1  ${HOST_NAME}.localdomain ${HOST_NAME}
EOF
gg_ok "时区 $TIMEZONE / 语言 zh_CN.UTF-8 / 主机名 $HOST_NAME"

# ---- 2. 用户与 sudo ----
gg_step "[chroot 2/8] 创建用户 $USER_NAME 并配置 sudo"
if ! id "$USER_NAME" >/dev/null 2>&1; then
  useradd -m -c "GoldenGate User" -s /bin/bash "$USER_NAME"
fi
for g in wheel video audio storage input power rfkill network optical scanner lp render kvm docker; do
  if getent group "$g" >/dev/null 2>&1; then
    usermod -aG "$g" "$USER_NAME" || true
  fi
done
echo "${USER_NAME}:${USER_PASSWORD}" | chpasswd
sed -i 's/^# *%wheel ALL=(ALL:ALL) ALL/%wheel ALL=(ALL:ALL) ALL/' /etc/sudoers
visudo -cf /etc/sudoers >/dev/null
gg_ok "用户 $USER_NAME 已创建（wheel 组，可用 sudo）"

# ---- 3. 服务 ----
gg_step "[chroot 3/8] 启用系统服务"
systemctl enable NetworkManager.service >/dev/null 2>&1 || true
systemctl enable bluetooth.service >/dev/null 2>&1 || true
# Docker 仍保留安装，但默认不自启，避免空闲常驻白白占用内存与启动时间；需要时手动 systemctl start docker
systemctl disable docker.service docker.socket containerd.service >/dev/null 2>&1 || true
# Docker 国内镜像加速（直连 Docker Hub 在国内网络会超时）
mkdir -p /etc/docker
cat >/etc/docker/daemon.json <<'EOF'
{
  "registry-mirrors": [
    "https://docker.m.daocloud.io",
    "https://docker.1ms.run",
    "https://docker.1panel.live"
  ]
}
EOF
# plasma-meta 会带入 plasma-login-manager，这里明确改用 SDDM（WhiteSur 登录主题基于 SDDM）
systemctl disable plasma-login-manager.service >/dev/null 2>&1 || true
systemctl enable sddm.service >/dev/null 2>&1 || gg_die "启用 sddm.service 失败"
systemctl set-default graphical.target >/dev/null 2>&1 || true
gg_ok "NetworkManager / bluetooth / sddm 已启用（Docker 默认不自启）"

# ---- 4. 输入法环境变量（系统级，Wayland 会话生效）----
# KDE Wayland 下由 KWin 以 text-input 协议拉起 fcitx5；只保留 XMODIFIERS 供 XWayland 旧应用使用，
# 不设置 GTK_IM_MODULE/QT_IM_MODULE，避免 fcitx5 首次登录弹出“Wayland 诊断”通知遮挡桌面。
gg_step "[chroot 4/8] 配置 fcitx5 中文输入法环境"
mkdir -p /etc/environment.d
cat >/etc/environment.d/10-goldengate-fcitx5.conf <<'EOF'
XMODIFIERS=@im=fcitx
EOF
gg_ok "fcitx5 环境变量已写入 /etc/environment.d"

# ---- 4.5 Plymouth 启动画面 / 屏蔽联网对时等待 / GRUB 内核参数 ----
gg_step "[chroot 4.5/8] 配置 Plymouth 橙子启动画面并屏蔽联网对时等待"
ln -sfn /dev/null /etc/systemd/system/systemd-time-wait-sync.service
if [[ -d "$SRC/assets/boot/goldengate" ]]; then
  rm -rf /usr/share/plymouth/themes/goldengate
  install -d /usr/share/plymouth/themes/goldengate
  install -m644 "$SRC/assets/boot/goldengate/goldengate.plymouth" /usr/share/plymouth/themes/goldengate/
  install -m644 "$SRC/assets/boot/goldengate/orange.png" /usr/share/plymouth/themes/goldengate/
  install -m644 "$SRC"/assets/boot/goldengate/animation-*.png /usr/share/plymouth/themes/goldengate/
  install -d /etc/plymouth
  cat >/etc/plymouth/plymouthd.conf <<'PLYMOUTH_EOF'
[Daemon]
Theme=goldengate
ShowDelay=0
DeviceTimeout=8
PLYMOUTH_EOF
fi
# 把 plymouth 钩子加入 initramfs（Arch 默认 HOOKS 为 base udev autodetect ...）
if [[ -f /etc/mkinitcpio.conf ]] && ! grep -q 'plymouth' /etc/mkinitcpio.conf; then
  if grep -q '^HOOKS=(base udev ' /etc/mkinitcpio.conf; then
    sed -i 's/^HOOKS=(base udev /HOOKS=(base udev plymouth /' /etc/mkinitcpio.conf
  elif grep -q '^HOOKS=(base systemd ' /etc/mkinitcpio.conf; then
    sed -i 's/^HOOKS=(base systemd /HOOKS=(base systemd plymouth /' /etc/mkinitcpio.conf
  else
    sed -i -E 's/^HOOKS=\(([^)]*)\)/HOOKS=(base udev plymouth \1)/' /etc/mkinitcpio.conf
  fi
fi
# GRUB 回退路径的内核参数（无日志、启用 Plymouth）
mkdir -p /etc/default
if [[ -f /etc/default/grub ]] && grep -q '^GRUB_CMDLINE_LINUX_DEFAULT=' /etc/default/grub; then
  sed -i 's|^GRUB_CMDLINE_LINUX_DEFAULT=.*|GRUB_CMDLINE_LINUX_DEFAULT="quiet loglevel=3 splash vt.global_cursor_default=0 systemd.show_status=auto"|' /etc/default/grub
else
  echo 'GRUB_CMDLINE_LINUX_DEFAULT="quiet loglevel=3 splash vt.global_cursor_default=0 systemd.show_status=auto"' >> /etc/default/grub
fi
gg_ok "Plymouth 橙子启动画面已配置；systemd-time-wait-sync 已屏蔽"

# ---- 5. 引导程序 ----
gg_step "[chroot 5/8] 安装引导程序（$FIRMWARE）"
if [[ "$FIRMWARE" == "uefi" ]]; then
  BOOT_ESP_CHECK="/boot/EFI/systemd/systemd-bootx64.efi"
  BOOTCTL_ARGS=(--path=/boot install)
  if [[ "$DUAL_BOOT" -eq 1 ]]; then
    mountpoint -q /efi || gg_die "双系统模式需要 /efi 挂载现有 ESP"
    mountpoint -q /boot || gg_die "双系统模式需要 /boot 挂载独立启动分区（XBOOTLDR）"
    [[ -b "${ESP_PART:-}" || -n "$ESP_PARTUUID" ]] || gg_die "双系统模式缺少现有 ESP 信息"
    [[ -b "${BOOT_PART:-}" || -n "$BOOT_PARTUUID" ]] || gg_die "双系统模式缺少独立 /boot 分区信息"
    BOOT_ESP_CHECK="/efi/EFI/systemd/systemd-bootx64.efi"
    BOOTCTL_ARGS=(--esp-path=/efi --boot-path=/boot install)
  fi
  mkdir -p /boot/loader/entries
  BOOTCTL_OK=0
  if bootctl "${BOOTCTL_ARGS[@]}" >/dev/null 2>&1; then BOOTCTL_OK=1; fi
  if [[ "$BOOTCTL_OK" -eq 1 && -f "$BOOT_ESP_CHECK" ]]; then
    cat >/boot/loader/loader.conf <<EOF
default arch.conf
timeout 5
console-mode max
editor no
auto-entries yes
EOF
    cat >/boot/loader/entries/arch.conf <<EOF
title   GoldenGate OS (Arch Linux, macOS 12 Monterey 风格自研桌面)
linux   /vmlinuz-linux
initrd  /initramfs-linux.img
options root=PARTUUID=${ROOT_PARTUUID} rw rootfstype=ext4 quiet loglevel=3 splash vt.global_cursor_default=0 systemd.show_status=auto
EOF
    if [[ "$DUAL_BOOT" -eq 1 ]]; then
      if [[ -f /efi/EFI/Microsoft/Boot/bootmgfw.efi ]]; then
        gg_ok "systemd-boot 已安装到现有 ESP（/efi），启动文件在 /boot（XBOOTLDR）；已保留 Windows Boot Manager，开机菜单会自动显示 Windows"
      else
        gg_ok "systemd-boot 已安装到现有 ESP（/efi），启动文件在 /boot（XBOOTLDR）"
      fi
    else
      gg_ok "systemd-boot 已安装，启动项 arch.conf 已写入"
    fi
  else
    gg_warn "bootctl 安装 systemd-boot 失败，回退到 GRUB (UEFI)"
    if [[ "$DUAL_BOOT" -eq 1 ]]; then
      if grub-install --target=x86_64-efi --efi-directory=/efi --boot-directory=/boot --bootloader-id=GoldenGate >/dev/null 2>&1; then
        mkdir -p /etc/default
        if [[ -f /etc/default/grub ]]; then
          sed -i 's/^#\?GRUB_DISABLE_OS_PROBER=.*/GRUB_DISABLE_OS_PROBER=false/' /etc/default/grub
          grep -q '^GRUB_DISABLE_OS_PROBER=' /etc/default/grub || echo 'GRUB_DISABLE_OS_PROBER=false' >>/etc/default/grub
        else
          echo 'GRUB_DISABLE_OS_PROBER=false' >/etc/default/grub
        fi
        grub-mkconfig -o /boot/grub/grub.cfg >/dev/null 2>&1
        gg_ok "GRUB (UEFI) 已安装到现有 ESP（/efi），并保留 Windows 启动项"
      else
        gg_warn "GRUB (UEFI) 也未能写入固件启动项；Windows 引导未被修改，可在固件启动菜单手动选择 Windows"
      fi
    else
      if grub-install --target=x86_64-efi --efi-directory=/boot --bootloader-id=GoldenGate --removable >/dev/null 2>&1; then
        grub-mkconfig -o /boot/grub/grub.cfg >/dev/null 2>&1
        gg_ok "GRUB (UEFI) 已安装"
      else
        gg_warn "GRUB (UEFI) 也未能写入固件启动项；系统仍可通过固件启动菜单里的可移动路径 /EFI/BOOT/BOOTX64.EFI 启动"
      fi
    fi
  fi
else
  grub-install --target=i386-pc --reinstall "$DISK" >/dev/null 2>&1 || gg_die "GRUB (BIOS) 安装失败：$DISK"
  grub-mkconfig -o /boot/grub/grub.cfg >/dev/null 2>&1 || true
  gg_ok "GRUB (BIOS) 已安装到 $DISK"
fi

# 重建 initramfs（microcode 钩子会把微码打进 initrd；含 Plymouth 主题）
if command -v plymouth-set-default-theme >/dev/null 2>&1; then
  ply_theme="$(plymouth-set-default-theme 2>/dev/null || true)"
  [[ "$ply_theme" == "goldengate" ]] || gg_warn "Plymouth 默认主题为 '${ply_theme:-<空>}'，预期 goldengate"
fi
mkinitcpio -P >/dev/null 2>&1 || gg_warn "mkinitcpio -P 返回非零（内核更新时 post-install 通常已生成 initramfs）"
[[ -f /boot/initramfs-linux.img ]] || gg_die "缺少 /boot/initramfs-linux.img"
gg_ok "initramfs 就绪"

# ---- 5.5 安装第三方中文应用（WPS Office / 微信 / QQ）----
if compgen -G "/opt/goldengate/aurpkgs/*.pkg.tar.zst" >/dev/null; then
  gg_step "[chroot 5.5/8] 安装第三方中文应用（WPS Office / 微信 / QQ）"
  PACMAN_NOSPACE=/tmp/pacman-nospace.conf
  cp /etc/pacman.conf "$PACMAN_NOSPACE"
  sed -i 's/^CheckSpace/#CheckSpace/' "$PACMAN_NOSPACE"
  pacman -U --config "$PACMAN_NOSPACE" --noconfirm --needed /opt/goldengate/aurpkgs/*.pkg.tar.zst
  rm -f "$PACMAN_NOSPACE"
  update-desktop-database /usr/share/applications >/dev/null 2>&1 || true
  update-mime-database /usr/share/mime >/dev/null 2>&1 || true
  fc-cache -f >/dev/null 2>&1 || true
  for m in \
    application/msword application/vnd.ms-word \
    application/vnd.openxmlformats-officedocument.wordprocessingml.document \
    application/rtf text/rtf; do
    runuser -u "$USER_NAME" -- env HOME="/home/${USER_NAME}" xdg-mime default wps-office-wps.desktop "$m" >/dev/null 2>&1 || true
  done
  for m in \
    application/vnd.ms-excel application/vnd.ms-excel.sheet.macroenabled.12 \
    application/vnd.openxmlformats-officedocument.spreadsheetml.sheet \
    text/csv application/csv; do
    runuser -u "$USER_NAME" -- env HOME="/home/${USER_NAME}" xdg-mime default wps-office-et.desktop "$m" >/dev/null 2>&1 || true
  done
  for m in \
    application/vnd.ms-powerpoint application/vnd.ms-powerpoint.presentation.macroenabled.12 \
    application/vnd.openxmlformats-officedocument.presentationml.presentation; do
    runuser -u "$USER_NAME" -- env HOME="/home/${USER_NAME}" xdg-mime default wps-office-wpp.desktop "$m" >/dev/null 2>&1 || true
  done
  runuser -u "$USER_NAME" -- env HOME="/home/${USER_NAME}" xdg-mime default wps-office-pdf.desktop application/pdf >/dev/null 2>&1 || true
  rm -rf /opt/goldengate/aurpkgs
  gg_ok "WPS Office / 微信 / QQ 已安装并设为 Office 文档默认应用"
fi

# ---- 6. 安装自研 GoldenGate Shell 与首次登录初始化 ----
gg_step "[chroot 6/8] 安装自研 GoldenGate Shell 并配置首次登录初始化"
bash "$SRC/scripts/setup-goldengate-integration.sh" \
  --user "$USER_NAME" --home "/home/${USER_NAME}" --src "$SRC" --upstream "$UPSTREAM"
gg_ok "GoldenGate Shell 已预置；首次登录自动应用菜单栏、Dock、小组件与性能档位"

# ---- 6.5 按显卡条件安装 ISO 内置 NVIDIA 580xx 离线驱动（仅 GTX 1050 Ti）----
gg_step "[chroot 6.5/8] 检测显卡并处理 NVIDIA 驱动"
if [[ -d /opt/goldengate/nvidia-offline ]]; then
  if [[ -x /usr/local/bin/goldengate-nvidia ]] && /usr/local/bin/goldengate-nvidia detect-1050ti >/dev/null 2>&1; then
    gg_info "$(/usr/local/bin/goldengate-nvidia detect 2>/dev/null | tr '\n' ' ')"
    if (cd /opt/goldengate/nvidia-offline && bash ./install-nvidia-580xx.sh); then
      gg_ok "GTX 1050 Ti：ISO 内置 NVIDIA 580xx 离线驱动安装完成"
    else
      gg_warn "NVIDIA 580xx 驱动安装失败，系统保留 nouveau 开源驱动；可进入系统后手动运行 /opt/goldengate/nvidia-offline/install-nvidia-580xx.sh"
    fi
  else
    gg_info "目标显卡不是 GTX 1050 Ti：跳过 NVIDIA 580xx 驱动，使用系统默认显卡驱动"
  fi
else
  gg_info "ISO 未内置 NVIDIA 离线驱动目录，跳过"
fi

# 刷新 pacman 数据库，应用商店首次打开即可拿到最新索引（不升级系统包）
if command -v pacman >/dev/null 2>&1; then
  pacman -Sy --noconfirm >/dev/null 2>&1 && gg_ok "pacman 软件源索引已刷新" || gg_warn "pacman -Sy 未成功（不影响安装，联网后可再刷新）"
fi

# ---- 7. 常规目录 / 权限收尾 ----
gg_step "[chroot 7/8] 目录与权限收尾"
install -d -o "$USER_NAME" -g "$USER_NAME" -m 755 "/home/${USER_NAME}/Desktop"
install -d -o "$USER_NAME" -g "$USER_NAME" -m 755 "/home/${USER_NAME}/Downloads"
install -d -o "$USER_NAME" -g "$USER_NAME" -m 755 "/home/${USER_NAME}/Documents"
chown -R "${USER_NAME}:${USER_NAME}" "/home/${USER_NAME}"
# 让 SDDM 能读到用户头像
if [[ -f "/usr/share/sddm/faces/${USER_NAME}.face.icon" ]]; then
  chmod 644 "/usr/share/sddm/faces/${USER_NAME}.face.icon"
fi
# 关闭“首次启动欢迎向导”在 live 环境标记（仅提示）
gg_ok "收尾完成"

gg_step "[chroot 8/8] chroot 配置全部完成"
echo "GoldenGate OS 目标系统配置完成（用户: $USER_NAME，外观: $APPEARANCE）"