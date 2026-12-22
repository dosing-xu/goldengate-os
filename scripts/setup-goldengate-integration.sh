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

# Aurora 1.5.2 的 build_icon_theme.py 对 pacman -Qo 输出未做空行保护，遇到异常行会在
# `owners[path] = rest.split()[0]` 抛 IndexError，导致首次初始化在 files 步骤失败。
# 这里对包内脚本做幂等修补，保证 Live 与安装后的系统都能直接完成初始化。
ICON_SCRIPT=/usr/share/aurora/themes/icons/build_icon_theme.py
if [[ -f "$ICON_SCRIPT" ]]; then
  python3 - "$ICON_SCRIPT" <<'PYICON'
import sys
from pathlib import Path
p = Path(sys.argv[1])
s = p.read_text()
old = '    path, _, rest = line.partition(" is owned by ")\n    owners[path] = rest.split()[0]\n'
new = '    path, _, rest = line.partition(" is owned by ")\n    if not rest.strip():\n        continue\n    owners[path] = rest.split()[0]\n'
if old in s:
    p.write_text(s.replace(old, new, 1))
    print("[Goldengate] 已修补 Aurora build_icon_theme.py")
else:
    print("[Goldengate] Aurora build_icon_theme.py 无需修补")
PYICON
fi

echo "[Goldengate] 安装初始化脚本、橙子素材与壁纸"
install -Dm755 "$SRC/scripts/goldengate-provision" /usr/local/bin/goldengate-provision
install -Dm755 "$SRC/scripts/goldengate-perftier" /usr/local/bin/goldengate-perftier
install -Dm755 "$SRC/scripts/goldengate-system-tune" /usr/local/bin/goldengate-system-tune
install -Dm644 "$SRC/assets/icons/orange.svg" /usr/share/goldengate/orange.svg
install -d /usr/share/wallpapers/GoldenGate
install -m644 "$SRC"/assets/wallpapers/wallpaper-0[1-7]-*.png /usr/share/wallpapers/GoldenGate/
if [[ -f "$SRC/assets/icons/avatar.png" ]]; then
  install -Dm644 "$SRC/assets/icons/avatar.png" "/usr/share/sddm/faces/${USER_NAME}.face.icon"
fi
install -Dm644 "$AURORA_DIR/NOTICE.md" /usr/share/doc/goldengate-os/AURORA-NOTICE.md 2>/dev/null || true
install -Dm644 "$AURORA_DIR/UPSTREAM.md" /usr/share/doc/goldengate-os/AURORA-UPSTREAM.md 2>/dev/null || true

AUTOSTART_DIR="${USER_HOME}/.config/autostart"
install -d "$AUTOSTART_DIR"
chown "$USER_NAME:$USER_NAME" "$(dirname "$AUTOSTART_DIR")" "$AUTOSTART_DIR"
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

# 预置 KDE 欢迎中心“已看过”标记，避免首次登录弹出默认欢迎窗口遮挡 Aurora 桌面
PLASMA_VER="$(pacman -Q plasma-workspace 2>/dev/null | awk '{print $2}' | cut -d- -f1 || true)"
PLASMA_VER="${PLASMA_VER:-6.8.4}"
cat >"${USER_HOME}/.config/plasma-welcomerc" <<WELCOME_EOF
[General]
LastSeenVersion=${PLASMA_VER}
LiveEnvironment=false
WELCOME_EOF
chown "$USER_NAME:$USER_NAME" "${USER_HOME}/.config/plasma-welcomerc"
chmod 644 "${USER_HOME}/.config/plasma-welcomerc"

# 首次登录前清除可能残留的完成标记，确保装好的系统第一次进入桌面就会应用 Aurora
rm -f "${USER_HOME}/.config/goldengate/provisioned" "${USER_HOME}/.config/goldengate/aurora-complete"
chown -R "$USER_NAME:$USER_NAME" "${USER_HOME}/.config" 2>/dev/null || true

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

# Aurora 上游实测过的内存 / THP / zram 调优（不启用 scx 调度器，保持镜像轻量）
# 这些文件在 Live 和装到硬盘后的系统都会随开机自动应用；provision 中还会运行时补一次 sysctl。
AURORA_PERF="/usr/share/aurora/performance/system"
echo "[Goldengate] 写入内存 / THP / zram 调优配置"
install -d /etc/systemd/zram-generator.conf.d /etc/sysctl.d /etc/tmpfiles.d /etc/udev/rules.d
cat >/etc/systemd/zram-generator.conf.d/00-goldengate-zram.conf <<'ZRAMEOF'
# GoldenGate OS — zram 基础配置（压缩算法由 Aurora 调优覆盖为 lz4）
[zram0]
zram-size = min(ram / 2, 8192)
swap-priority = 100
fs-type = swap
ZRAMEOF
if [[ -f "$AURORA_PERF/90-aurora-zram.conf" ]]; then
  install -m644 "$AURORA_PERF/90-aurora-zram.conf" /etc/systemd/zram-generator.conf.d/90-aurora-zram.conf
  install -m644 "$AURORA_PERF/thp.conf" /etc/tmpfiles.d/99-goldengate-thp.conf
  install -m644 "$AURORA_PERF/99-aurora-memory.conf" /etc/sysctl.d/99-goldengate-memory.conf
  install -m644 "$AURORA_PERF/99-zram-swappiness.rules" /etc/udev/rules.d/99-goldengate-zram-swappiness.rules
else
  echo "[Goldengate] 警告: 未找到 $AURORA_PERF，跳过 Aurora 系统级调优文件"
fi

echo "[Goldengate] Aurora 集成文件已就绪（首次登录由 goldengate-provision 应用桌面）"
