#!/usr/bin/env bash
# ============================================================================
# GoldenGate OS — archiso 构建期 chroot 定制脚本（mkarchiso 自动执行）
# 作用：生成 Live 桌面用户、中文环境，并应用 GoldenGate 主题与自动登录配置
# ============================================================================
set -euo pipefail

SRC=/opt/goldengate/src
UP=/opt/goldengate/upstream

echo "[Goldengate] customize_airootfs: 时区 / 语言 / Live 用户 / 主题 ..."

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

# ---- 安装第三方中文应用（WPS Office / 微信 / QQ，由 scripts/build-aur.sh 提前打好包）----
AURPKGS=/opt/goldengate/aurpkgs
if compgen -G "$AURPKGS/*.pkg.tar.zst" >/dev/null; then
  echo "[Goldengate] 安装第三方中文应用：WPS Office / 微信 / QQ ..."
  PACMAN_NOSPACE=/tmp/pacman-nospace.conf
  cp /etc/pacman.conf "$PACMAN_NOSPACE"
  sed -i 's/^CheckSpace/#CheckSpace/' "$PACMAN_NOSPACE"
  pacman -U --config "$PACMAN_NOSPACE" --noconfirm --needed "$AURPKGS"/*.pkg.tar.zst
  rm -f "$PACMAN_NOSPACE"
  update-desktop-database /usr/share/applications >/dev/null 2>&1 || true
  update-mime-database /usr/share/mime >/dev/null 2>&1 || true
  fc-cache -f >/dev/null 2>&1 || true
  # 默认用 WPS 打开 Office 文档（Word / Excel / PowerPoint / PDF）
  for m in \
    application/msword application/vnd.ms-word \
    application/vnd.openxmlformats-officedocument.wordprocessingml.document \
    application/rtf text/rtf; do
    runuser -u goldengate -- env HOME=/home/goldengate xdg-mime default wps-office-wps.desktop "$m" >/dev/null 2>&1 || true
  done
  for m in \
    application/vnd.ms-excel application/vnd.ms-excel.sheet.macroenabled.12 \
    application/vnd.openxmlformats-officedocument.spreadsheetml.sheet \
    text/csv application/csv; do
    runuser -u goldengate -- env HOME=/home/goldengate xdg-mime default wps-office-et.desktop "$m" >/dev/null 2>&1 || true
  done
  for m in \
    application/vnd.ms-powerpoint application/vnd.ms-powerpoint.presentation.macroenabled.12 \
    application/vnd.openxmlformats-officedocument.presentationml.presentation; do
    runuser -u goldengate -- env HOME=/home/goldengate xdg-mime default wps-office-wpp.desktop "$m" >/dev/null 2>&1 || true
  done
  runuser -u goldengate -- env HOME=/home/goldengate xdg-mime default wps-office-pdf.desktop application/pdf >/dev/null 2>&1 || true
else
  echo "[Goldengate] 未找到 /opt/goldengate/aurpkgs，跳过第三方应用安装"
fi

# ---- 应用 GoldenGate 主题（系统资源 + SDDM + 用户 KDE 配置）----
bash "$SRC/scripts/apply-theme.sh" \
  --user goldengate --home /home/goldengate \
  --appearance dark --upstream "$UP" --src "$SRC" --no-layout

# ---- XDG 用户目录（桌面/下载/文档…）----
runuser -u goldengate -- env HOME=/home/goldengate xdg-user-dirs-update >/dev/null 2>&1 || true

# ---- 安装器入口：放到应用菜单（保持 macOS 风格的空桌面，桌面只留小组件与 Dock）----
mkdir -p /usr/share/applications
cat > /usr/share/applications/goldengate-install-live.desktop <<'DESKTOP'
[Desktop Entry]
Type=Application
Name=安装 GoldenGate OS
Name[en]=Install GoldenGate OS
Comment=把 GoldenGate OS 安装到硬盘（会清空所选磁盘）
Exec=konsole --hold -e sudo /usr/local/bin/goldengate-install-live
Icon=drive-harddisk
Terminal=false
Categories=System;Installer;
DESKTOP
chmod 644 /usr/share/applications/goldengate-install-live.desktop
rm -f /home/goldengate/Desktop/goldengate-install.desktop

# ---- 清理构建缓存，减小 ISO 体积 ----
rm -rf /var/cache/pacman/pkg/*

echo "[Goldengate] customize_airootfs 完成"
