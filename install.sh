#!/usr/bin/env bash
# shellcheck disable=SC1111
# ============================================================================
# GoldenGate OS 安装器 —— 在 Arch Linux 环境（Live ISO 或安装介质）中把
# “macOS 27 Golden Gate 风格” 的 Arch Linux 桌面系统安装到硬盘。
#
# 用法:
#   sudo ./install.sh                         自动识别唯一磁盘并直接安装
#   sudo ./install.sh --disk /dev/nvme0n1     指定目标磁盘（整盘清空！）
#   sudo ./install.sh --disk /dev/sda --appearance dark --password 你的密码
#   sudo ./install.sh --theme-only            不分区不装系统，只给当前 Arch 换肤
#   sudo ./install.sh --dry-run --disk /dev/sda   只打印计划，不做任何改动
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=scripts/lib.sh
source "$SCRIPT_DIR/scripts/lib.sh"
# shellcheck source=scripts/packages.sh
source "$SCRIPT_DIR/scripts/packages.sh"

DISK=""
USER_NAME="goldengate"
USER_PASSWORD="goldengate"
HOST_NAME="goldengate"
APPEARANCE="light"
TIMEZONE="Asia/Shanghai"
SWAP_SIZE="4G"
ASSUME_YES=0
DRY_RUN=0
THEME_ONLY=0

usage() {
  cat <<'EOF'
GoldenGate OS 安装器（Arch Linux + macOS 27 Golden Gate 风格桌面）

用法: sudo ./install.sh [选项]
  --disk DEV         目标磁盘整盘（如 /dev/nvme0n1、/dev/sda）。不指定时自动选择唯一的非移动磁盘
  --user NAME        桌面用户名（默认 goldengate）
  --password PASS    用户密码（默认 goldengate，安装后建议修改）
  --hostname NAME    主机名（默认 goldengate）
  --appearance M     默认外观 light|dark（默认 light；两种外观都会安装，可随时切换）
  --timezone TZ      时区（默认 Asia/Shanghai）
  --swap-size SIZE   交换文件大小，如 4G；0 表示不创建（默认 4G）
  --yes, -y          不做最终确认
  --dry-run          只打印安装计划，不修改任何磁盘
  --theme-only       不安装系统，只为当前 Arch 桌面应用/刷新 GoldenGate 主题
  -h, --help         显示帮助

示例:
  sudo ./install.sh --disk /dev/nvme0n1 --yes
  sudo ./install.sh --theme-only --appearance dark
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --disk) DISK="${2:?}"; shift 2 ;;
    --user) USER_NAME="${2:?}"; shift 2 ;;
    --password) USER_PASSWORD="${2:?}"; shift 2 ;;
    --hostname) HOST_NAME="${2:?}"; shift 2 ;;
    --appearance) APPEARANCE="${2:?}"; shift 2 ;;
    --timezone) TIMEZONE="${2:?}"; shift 2 ;;
    --swap-size) SWAP_SIZE="${2:?}"; shift 2 ;;
    --yes | -y) ASSUME_YES=1; shift ;;
    --dry-run) DRY_RUN=1; shift ;;
    --theme-only) THEME_ONLY=1; shift ;;
    -h | --help) usage; exit 0 ;;
    *) gg_die "未知参数: $1（--help 查看用法）" ;;
  esac
done

case "$APPEARANCE" in light | dark) ;; *) gg_die "--appearance 只能是 light 或 dark" ;; esac

SRC_ROOT="$(readlink -f "$SCRIPT_DIR")"

# ============================================================================
# 模式 A：--theme-only （已有 Arch 一键换肤）
# ============================================================================
if [[ "$THEME_ONLY" -eq 1 ]]; then
  gg_is_arch || gg_die "--theme-only 需要在 Arch Linux 上运行"
  if [[ "$(id -u)" -ne 0 ]]; then
    gg_die "--theme-only 需要 root 权限（用于安装系统级资源与 SDDM 登录主题），请使用 sudo"
  fi
  gg_info "为当前 Arch 系统应用 GoldenGate 主题（外观: $APPEARANCE）"
  exec bash "$SRC_ROOT/scripts/apply-theme.sh" --src "$SRC_ROOT" --appearance "$APPEARANCE"
fi

# ============================================================================
# 模式 B：全新安装到硬盘
# ============================================================================
if [[ "$DRY_RUN" -ne 1 ]]; then
  [[ "$(id -u)" -eq 0 ]] || gg_die "安装系统需要 root 权限，请使用 sudo"
  gg_is_arch || gg_die "请在 Arch Linux Live 环境（GoldenGate OS ISO / Arch 官方安装介质）中运行"
  local_missing=0
  for tool in pacstrap genfstab arch-chroot sgdisk mkfs.fat mkfs.ext4 blkid lsblk rsync; do
    gg_have "$tool" || { gg_err "缺少命令: $tool"; local_missing=1; }
  done
  [[ "$local_missing" -eq 0 ]] || gg_die "缺少安装所需工具，请确认是在 Arch Live 环境中运行"
fi

# ---- 固件 / CPU 检测 ----
if [[ -d /sys/firmware/efi ]]; then FIRMWARE="uefi"; else FIRMWARE="bios"; fi
CPU_VENDOR="$(grep -m1 -s '^vendor_id' /proc/cpuinfo | awk '{print $3}' || true)"
case "$CPU_VENDOR" in
  GenuineIntel) UCODE="intel" ;;
  AuthenticAMD) UCODE="amd" ;;
  *)            UCODE="none" ;;
esac

# ---- 目标磁盘 ----
list_candidate_disks() {
  lsblk -dnpo NAME,TYPE,RM,TRAN 2>/dev/null | awk '$2=="disk" && $3=="0" && $4!="usb" {print $1}'
}
if [[ -z "$DISK" ]]; then
  mapfile -t cands < <(list_candidate_disks || true)
  # 退化：lsblk 不可用时什么也不做
  if [[ "${#cands[@]}" -eq 1 ]]; then
    DISK="${cands[0]}"
    gg_info "自动选择唯一的非移动磁盘: $DISK"
  elif [[ "${#cands[@]}" -eq 0 ]]; then
    [[ "$DRY_RUN" -eq 1 ]] || gg_die "没有找到可用的目标磁盘，请用 --disk /dev/sdX 指定"
  else
    if [[ "$DRY_RUN" -eq 1 || ! -t 0 ]]; then
      gg_err "检测到多块磁盘，请用 --disk 指定要安装的磁盘："
      lsblk -dpo NAME,SIZE,MODEL 2>/dev/null | sed 's/^/    /' >&2
      exit 1
    fi
    echo "检测到多块磁盘，请选择要安装 GoldenGate OS 的磁盘（整盘将被清空）："
    lsblk -dpo NAME,SIZE,MODEL 2>/dev/null | grep -E "^($(IFS='|'; echo "${cands[*]//\//\\/}"))" | nl -w2 -s') ' | sed 's/^/  /'
    echo "  0) 取消"
    read -r -p "输入序号 [0-9]: " choice || choice=0
    if [[ "$choice" =~ ^[0-9]+$ ]] && (( choice >= 1 && choice <= ${#cands[@]} )); then
      DISK="${cands[$((choice - 1))]}"
    else
      gg_die "已取消"
    fi
  fi
fi

if [[ "$DRY_RUN" -ne 1 ]]; then
  [[ -b "$DISK" ]] || gg_die "不是有效的块设备: $DISK"
fi

# 分区命名（nvme/mmcblk/loop 用 p 前缀）
PART_PREFIX="$DISK"
if [[ "$DISK" =~ (nvme|mmcblk|loop|nbd)[0-9]+$ ]]; then PART_PREFIX="${DISK}p"; fi
P_ESP="${PART_PREFIX}1"
P_ROOT="${PART_PREFIX}2"   # 分区 1 固定为 ESP(UEFI) 或 BIOS boot(BIOS)，分区 2 始终是根分区
[[ "$FIRMWARE" == "uefi" ]] || P_ESP=""

# ---- 安全检查：目标磁盘不能是当前运行系统的根盘 / Live 启动盘 ----
if [[ "$DRY_RUN" -ne 1 ]]; then
  root_src="$(findmnt -n -o SOURCE / | sed 's/\[.*//' || true)"
  if [[ -n "$root_src" && "$root_src" == "$DISK"* ]]; then
    gg_die "$DISK 是当前系统的根磁盘，拒绝清空它"
  fi
  if lsblk -nrpo NAME,MOUNTPOINT "$DISK" 2>/dev/null | awk 'NF>1 && $2!="" {print $2}' | grep -qE '^/(run/archiso|iso|bootmnt)'; then
    gg_die "$DISK 是当前 Live 系统的启动盘（U 盘/ISO），请插入另一块磁盘或拔出启动盘后再安装"
  fi
fi

PKGS=()
mapfile -t PKGS < <(gg_package_list target "$FIRMWARE" "$UCODE")

# ---- 预演模式 ----
if [[ "$DRY_RUN" -eq 1 ]]; then
  if [[ "$FIRMWARE" == "uefi" ]]; then
    PART_PLAN="GPT: ${P_ESP} (1G, FAT32 ESP, 挂载 /boot) + ${P_ROOT} (剩余空间, ext4, 挂载 /)"
  else
    PART_PLAN="GPT: ${PART_PREFIX}1 (8M, BIOS boot 分区) + ${P_ROOT} (剩余空间, ext4, 挂载 /)"   # P_ROOT=${PART_PREFIX}2
  fi
  cat <<EOF

===================== GoldenGate OS 安装计划（--dry-run，未做任何修改） =====================
目标磁盘      : ${DISK:-<未指定/无法识别>}   (${FIRMWARE^^} 启动, 微码: ${UCODE})
分区方案      : ${PART_PLAN}
交换文件      : ${SWAP_SIZE} (/swapfile)（0 表示不创建）
主机名/时区   : ${HOST_NAME} / ${TIMEZONE}
用户          : ${USER_NAME}（密码: ${USER_PASSWORD}，加入 wheel 组并启用 sudo）
默认外观      : ${APPEARANCE}（WhiteSur Liquid + MacTahoe 图标 + Kvantum 液态玻璃）
桌面环境      : KDE Plasma 6 (Wayland) + SDDM + Firefox + fcitx5 拼音 + Dolphin/Konsole/Kate 等
软件包数量    : ${#PKGS[@]} 个（全部来自 Arch 官方仓库）
软件包        : ${PKGS[*]}
将执行的步骤  : 1) sgdisk 清空并分区  2) mkfs.fat / mkfs.ext4  3) pacstrap 安装系统与桌面
                4) 复制 /opt/goldengate 资源  5) arch-chroot 写入配置、用户、引导(systemd-boot/GRUB)、主题
                6) 卸载并提示重启
============================================================================================
EOF
  exit 0
fi

# ---- 最终确认 ----
if [[ "$ASSUME_YES" -ne 1 && -t 0 ]]; then
  echo
  echo "即将把 GoldenGate OS 安装到 $DISK（整盘数据将被清空！）"
  read -r -p "确认继续请输入 yes: " ans || ans=""
  [[ "$ans" == "yes" ]] || gg_die "已取消"
fi

# ---- 1. 分区与格式化 ----
gg_step "1/7 分区并格式化 $DISK（${FIRMWARE^^}）"
swapoff -a 2>/dev/null || true
for p in "${DISK}"?*; do [[ -b "$p" ]] && umount "$p" 2>/dev/null || true; done
umount -R /mnt 2>/dev/null || true

sgdisk --zap-all "$DISK" >/dev/null
if [[ "$FIRMWARE" == "uefi" ]]; then
  sgdisk --set-alignment=2048 \
    --new=1:0:+1G --typecode=1:EF00 --change-name=1:"EFI" \
    --new=2:0:0   --typecode=2:8300 --change-name=2:"GoldenGate" \
    "$DISK" >/dev/null
else
  sgdisk --set-alignment=2048 \
    --new=1:0:+8M --typecode=1:EF02 --change-name=1:"BIOSBOOT" \
    --new=2:0:0   --typecode=2:8300 --change-name=2:"GoldenGate" \
    "$DISK" >/dev/null
fi
partprobe "$DISK" 2>/dev/null || true
udevadm settle 2>/dev/null || true
sleep 1
[[ -b "$P_ROOT" ]] || gg_die "分区未出现：$P_ROOT"

if [[ "$FIRMWARE" == "uefi" ]]; then
  mkfs.fat -F32 -n ESP "$P_ESP" >/dev/null
fi
mkfs.ext4 -F -L GOLDENGATE "$P_ROOT" >/dev/null

mount "$P_ROOT" /mnt
if [[ "$FIRMWARE" == "uefi" ]]; then
  mkdir -p /mnt/boot
  mount "$P_ESP" /mnt/boot
fi
gg_ok "分区完成"

# ---- 2. pacstrap ----
gg_step "2/7 安装 Arch Linux + KDE Plasma 6 + 应用（共 ${#PKGS[@]} 个包，需要联网）"
pacstrap -K /mnt "${PKGS[@]}"
gg_ok "软件包安装完成"

# ---- 3. fstab + swap ----
gg_step "3/7 生成 fstab 与交换文件"
genfstab -U /mnt >>/mnt/etc/fstab
if [[ "$SWAP_SIZE" != "0" ]]; then
  fallocate -l "$SWAP_SIZE" /mnt/swapfile
  chmod 600 /mnt/swapfile
  mkswap /mnt/swapfile >/dev/null
  echo "/swapfile none swap defaults 0 0" >>/mnt/etc/fstab
fi
gg_ok "fstab 已生成"

# ---- 4. 复制 GoldenGate 资源到目标系统 ----
gg_step "4/7 复制 GoldenGate 资源到目标系统"
mkdir -p /mnt/opt/goldengate/src /mnt/opt/goldengate/upstream
rsync -a --delete \
  --exclude '.git' --exclude 'out' --exclude '*.iso' \
  --exclude 'iso/profile' --exclude '.github' \
  "$SRC_ROOT"/ /mnt/opt/goldengate/src/

UPSTREAM_COPIED=0
for cand in /opt/goldengate/upstream "$SRC_ROOT/iso/upstream" "$SRC_ROOT/upstream"; do
  if [[ -f "$cand/WhiteSur-kde/install.sh" && -f "$cand/MacTahoe-icon-theme/install.sh" ]]; then
    rsync -a "$cand"/ /mnt/opt/goldengate/upstream/
    UPSTREAM_COPIED=1
    break
  fi
done
if [[ "$UPSTREAM_COPIED" -eq 1 ]]; then
  gg_ok "主题源码已从本地复制（离线可用）"
else
  gg_info "未找到本地主题源码，首次配置时将自动联网下载（约 130 MB）"
fi

# 复制第三方中文应用包（WPS / 微信 / QQ），供目标系统本地离线安装
AUR_SRC=""
for cand in /opt/goldengate/aurpkgs "$SRC_ROOT/../aurpkgs"; do
  if compgen -G "$cand/*.pkg.tar.zst" >/dev/null 2>&1; then AUR_SRC="$cand"; break; fi
done
if [[ -n "$AUR_SRC" ]]; then
  mkdir -p /mnt/opt/goldengate/aurpkgs
  cp -f "$AUR_SRC"/*.pkg.tar.zst /mnt/opt/goldengate/aurpkgs/
  gg_ok "第三方应用包已复制（WPS Office / 微信 / QQ）"
fi

# ---- 5. chroot 内配置 ----
gg_step "5/7 在目标系统内写入配置、用户、引导与主题（arch-chroot）"
ROOT_SRC="$(blkid -s PARTUUID -o value "$P_ROOT" 2>/dev/null || true)"
[[ -n "$ROOT_SRC" ]] || gg_die "无法读取 $P_ROOT 的 PARTUUID"
if [[ "$FIRMWARE" == "uefi" ]]; then
  ESP_SRC="$(blkid -s PARTUUID -o value "$P_ESP" 2>/dev/null || true)"
else
  ESP_SRC=""
fi

cp -f /etc/resolv.conf /mnt/etc/resolv.conf 2>/dev/null || true

arch-chroot /mnt /bin/bash /opt/goldengate/src/scripts/chroot-setup.sh \
  --user "$USER_NAME" \
  --password "$USER_PASSWORD" \
  --hostname "$HOST_NAME" \
  --timezone "$TIMEZONE" \
  --appearance "$APPEARANCE" \
  --firmware "$FIRMWARE" \
  --disk "$DISK" \
  --root-part "$P_ROOT" \
  --root-partuuid "$ROOT_SRC" \
  --esp-part "${P_ESP:-}" \
  --esp-partuuid "${ESP_SRC:-}" \
  --src /opt/goldengate/src \
  --upstream /opt/goldengate/upstream

# ---- 6. 收尾 ----
gg_step "6/7 卸载目标系统"
sync
umount -R /mnt
gg_ok "已卸载 /mnt"

gg_step "7/7 安装完成"
cat <<EOF

  ██████  GoldenGate OS 安装完成  ██████

  系统      : Arch Linux + KDE Plasma 6 (Wayland)，macOS 27 “Golden Gate” 液态玻璃风格
  启动方式  : $([[ "$FIRMWARE" == "uefi" ]] && echo "UEFI systemd-boot" || echo "Legacy BIOS GRUB")
  登录用户  : ${USER_NAME}
  登录密码  : ${USER_PASSWORD}    （首次进入后请用 passwd 修改）
  中文输入  : fcitx5 拼音（Ctrl+Space 切换）
  Spotlight : Command(Super/Windows 键) + Space 呼出 KRunner 搜索
  Mission Control : Super + W 打开概览
  切换外观  : 应用菜单搜索 “切换外观”，或终端执行 goldengate-appearance dark|light

  现在可以拔出安装介质并重启： reboot
EOF