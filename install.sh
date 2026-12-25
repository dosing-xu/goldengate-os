#!/usr/bin/env bash
# shellcheck disable=SC1111
# ============================================================================
# GoldenGate OS 安装器 —— 在 Arch Linux 环境（Live ISO 或安装介质）中把
# “macOS 12 Monterey 视觉基线”的 Arch Linux 自研桌面系统安装到硬盘。
#
# 用法:
#   sudo ./install.sh                         自动识别唯一磁盘并直接安装
#   sudo ./install.sh --disk /dev/nvme0n1     指定目标磁盘（整盘清空！）
#   sudo ./install.sh --disk /dev/sda --appearance dark --password 你的密码
#   sudo ./install.sh --dual-boot --disk /dev/nvme0n1  双系统：保留 Windows，仅使用未分配空间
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
DUAL_BOOT=0
MIN_DUAL_ROOT_GIB=20

usage() {
  cat <<'EOF'
GoldenGate OS 安装器（Arch Linux + macOS 12 Monterey 风格自研桌面）

用法: sudo ./install.sh [选项]
  --disk DEV         目标磁盘整盘（如 /dev/nvme0n1、/dev/sda）。不指定时自动选择唯一的非移动磁盘
  --user NAME        桌面用户名（默认 goldengate）
  --password PASS    用户密码（默认 goldengate，安装后建议修改）
  --hostname NAME    主机名（默认 goldengate）
  --appearance M     默认外观 light|dark（默认 light；两种外观都会安装，可随时切换）
  --timezone TZ      时区（默认 Asia/Shanghai）
  --swap-size SIZE   交换文件大小，如 4G；0 表示不创建（默认 4G）
  --dual-boot        双系统模式：保留现有 Windows 分区与 ESP，只使用磁盘上的未分配空间
                     （仅 UEFI；需先在 Windows 磁盘管理中压缩卷腾出至少 20GiB 未分配空间）
  --yes, -y          不做最终确认
  --dry-run          只打印安装计划，不修改任何磁盘
  --theme-only       不安装系统，只为当前 Arch 桌面应用/刷新 GoldenGate 主题
  -h, --help         显示帮助

示例:
  sudo ./install.sh --disk /dev/nvme0n1 --yes
  sudo ./install.sh --dual-boot --disk /dev/nvme0n1
  sudo ./install.sh --dual-boot --disk /dev/nvme0n1 --dry-run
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
    --dual-boot) DUAL_BOOT=1; shift ;;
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
  gg_die "--theme-only 在 2.0 中改为由 Live ISO 首次登录自动应用自研 GoldenGate Shell；请在 GoldenGate OS 2.0 Live 环境中安装到硬盘"
fi

# ============================================================================
# 模式 B：全新安装到硬盘
# ============================================================================
if [[ "$DRY_RUN" -ne 1 ]]; then
  [[ "$(id -u)" -eq 0 ]] || gg_die "安装系统需要 root 权限，请使用 sudo"
  gg_is_arch || gg_die "请在 Arch Linux Live 环境（GoldenGate OS ISO / Arch 官方安装介质）中运行"
  local_missing=0
  for tool in pacstrap genfstab arch-chroot sgdisk mkfs.fat mkfs.ext4 blkid lsblk parted partprobe mkswap fallocate rsync; do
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
P_ESP=""
P_BOOT=""
P_ROOT=""
DUAL_ESP=""
DUAL_FREE_START=""
DUAL_FREE_END=""
DUAL_FREE_SECTORS=0
BOOT_NUM=""
ROOT_NUM=""
BOOT_SECTORS=$((1024 * 1024 * 1024 / 512)) # 1 GiB，XBOOTLDR 启动分区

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

find_existing_esp() {
  lsblk -nrpo NAME,PARTTYPE,FSTYPE "$DISK" 2>/dev/null \
    | awk '$2=="c12a7328-f81f-11d2-ba4b-00a0c93ec93b" {print $1; exit}'
}

if [[ "$DUAL_BOOT" -eq 1 ]]; then
  if [[ "$FIRMWARE" != "uefi" ]]; then
    gg_die "--dual-boot 仅支持 UEFI 启动；当前检测到 BIOS/Legacy 启动模式，无法安全保留 Windows 引导"
  fi
  if [[ -z "$DISK" || ! -b "$DISK" ]]; then
    [[ "$DRY_RUN" -eq 1 ]] || gg_die "--dual-boot 需要指定有效的目标磁盘"
  else
    DUAL_ESP="$(find_existing_esp)"
    [[ -n "$DUAL_ESP" ]] || gg_die "未在 $DISK 上找到现有 EFI 系统分区（ESP），无法保留 Windows 双系统"
    P_ESP="$DUAL_ESP"
    if lsblk -nrpo FSTYPE "$DISK" 2>/dev/null | grep -qiE 'bitlocker'; then
      gg_die "检测到 BitLocker 加密分区：请先在 Windows 中暂停/关闭 BitLocker 并备份恢复密钥后再装双系统"
    fi
    PARTED_OUT="$(parted -sm "$DISK" unit s print free 2>/dev/null || true)"
    FREE_LINE="$(awk -F: '
      $5 ~ /^free/ {
        s=$2; e=$3; gsub(/s/,"",s); gsub(/s/,"",e);
        n=e-s+1;
        if (n>max) { max=n; bs=s; be=e }
      }
      END { if (max>0) print bs, be, max }
    ' <<<"$PARTED_OUT")"
    read -r DUAL_FREE_START DUAL_FREE_END DUAL_FREE_SECTORS <<<"$FREE_LINE" || true
    if [[ -z "${DUAL_FREE_START:-}" ]]; then
      gg_die "未找到未分配空间。请先在 Windows 磁盘管理中压缩卷，腾出至少 ${MIN_DUAL_ROOT_GIB}GiB 未分配空间"
    fi
    BOOT_START=$(( (DUAL_FREE_START + 2047) / 2048 * 2048 ))
    BOOT_END=$((BOOT_START + BOOT_SECTORS - 1))
    ROOT_START=$(( (BOOT_END + 1 + 2047) / 2048 * 2048 ))
    ROOT_END="$DUAL_FREE_END"
    ROOT_SECTORS=$((ROOT_END - ROOT_START + 1))
    if (( ROOT_SECTORS <= 0 || ROOT_SECTORS < MIN_DUAL_ROOT_GIB * 1024 * 1024 * 1024 / 512 )); then
      gg_die "未分配空间不足：至少需要 ${MIN_DUAL_ROOT_GIB}GiB 给根分区（另需 1GiB /boot）；当前最大连续未分配空间约 $((DUAL_FREE_SECTORS / 2048 / 1024)) GiB"
    fi
    MAX_PART_NUM="$(awk -F: '$1 ~ /^[0-9]+$/ { if ($1 > m) m=$1 } END { print m+0 }' <<<"$PARTED_OUT")"
    BOOT_NUM=$((MAX_PART_NUM + 1))
    ROOT_NUM=$((MAX_PART_NUM + 2))
    P_BOOT="${PART_PREFIX}${BOOT_NUM}"
    P_ROOT="${PART_PREFIX}${ROOT_NUM}"
  fi
else
  P_ESP="${PART_PREFIX}1"
  P_ROOT="${PART_PREFIX}2"   # 分区 1 固定为 ESP(UEFI) 或 BIOS boot(BIOS)，分区 2 始终是根分区
  [[ "$FIRMWARE" == "uefi" ]] || P_ESP=""
fi

PKGS=()
mapfile -t PKGS < <(gg_package_list target "$FIRMWARE" "$UCODE")

net_mirror_reachable() {
  local url
  for url in \
    "https://mirrors.aliyun.com/archlinux/core/os/x86_64/core.db" \
    "https://mirrors.tuna.tsinghua.edu.cn/archlinux/core/os/x86_64/core.db" \
    "https://mirrors.ustc.edu.cn/archlinux/core/os/x86_64/core.db" \
    "https://geo.mirror.pkgbuild.com/core/os/x86_64/core.db"; do
    if command -v curl >/dev/null 2>&1 && \
       curl -fsSI --connect-timeout 4 --max-time 8 -o /dev/null "$url" 2>/dev/null; then
      return 0
    fi
  done
  return 1
}

# ---- 预演模式 ----
if [[ "$DRY_RUN" -eq 1 ]]; then
  if [[ "$DUAL_BOOT" -eq 1 ]]; then
    PART_PLAN="GPT 双系统（保留现有分区）: 现有 ESP ${DUAL_ESP:-<未找到>}（不格式化，挂载 /efi）+ ${P_BOOT:-<新分区>} (1G ext4 XBOOTLDR, 挂载 /boot) + ${P_ROOT:-<新分区>} (剩余未分配空间 $((DUAL_FREE_SECTORS/2048/1024))GiB, ext4, 挂载 /)"
    STEP_PLAN="1) 不执行 sgdisk --zap-all；仅在未分配空间创建 GG-BOOT / GG-ROOT 两个新分区（现有 Windows 分区与 ESP 不动）
                2) 仅格式化新建的 ext4 分区；现有 ESP 直接挂载    3) pacstrap 安装系统与桌面
                4) 复制 /opt/goldengate 资源  5) arch-chroot 写入配置、用户、引导(systemd-boot/GRUB)、自研 Shell 集成
                6) 卸载并提示重启（开机菜单可选 GoldenGate OS 或 Windows）"
  elif [[ "$FIRMWARE" == "uefi" ]]; then
    PART_PLAN="GPT: ${P_ESP} (1G, FAT32 ESP, 挂载 /boot) + ${P_ROOT} (剩余空间, ext4, 挂载 /)"
    STEP_PLAN="1) sgdisk 清空并分区  2) mkfs.fat / mkfs.ext4  3) pacstrap 安装系统与桌面
                4) 复制 /opt/goldengate 资源  5) arch-chroot 写入配置、用户、引导(systemd-boot/GRUB)、自研 Shell 集成
                6) 卸载并提示重启"
  else
    PART_PLAN="GPT: ${PART_PREFIX}1 (8M, BIOS boot 分区) + ${P_ROOT} (剩余空间, ext4, 挂载 /)"   # P_ROOT=${PART_PREFIX}2
    STEP_PLAN="1) sgdisk 清空并分区  2) mkfs.fat / mkfs.ext4  3) pacstrap 安装系统与桌面
                4) 复制 /opt/goldengate 资源  5) arch-chroot 写入配置、用户、引导(systemd-boot/GRUB)、自研 Shell 集成
                6) 卸载并提示重启"
  fi
  cat <<EOF

===================== GoldenGate OS 安装计划（--dry-run，未做任何修改） =====================
安装模式      : $([[ "$DUAL_BOOT" -eq 1 ]] && echo "双系统（保留现有 Windows 分区与 ESP）" || echo "单系统（整盘清空）")
目标磁盘      : ${DISK:-<未指定/无法识别>}   (${FIRMWARE^^} 启动, 微码: ${UCODE})
分区方案      : ${PART_PLAN}
交换文件      : ${SWAP_SIZE} (/swapfile)（0 表示不创建）
主机名/时区   : ${HOST_NAME} / ${TIMEZONE}
用户          : ${USER_NAME}（密码: ${USER_PASSWORD}，加入 wheel 组并启用 sudo）
桌面层        : 自研 GoldenGate Shell（macOS 12 Monterey 视觉基线）+ 橙子品牌 + 中文输入法 + 性能档位
桌面环境      : KDE Plasma 6 (Wayland) + SDDM + Firefox + fcitx5 拼音 + 自研菜单栏/Dock/控制中心
软件包数量    : ${#PKGS[@]} 个（全部来自 Arch 官方仓库）
软件包        : ${PKGS[*]}
将执行的步骤  : ${STEP_PLAN}
============================================================================================
EOF
  exit 0
fi

# ---- 网络预检：未联网时绝不做任何磁盘改动 ----
if ! net_mirror_reachable; then
  gg_die "未检测到可用的安装源网络。请先连接 Wi-Fi、插入网线，或使用手机 USB 共享网络后再安装（桌面图标启动会自动弹出联网向导）。"
fi
gg_ok "网络预检通过：可以访问 Arch 安装源"

# 双系统安装前校验现有 ESP 可用空间与 Windows 引导文件（只读挂载，不修改任何内容）
if [[ "$DUAL_BOOT" -eq 1 ]]; then
  ESP_CHECK_DIR="$(mktemp -d /run/gg-esp.XXXXXX)"
  if ! mount -o ro "$DUAL_ESP" "$ESP_CHECK_DIR"; then
    rmdir "$ESP_CHECK_DIR" 2>/dev/null || true
    gg_die "无法挂载现有 ESP：$DUAL_ESP"
  fi
  ESP_AVAIL_MB="$(df -Pm "$ESP_CHECK_DIR" | awk 'NR==2{print $4}')"
  DUAL_HAS_WIN=0
  [[ -f "$ESP_CHECK_DIR/EFI/Microsoft/Boot/bootmgfw.efi" ]] && DUAL_HAS_WIN=1
  umount "$ESP_CHECK_DIR" || true
  rmdir "$ESP_CHECK_DIR" 2>/dev/null || true
  if (( ${ESP_AVAIL_MB:-0} < 16 )); then
    gg_die "现有 ESP（$DUAL_ESP）可用空间不足 16MiB，无法安全写入 systemd-boot；请先在 Windows 中确认 ESP 空间"
  fi
  if [[ "$DUAL_HAS_WIN" -eq 1 ]]; then
    gg_ok "检测到 Windows Boot Manager（EFI/Microsoft/Boot/bootmgfw.efi），将原样保留"
  else
    gg_warn "现有 ESP 内未发现 EFI/Microsoft/Boot/bootmgfw.efi；仍继续安装，但开机菜单未必自动显示 Windows"
  fi
fi

# ---- 最终确认 ----
if [[ "$ASSUME_YES" -ne 1 && -t 0 ]]; then
  echo
  if [[ "$DUAL_BOOT" -eq 1 ]]; then
    echo "即将在 $DISK 的未分配空间安装 GoldenGate OS（保留现有 Windows 分区与 ESP，不整盘清空）。"
    echo "将新建：$P_BOOT（1GiB /boot）、$P_ROOT（其余未分配空间，ext4 /）；现有 ESP $DUAL_ESP 不格式化。"
  else
    echo "即将把 GoldenGate OS 安装到 $DISK（整盘数据将被清空！）"
  fi
  read -r -p "确认继续请输入 yes: " ans || ans=""
  [[ "$ans" == "yes" ]] || gg_die "已取消"
fi

# ---- 1. 分区与格式化 ----
if [[ "$DUAL_BOOT" -eq 1 ]]; then
  gg_step "1/7 在未分配空间创建双系统分区并挂载（保留 Windows 与现有 ESP）"
  swapoff -a 2>/dev/null || true
  for p in "${DISK}"?*; do [[ -b "$p" ]] && umount "$p" 2>/dev/null || true; done
  umount -R /mnt 2>/dev/null || true
  umount "$DUAL_ESP" 2>/dev/null || true

  sgdisk --set-alignment=2048 \
    --new="${BOOT_NUM}:${BOOT_START}:${BOOT_END}" --typecode="${BOOT_NUM}:EA00" --change-name="${BOOT_NUM}:GG-BOOT" \
    --new="${ROOT_NUM}:${ROOT_START}:${ROOT_END}" --typecode="${ROOT_NUM}:8300" --change-name="${ROOT_NUM}:GG-ROOT" \
    "$DISK" >/dev/null
  partprobe "$DISK" 2>/dev/null || true
  udevadm settle 2>/dev/null || true
  sleep 1
  P_BOOT="$(lsblk -nrpo NAME,PARTLABEL "$DISK" 2>/dev/null | awk '$2=="GG-BOOT" {print $1; exit}')"
  P_ROOT="$(lsblk -nrpo NAME,PARTLABEL "$DISK" 2>/dev/null | awk '$2=="GG-ROOT" {print $1; exit}')"
  [[ -b "${P_BOOT:-}" ]] || gg_die "新启动分区未出现（PARTLABEL=GG-BOOT）"
  [[ -b "${P_ROOT:-}" ]] || gg_die "新根分区未出现（PARTLABEL=GG-ROOT）"

  # 只格式化新建分区，绝不格式化现有 ESP / Windows 分区
  mkfs.ext4 -F -L GG-BOOT "$P_BOOT" >/dev/null
  mkfs.ext4 -F -L GOLDENGATE "$P_ROOT" >/dev/null

  mount "$P_ROOT" /mnt
  mkdir -p /mnt/boot /mnt/efi
  mount "$P_BOOT" /mnt/boot
  mount "$DUAL_ESP" /mnt/efi
  gg_ok "双系统分区完成：现有 ESP $DUAL_ESP（未格式化）已挂载 /efi，新建 $P_BOOT → /boot，$P_ROOT → /"
else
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
fi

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

# 复制固定版本的图标 / 窗口装饰 / 登录主题上游资源，供目标系统离线安装与切换外观
if [[ -f /opt/goldengate/upstream/WhiteSur-kde/install.sh && -f /opt/goldengate/upstream/WhiteSur-icon-theme/install.sh && -f /opt/goldengate/upstream/MacTahoe-icon-theme/cursors/install.sh ]]; then
  rsync -a --delete /opt/goldengate/upstream/ /mnt/opt/goldengate/upstream/
  gg_ok "桌面图标 / 窗口装饰 / 登录主题资源已复制（离线可用）"
else
  gg_die "缺少 /opt/goldengate/upstream 主题资源，请在 GoldenGate OS 2.0 Live ISO 中运行"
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

# ISO 内置的 GTX 1050 Ti 580xx 离线驱动：仅当目标显卡匹配时复制到目标系统，其它显卡一律不动
NVIDIA_PACK_SRC="/opt/goldengate/nvidia-offline"
if [[ -d "$NVIDIA_PACK_SRC" ]]; then
  if [[ -x "$NVIDIA_PACK_SRC/goldengate-nvidia" ]] && \
     "$NVIDIA_PACK_SRC/goldengate-nvidia" detect-1050ti >/dev/null 2>&1; then
    mkdir -p /mnt/opt/goldengate/nvidia-offline
    rsync -a --delete "$NVIDIA_PACK_SRC"/ /mnt/opt/goldengate/nvidia-offline/
    gg_ok "检测到 GTX 1050 Ti：ISO 内置的 NVIDIA 580xx 离线驱动将安装到目标系统"
  else
    gg_info "未检测到 GTX 1050 Ti：跳过 NVIDIA 580xx 驱动，目标机使用默认显卡驱动"
  fi
fi

# ---- 5. chroot 内配置 ----
gg_step "5/7 在目标系统内写入配置、用户、引导与主题（arch-chroot）"
ROOT_SRC="$(blkid -s PARTUUID -o value "$P_ROOT" 2>/dev/null || true)"
[[ -n "$ROOT_SRC" ]] || gg_die "无法读取 $P_ROOT 的 PARTUUID"
ESP_SRC=""
BOOT_SRC=""
if [[ "$FIRMWARE" == "uefi" ]]; then
  ESP_SRC="$(blkid -s PARTUUID -o value "$P_ESP" 2>/dev/null || true)"
fi
if [[ "$DUAL_BOOT" -eq 1 ]]; then
  BOOT_SRC="$(blkid -s PARTUUID -o value "$P_BOOT" 2>/dev/null || true)"
  [[ -n "$BOOT_SRC" ]] || gg_die "无法读取 $P_BOOT 的 PARTUUID"
fi

cp -f /etc/resolv.conf /mnt/etc/resolv.conf 2>/dev/null || true

CHROOT_ARGS=(
  --user "$USER_NAME"
  --password "$USER_PASSWORD"
  --hostname "$HOST_NAME"
  --timezone "$TIMEZONE"
  --appearance "$APPEARANCE"
  --firmware "$FIRMWARE"
  --disk "$DISK"
  --root-part "$P_ROOT"
  --root-partuuid "$ROOT_SRC"
  --esp-part "${P_ESP:-}"
  --esp-partuuid "${ESP_SRC:-}"
  --src /opt/goldengate/src
  --upstream /opt/goldengate/upstream
)
if [[ "$DUAL_BOOT" -eq 1 ]]; then
  CHROOT_ARGS+=(--dual-boot --boot-part "$P_BOOT" --boot-partuuid "$BOOT_SRC")
fi
arch-chroot /mnt /bin/bash /opt/goldengate/src/scripts/chroot-setup.sh "${CHROOT_ARGS[@]}"

# ---- 6. 收尾 ----
gg_step "6/7 卸载目标系统"
sync
umount -R /mnt
gg_ok "已卸载 /mnt"

gg_step "7/7 安装完成"
cat <<EOF

  ██████  GoldenGate OS 安装完成  ██████

  系统      : Arch Linux + KDE Plasma 6 (Wayland) + 自研 GoldenGate Shell（macOS 12 Monterey 视觉基线）
  安装模式  : $([[ "$DUAL_BOOT" -eq 1 ]] && echo "双系统（保留 Windows；现有 ESP $DUAL_ESP 未格式化）" || echo "单系统（目标盘已清空）")
  启动方式  : $([[ "$FIRMWARE" == "uefi" ]] && echo "UEFI systemd-boot" || echo "Legacy BIOS GRUB")
  登录用户  : ${USER_NAME}
  登录密码  : ${USER_PASSWORD}    （首次进入后请用 passwd 修改）
  中文输入  : fcitx5 拼音（Ctrl+Space 切换）
  Spotlight : Command(Super/Windows 键) + Space 呼出 KRunner 搜索
  Mission Control : Super + W 打开概览
  性能档位  : goldengate-perftier status   （1050 Ti 4K 默认 balanced；可切换 full / low）
  显卡驱动  : GTX 1050 Ti 自动安装 ISO 内置的 NVIDIA 580xx 离线驱动；其他显卡使用系统默认驱动
  应用商店  : 联网后首次打开“软件商店”会自动刷新软件源

  现在可以拔出安装介质并重启： reboot
EOF