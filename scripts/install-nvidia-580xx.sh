#!/usr/bin/env bash
# ============================================================================
# GoldenGate OS — NVIDIA 580xx 离线驱动安装器（GTX 1050 Ti / Pascal）
# 用法:
#   sudo ./install-nvidia-580xx.sh [--packages DIR] [--auto] [--force]
#   --auto    仅在检测到 NVIDIA 显卡时安装（供 GoldenGate OS 安装器/自动化调用）
#   --force   未检测到 NVIDIA 显卡也安装（不推荐，仅用于打包后制作离线系统）
# ============================================================================
set -euo pipefail

HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PKGS="$HERE/packages"
AUTO=0
FORCE=0
while [[ $# -gt 0 ]]; do
  case "$1" in
    --packages) PKGS="${2:?}"; shift 2 ;;
    --auto) AUTO=1; shift ;;
    --force) FORCE=1; shift ;;
    -h|--help) sed -n '2,9p' "$0"; exit 0 ;;
    *) echo "未知参数: $1" >&2; exit 2 ;;
  esac
done

log() { printf '[goldengate-nvidia] %s\n' "$*"; }
die() { printf '[goldengate-nvidia] 错误: %s\n' "$*" >&2; exit 1; }

[[ "$(id -u)" -eq 0 ]] || die "需要 root 权限，请用 sudo 运行"
[[ -d "$PKGS" ]] || die "缺少离线软件包目录: $PKGS"
compgen -G "$PKGS/*.pkg.tar.zst" >/dev/null || die "离线软件包目录为空: $PKGS"

gpu_info="$(lspci -nn 2>/dev/null | grep -Ei 'VGA compatible controller|3D controller|Display controller' | grep -Ei '10de:|NVIDIA' || true)"
if [[ -z "$gpu_info" ]]; then
  if [[ "$AUTO" -eq 1 ]]; then
    log "未检测到 NVIDIA 显卡，跳过 NVIDIA 580xx 驱动安装。"
    exit 0
  fi
  if [[ "$FORCE" -ne 1 ]]; then
    die "未检测到 NVIDIA 显卡；如确需强制安装请加 --force"
  fi
else
  printf '[goldengate-nvidia] 检测到显卡: %s\n' "$gpu_info"
  if ! grep -Eqi 'GTX[[:space:]]*1050[[:space:]]*Ti|\[10de:1c8[02]\]|Pascal|GP107' <<<"$gpu_info"; then
    log "提示: 当前离线驱动为 580xx 遗留分支，主要适配 GTX 1050 Ti 等 Pascal 显卡；将按 NVIDIA 显卡尝试安装。"
  fi
fi

# 确认目标内核与 headers 匹配（DKMS 编译需要）
if [[ -d /usr/lib/modules ]]; then
  KVER="$(find /usr/lib/modules -mindepth 1 -maxdepth 1 -type d -printf '%f\n' | head -n1 || true)"
  if [[ -n "$KVER" ]]; then
    log "目标内核: $KVER"
    if [[ ! -e "/usr/lib/modules/$KVER/build" && ! -d "/usr/src/linux-headers-$KVER" ]]; then
      log "未发现内核头文件，尝试通过 pacman 安装 linux-headers ..."
      pacman -S --noconfirm --needed linux-headers || die "缺少 linux-headers，无法编译 DKMS 模块"
    fi
  fi
fi

log "安装 NVIDIA 580xx 离线包（nvidia-580xx-utils / nvidia-580xx-dkms / opencl-nvidia-580xx 及依赖）..."
CONF=/tmp/pacman-nospace-goldengate-nvidia.conf
cp /etc/pacman.conf "$CONF"
sed -i 's/^CheckSpace/#CheckSpace/' "$CONF"
trap 'rm -f "$CONF"' EXIT
pacman -U --config "$CONF" --noconfirm --needed "$PKGS"/*.pkg.tar.zst

# 安装脚本自带 goldengate-nvidia 助手（独立驱动包中包含；ISO 内也可从源码复制）
if [[ -f "$HERE/goldengate-nvidia" ]]; then
  install -Dm755 "$HERE/goldengate-nvidia" /usr/local/bin/goldengate-nvidia
elif [[ -f "$HERE/../src/scripts/goldengate-nvidia" ]]; then
  install -Dm755 "$HERE/../src/scripts/goldengate-nvidia" /usr/local/bin/goldengate-nvidia
fi

# 如果 pacman hook 没有为当前目标内核编译模块，主动调用 dkms 兜底
if [[ -n "${KVER:-}" ]]; then
  if ! ls "/usr/lib/modules/$KVER"/extramodules/nvidia.ko* "/usr/lib/modules/$KVER"/updates/dkms/nvidia.ko* >/dev/null 2>&1; then
    log "DKMS 模块尚未生成，手动触发 dkms autoinstall -k $KVER ..."
    dkms autoinstall -k "$KVER" || true
  fi
  if ! ls "/usr/lib/modules/$KVER"/extramodules/nvidia.ko* "/usr/lib/modules/$KVER"/updates/dkms/nvidia.ko* >/dev/null 2>&1; then
    dkms status || true
    die "NVIDIA 内核模块未成功编译；请检查 dkms status 与 /var/lib/dkms 日志"
  fi
  log "NVIDIA 内核模块已生成: $KVER"
fi

if [[ -x /usr/local/bin/goldengate-nvidia ]]; then
  /usr/local/bin/goldengate-nvidia setup
elif [[ -f "$HERE/../src/scripts/goldengate-nvidia" ]]; then
  bash "$HERE/../src/scripts/goldengate-nvidia" setup
else
  # 极简兜底：至少写入 nouveau 黑名单
  printf 'blacklist nouveau\noptions nouveau modeset=0\n' >/etc/modprobe.d/goldengate-nvidia-blacklist.conf
  printf 'options nvidia_drm modeset=1 fbdev=1\n' >/etc/modprobe.d/goldengate-nvidia.conf
  command -v mkinitcpio >/dev/null 2>&1 && mkinitcpio -P || true
fi

log "完成。重启后即可使用 NVIDIA 580xx 闭源驱动（GTX 1050 Ti）。"
log "重启后可运行: goldengate-nvidia status / goldengate-perftier auto"