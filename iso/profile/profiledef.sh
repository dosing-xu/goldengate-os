#!/usr/bin/env bash
# GoldenGate OS — archiso profile 定义（基于 Arch 官方 releng profile 修改）
# shellcheck disable=SC2034

iso_name="goldengate-os"
iso_label="GGOS2_$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y%m)"
iso_publisher="GoldenGate OS (Arch Linux) <https://github.com/dosing-xu/goldengate-os>"
iso_application="GoldenGate OS 2.0 — Arch Linux + KDE + Aurora 仿 macOS 桌面（Live + 安装器）"
iso_version="2.0.$(date --date="@${SOURCE_DATE_EPOCH:-$(date +%s)}" +%Y.%m.%d)"
install_dir="arch"
bootmodes=('bios.syslinux'
           'uefi.systemd-boot')
pacman_conf="pacman.conf"
airootfs_image_type="squashfs"
airootfs_image_tool_options=('-comp' 'zstd' '-Xcompression-level' '15' '-b' '1M')
bootstrap_tarball_compression=('zstd' '-c' '-T0' '--auto-threads=logical' '--long' '-19')
file_permissions=(
  ["/etc/shadow"]="0:0:400"
  ["/etc/gshadow"]="0:0:400"
  ["/etc/sudoers.d"]="0:0:750"
  ["/etc/sudoers.d/10-goldengate-live"]="0:0:440"
  ["/root"]="0:0:750"
  ["/root/.automated_script.sh"]="0:0:755"
  ["/root/.gnupg"]="0:0:700"
  ["/root/customize_airootfs.sh"]="0:0:755"
  ["/usr/local/bin/choose-mirror"]="0:0:755"
  ["/usr/local/bin/Installation_guide"]="0:0:755"
  ["/usr/local/bin/livecd-sound"]="0:0:755"
  ["/usr/local/bin/goldengate-install-live"]="0:0:755"
  ["/usr/local/bin/goldengate-net-setup"]="0:0:755"
  ["/opt/goldengate/nvidia-offline/install-nvidia-580xx.sh"]="0:0:755"
  ["/opt/goldengate/nvidia-offline/goldengate-nvidia"]="0:0:755"
  ["/opt/goldengate/src/install.sh"]="0:0:755"
  ["/opt/goldengate/src/iso/build.sh"]="0:0:755"
  ["/opt/goldengate/src/scripts/apply-theme.sh"]="0:0:755"
  ["/opt/goldengate/src/scripts/chroot-setup.sh"]="0:0:755"
  ["/opt/goldengate/src/scripts/fetch-upstream.sh"]="0:0:755"
  ["/opt/goldengate/src/scripts/goldengate-layout"]="0:0:755"
  ["/opt/goldengate/src/scripts/goldengate-appearance"]="0:0:755"
  ["/opt/goldengate/src/scripts/goldengate-provision"]="0:0:755"
  ["/opt/goldengate/src/scripts/goldengate-perftune"]="0:0:755"
  ["/opt/goldengate/src/scripts/goldengate-perftier"]="0:0:755"
  ["/opt/goldengate/src/scripts/goldengate-system-tune"]="0:0:755"
  ["/opt/goldengate/src/scripts/goldengate-nvidia"]="0:0:755"
  ["/opt/goldengate/src/scripts/install-nvidia-580xx.sh"]="0:0:755"
  ["/opt/goldengate/src/scripts/setup-goldengate-integration.sh"]="0:0:755"
  ["/opt/goldengate/src/scripts/fetch-aurora.sh"]="0:0:755"
)
