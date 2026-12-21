#!/usr/bin/env bash
# GoldenGate OS 2.0 — 把 Aurora 包、首次登录初始化、橙子壁纸与性能档位装进当前系统（archiso chroot 或目标 chroot）
# 用法: bash setup-goldengate-integration.sh --user goldengate --home /home/goldengate --src /opt/goldengate/src --aurora /opt/aurora
set -euo pipefail

USER_NAME="goldengate"
USER_HOME="/home/goldengate"
SRC="/opt/goldengate/src"
AURORA_DIR="/opt/aurora"

while [[ $# -gt 0 ]]; do
  case "$1" in
    --user) USER_NAME="${2:?}"; shift 2 ;;
    --home) USER_HOME="${2:?}"; shift 2 ;;
    --src) SRC="${2:?}"; shift 2 ;;
    --aurora) AURORA_DIR="${2:?}"; shift 2 ;;
    *) echo "setup-goldengate-integration: 未知参数 $1" >&2; exit 2 ;;
  esac
done

[[ "$(id -u)" -eq 0 ]] || { echo "必须 root 运行" >&2; exit 1; }
PKG="$AURORA_DIR/aurora-theme.pkg.tar.zst"
[[ -f "$PKG" ]] || { echo "缺少 Aurora 包: $PKG" >&2; exit 1; }

echo "[Goldengate] 安装 Aurora 桌面包（$PKG）"
if ! pacman -Q aurora-theme >/dev/null 2>&1; then
  PACMAN_NOSPACE=/tmp/pacman-nospace-goldengate.conf
  cp /etc/pacman.conf "$PACMAN_NOSPACE"
  sed -i 's/^CheckSpace/#CheckSpace/' "$PACMAN_NOSPACE"
  pacman -U --config "$PACMAN_NOSPACE" --noconfirm --needed "$PKG"
  rm -f "$PACMAN_NOSPACE"
fi

echo "[Goldengate] 安装初始化脚本、橙子素材与壁纸"
install -Dm755 "$SRC/scripts/goldengate-provision" /usr/local/bin/goldengate-provision
install -Dm755 "$SRC/scripts/goldengate-perftier" /usr/local/bin/goldengate-perftier
install -Dm644 "$SRC/assets/icons/orange.svg" /usr/share/goldengate/orange.svg
install -d /usr/share/wallpapers/GoldenGate
install -m644 "$SRC"/assets/wallpapers/wallpaper-0[1-7]-*.png /usr/share/wallpapers/GoldenGate/
if [[ -f "$SRC/assets/icons/avatar.png" ]]; then
  install -Dm644 "$SRC/assets/icons/avatar.png" "/usr/share/sddm/faces/${USER_NAME}.face.icon"
fi
install -Dm644 "$AURORA_DIR/NOTICE.md" /usr/share/doc/goldengate-os/AURORA-NOTICE.md 2>/dev/null || true
install -Dm644 "$AURORA_DIR/UPSTREAM.md" /usr/share/doc/goldengate-os/AURORA-UPSTREAM.md 2>/dev/null || true

AUTOSTART_DIR="${USER_HOME}/.config/autostart"
install -d -o "$USER_NAME" -g "$USER_NAME" -m 755 "$AUTOSTART_DIR"
cat >"$AUTOSTART_DIR/goldengate-provision.desktop" <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=GoldenGate First Login Setup
Comment=Apply Aurora desktop, orange branding and performance tier on first login
Exec=/usr/local/bin/goldengate-provision
Terminal=false
NoDisplay=true
X-GNOME-Autostart-enabled=true
OnlyShowIn=KDE;
DESKTOP
chown "$USER_NAME:$USER_NAME" "$AUTOSTART_DIR/goldengate-provision.desktop"
chmod 644 "$AUTOSTART_DIR/goldengate-provision.desktop"

# 首次登录前清除可能残留的完成标记，确保装好的系统第一次进入桌面就会应用 Aurora
rm -f "${USER_HOME}/.config/goldengate/provisioned"
chown -R "$USER_NAME:$USER_NAME" "${USER_HOME}/.config/autostart" 2>/dev/null || true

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

echo "[Goldengate] Aurora 集成文件已就绪（首次登录由 goldengate-provision 应用桌面）"
