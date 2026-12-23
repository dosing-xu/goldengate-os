#!/usr/bin/env bash
# GoldenGate OS 2.0 — 自研 GoldenGate Shell 集成（archiso chroot 或目标系统 chroot）
# 用法: bash setup-goldengate-integration.sh --user goldengate --home /home/goldengate --src /opt/goldengate/src [--upstream /opt/goldengate/upstream]
set -euo pipefail

USER_NAME="goldengate"
USER_HOME="/home/goldengate"
SRC="/opt/goldengate/src"
UPSTREAM="/opt/goldengate/upstream"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --user) USER_NAME="${2:?}"; shift 2 ;;
    --home) USER_HOME="${2:?}"; shift 2 ;;
    --src) SRC="${2:?}"; shift 2 ;;
    --upstream) UPSTREAM="${2:?}"; shift 2 ;;
    --aurora) shift 2 ;; # 兼容旧调用参数；2.0 自研桌面不再依赖 Aurora
    *) echo "setup-goldengate-integration: 未知参数 $1" >&2; exit 2 ;;
  esac
done

[[ "$(id -u)" -eq 0 ]] || { echo "必须 root 运行" >&2; exit 1; }

# 上游只保留图标/指针/窗口装饰/SDDM 基础资源，桌面壳层与布局由本仓库自研
if [[ ! -f "$UPSTREAM/WhiteSur-kde/install.sh" || ! -f "$UPSTREAM/WhiteSur-icon-theme/install.sh" || ! -f "$UPSTREAM/MacTahoe-icon-theme/cursors/install.sh" ]]; then
  echo "[Goldengate] 未找到上游主题资源，开始下载固定版本到 $UPSTREAM"
  bash "$SRC/scripts/fetch-upstream.sh" "$UPSTREAM"
fi

echo "[Goldengate] 安装自研 GoldenGate Shell 与系统级素材"
install -Dm755 "$SRC/scripts/goldengate-provision" /usr/local/bin/goldengate-provision
install -Dm755 "$SRC/scripts/goldengate-perftier" /usr/local/bin/goldengate-perftier
install -Dm755 "$SRC/scripts/goldengate-system-tune" /usr/local/bin/goldengate-system-tune
install -Dm755 "$SRC/scripts/goldengate-layout" /usr/local/bin/goldengate-layout
install -Dm755 "$SRC/scripts/goldengate-appearance" /usr/local/bin/goldengate-appearance
install -Dm755 "$SRC/scripts/goldengate-dock" /usr/local/bin/goldengate-dock
install -Dm644 "$SRC/assets/icons/orange.svg" /usr/share/goldengate/orange.svg
install -Dm644 "$SRC/assets/icons/orange.svg" /usr/share/icons/hicolor/scalable/apps/goldengate-apple.svg
rm -f /usr/share/goldengate/launchpad.svg /usr/share/icons/hicolor/scalable/apps/goldengate-launchpad.svg
install -Dm644 "$SRC/assets/icons/launchpad.png" /usr/share/goldengate/launchpad.png
for sz in 32 48 64 128 256 512; do
  install -Dm644 "$SRC/assets/icons/launchpad-${sz}.png" "/usr/share/icons/hicolor/${sz}x${sz}/apps/goldengate-launchpad.png"
done
install -Dm755 "$SRC/apps/goldengate-store/goldengate-store.py" /usr/local/bin/goldengate-store
install -Dm644 "$SRC/assets/icons/store.svg" /usr/share/goldengate/store.svg
install -Dm644 "$SRC/assets/icons/store.svg" /usr/share/icons/hicolor/scalable/apps/org.goldengate.store.svg
install -Dm644 "$SRC/apps/goldengate-store/org.goldengate.store.desktop" /usr/share/applications/org.goldengate.store.desktop
# 自研应用商店通过 sudo -n 调用 pacman：仅放行 pacman，其余命令仍需密码
install -d /etc/sudoers.d
cat >/etc/sudoers.d/20-goldengate-store <<'STORE_SUDO'
%wheel ALL=(root) NOPASSWD: /usr/bin/pacman
STORE_SUDO
chmod 440 /etc/sudoers.d/20-goldengate-store
if command -v visudo >/dev/null 2>&1; then visudo -cf /etc/sudoers >/dev/null; fi
install -d /usr/share/wallpapers/GoldenGate
install -m644 "$SRC"/assets/wallpapers/wallpaper-0[1-7]-*.png /usr/share/wallpapers/GoldenGate/
if [[ -f "$SRC/assets/photos/widget-flowers.png" ]]; then
  install -m644 "$SRC/assets/photos/widget-flowers.png" /usr/share/wallpapers/GoldenGate/widget-flowers.png
fi
if [[ -f "$SRC/assets/icons/avatar.png" ]]; then
  install -Dm644 "$SRC/assets/icons/avatar.png" "/usr/share/sddm/faces/${USER_NAME}.face.icon"
fi
if command -v gtk-update-icon-cache >/dev/null 2>&1; then
  gtk-update-icon-cache -q -t /usr/share/icons/hicolor >/dev/null 2>&1 || true
fi

# 仅在虚拟机中注入 KWin 稳定性参数；物理机（含 1050 Ti）不降级、不关闭三缓冲
mkdir -p /usr/lib/systemd/user-environment-generators
cat >/usr/lib/systemd/user-environment-generators/90-goldengate-vm-kwin <<'GENEOF'
#!/bin/sh
case "$(systemd-detect-virt 2>/dev/null)" in
  ""|none|docker|podman|systemd-nspawn|lxc|lxc-libvirt|openvz|wsl|proot|pouch|container-other|private-users)
    exit 0 ;;
esac
echo "KWIN_DRM_USE_MODIFIERS=0"
echo "KWIN_DRM_NO_DIRECT_SCANOUT=1"
echo "KWIN_DRM_DISABLE_TRIPLE_BUFFERING=1"
GENEOF
chmod 755 /usr/lib/systemd/user-environment-generators/90-goldengate-vm-kwin

# 内存 / THP / zram 调优（zram-generator 在启动时生效；provision 中还会运行时补一次 sysctl）
echo "[Goldengate] 写入内存 / THP / zram 调优配置"
install -d /etc/systemd/zram-generator.conf.d /etc/sysctl.d /etc/tmpfiles.d /etc/udev/rules.d
cat >/etc/systemd/zram-generator.conf.d/00-goldengate-zram.conf <<'ZRAMEOF'
# GoldenGate OS — zram 基础配置（lz4 压缩算法由 90-goldengate-zram.conf 覆盖）
[zram0]
zram-size = min(ram / 2, 8192)
swap-priority = 100
fs-type = swap
ZRAMEOF
cat >/etc/systemd/zram-generator.conf.d/90-goldengate-zram.conf <<'ZRAMEOF'
# GoldenGate OS — lz4 解压延迟更低，触摸换出页时比 zstd 更少卡顿
[zram0]
compression-algorithm = lz4
ZRAMEOF
cat >/etc/tmpfiles.d/99-goldengate-thp.conf <<'THPEOF'
# GoldenGate OS — THP 后台整理，避免进程在直接回收里停顿
w! /sys/kernel/mm/transparent_hugepage/defrag - - - - defer
THPEOF
cat >/etc/sysctl.d/99-goldengate-memory.conf <<'SYSCTLEOF'
# GoldenGate OS — zram 场景下优先使用物理内存，并限制脏页回写峰值
vm.swappiness = 10
vm.watermark_scale_factor = 125
vm.dirty_bytes = 268435456
vm.dirty_background_bytes = 67108864
vm.dirty_writeback_centisecs = 1500
SYSCTLEOF
cat >/etc/udev/rules.d/99-goldengate-zram-swappiness.rules <<'UDEVEOF'
# GoldenGate OS — zram0 初始化后把 swappiness 固定回 10
ACTION=="change", KERNEL=="zram0", ATTR{initstate}=="1", SYSCTL{vm.swappiness}="10"
UDEVEOF

# 软件源镜像：国内优先（阿里云 / 清华 / 中科大），官方镜像兜底
cat >/etc/pacman.d/mirrorlist <<'MIRROR_EOF'
## GoldenGate OS 2.0 mirrorlist
## 中国镜像优先（低延迟），官方 CDN 兜底
Server = https://mirrors.aliyun.com/archlinux/$repo/os/$arch
Server = https://mirrors.tuna.tsinghua.edu.cn/archlinux/$repo/os/$arch
Server = https://mirrors.ustc.edu.cn/archlinux/$repo/os/$arch
Server = https://geo.mirror.pkgbuild.com/$repo/os/$arch
MIRROR_EOF

# 应用自研桌面主题与用户配置（跳过旧版调优；Aurora 不再参与）
GOLDENGATE_SHARE=/usr/local/share/goldengate bash "$SRC/scripts/apply-theme.sh" \
  --user "$USER_NAME" --home "$USER_HOME" --src "$SRC" --upstream "$UPSTREAM" \
  --appearance dark --wallpaper wallpaper-06-golden-gate-dark.png \
  --no-layout --skip-tuning

# 首次登录由 provision 统一等待 Plasma 就绪、应用布局与性能档位，避免两个自启动项竞态
AUTOSTART_DIR="${USER_HOME}/.config/autostart"
install -d "$AUTOSTART_DIR"
rm -f "$AUTOSTART_DIR/goldengate-layout.desktop"
chown "$USER_NAME:$USER_NAME" "$(dirname "$AUTOSTART_DIR")" "$AUTOSTART_DIR"
cat >"$AUTOSTART_DIR/goldengate-provision.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=GoldenGate First Login Setup
Comment=Apply GoldenGate Shell layout, performance tier and Chinese input on first login
Exec=/usr/local/bin/goldengate-provision
Terminal=false
NoDisplay=true
X-GNOME-Autostart-enabled=true
OnlyShowIn=KDE;
DESKTOP
chown "$USER_NAME:$USER_NAME" "$AUTOSTART_DIR/goldengate-provision.desktop"
chmod 644 "$AUTOSTART_DIR/goldengate-provision.desktop"

# 清除完成标记，保证首次进入桌面重新应用自研布局
rm -f "${USER_HOME}/.config/goldengate/provisioned" "${USER_HOME}/.config/goldengate/aurora-complete"
chown -R "$USER_NAME:$USER_NAME" "${USER_HOME}/.config" "${USER_HOME}/.local" 2>/dev/null || true

echo "[Goldengate] 自研 GoldenGate Shell 集成完成（首次登录由 goldengate-provision 应用布局与性能档位）"