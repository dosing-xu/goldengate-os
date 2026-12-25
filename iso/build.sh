#!/usr/bin/env bash
# ============================================================================
# GoldenGate OS — 构建可启动 ISO（需要 Arch Linux 环境 + root）
#
# 用法:
#   sudo pacman -S --needed archiso rsync git curl
#   sudo bash iso/build.sh
#
# 产物: out/goldengate-os-27.YYYY.MM.DD-x86_64.iso
# 环境变量: OUTDIR（输出目录，默认 <repo>/out）、WORKDIR（mkarchiso 工作目录）
# ============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
PROFILE="$ROOT/iso/profile"
OUT="${OUTDIR:-$ROOT/out}"
WORK="${WORKDIR:-/tmp/goldengate-iso-work}"

if [[ "$(id -u)" -ne 0 ]]; then
  echo "build.sh 需要 root 权限（mkarchiso 需要挂载 loop 设备与 chroot），请用 sudo 运行" >&2
  exit 1
fi
for tool in mkarchiso rsync curl tar zstd; do
  command -v "$tool" >/dev/null 2>&1 || { echo "缺少命令: $tool（Arch 上执行: pacman -S --needed archiso rsync curl）" >&2; exit 1; }
done

echo "==> 1/5 同步 GoldenGate 源码到 airootfs/opt/goldengate/src"
rm -rf "$PROFILE/airootfs/opt/goldengate/src"
mkdir -p "$PROFILE/airootfs/opt/goldengate/src"
rsync -a \
  --exclude '.git' --exclude 'out' --exclude 'iso/profile' --exclude '*.iso' \
  --exclude 'iso/upstream' --exclude '.github' --exclude '__pycache__' --exclude '*.pyc' \
  "$ROOT"/ "$PROFILE/airootfs/opt/goldengate/src/"

echo "==> 2/5 准备自研 Shell 所需的图标 / 窗口装饰 / 登录主题上游资源（固定版本）"
rm -rf "$PROFILE/airootfs/opt/aurora"
bash "$ROOT/scripts/fetch-upstream.sh" "$PROFILE/airootfs/opt/goldengate/upstream"

echo "==> 3/5 将优化过的 GTX 1050 Ti NVIDIA 580xx 离线驱动打包进 ISO"
NVIDIA_DIR="$PROFILE/airootfs/opt/goldengate/nvidia-offline"
rm -rf "$NVIDIA_DIR"
mkdir -p "$NVIDIA_DIR"
NVIDIA_PACK="${GG_NVIDIA_PACK:-}"
if [[ -z "$NVIDIA_PACK" ]]; then
  for cand in \
    "$ROOT/../goldengate-nvidia-580xx-1050ti.tar.zst" \
    "$ROOT/assets/nvidia/goldengate-nvidia-580xx-1050ti.tar.zst" \
    "/opt/goldengate/cache/goldengate-nvidia-580xx-1050ti.tar.zst"; do
    if [[ -f "$cand" ]]; then NVIDIA_PACK="$cand"; break; fi
  done
fi
if [[ -z "$NVIDIA_PACK" ]]; then
  NVIDIA_PACK="/tmp/goldengate-nvidia-580xx-1050ti.tar.zst"
  echo "    未找到本地驱动包，从 GitHub Release nvidia-latest 下载..."
  curl -fL --retry 3 --connect-timeout 20 -o "$NVIDIA_PACK" \
    "https://github.com/dosing-xu/goldengate-os/releases/download/nvidia-latest/goldengate-nvidia-580xx-1050ti.tar.zst.part-00"
fi
tar --zstd -xf "$NVIDIA_PACK" -C "$NVIDIA_DIR"
# 用仓库最新版安装/检测脚本覆盖离线包内的旧副本
install -m755 "$ROOT/scripts/goldengate-nvidia" "$NVIDIA_DIR/goldengate-nvidia"
install -m755 "$ROOT/scripts/install-nvidia-580xx.sh" "$NVIDIA_DIR/install-nvidia-580xx.sh"
compgen -G "$NVIDIA_DIR/packages/*.pkg.tar.zst" >/dev/null || { echo "错误: NVIDIA 离线驱动包内容为空" >&2; exit 1; }
echo "    已内置 $(ls "$NVIDIA_DIR"/packages/*.pkg.tar.zst | wc -l) 个驱动/依赖包，约 $(du -sh "$NVIDIA_DIR" | awk '{print $1}')"

echo "==> 4/5 生成 Live 软件包列表 $PROFILE/packages.x86_64"
# shellcheck source=../scripts/packages.sh
( source "$ROOT/scripts/packages.sh"; gg_package_list live ) >"$PROFILE/packages.x86_64"
echo "    共 $(wc -l <"$PROFILE/packages.x86_64") 个软件包"

echo "==> 5/5 mkarchiso 构建 ISO（Arch + KDE + 自研 GoldenGate Shell，首次需下载软件包）"
mkdir -p "$OUT"
rm -rf "$WORK"
export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-$(date +%s)}"
mkarchiso -v -w "$WORK" -o "$OUT" "$PROFILE"

# 构建后自检：关键启动/安装/驱动文件必须已进入 airootfs
for f in \
  "$PROFILE/airootfs/usr/share/plymouth/themes/goldengate/goldengate.plymouth" \
  "$PROFILE/airootfs/usr/share/plymouth/themes/goldengate/animation-0001.png" \
  "$PROFILE/airootfs/usr/share/plymouth/themes/goldengate/animation-0096.png" \
  "$PROFILE/airootfs/usr/local/bin/goldengate-net-setup" \
  "$PROFILE/airootfs/opt/goldengate/nvidia-offline/install-nvidia-580xx.sh"; do
  [[ -e "$f" ]] || { echo "构建自检失败: 缺少 $f" >&2; exit 1; }
done
[[ -L "$PROFILE/airootfs/etc/systemd/system/systemd-time-wait-sync.service" ]] || { echo "构建自检失败: systemd-time-wait-sync 未屏蔽" >&2; exit 1; }
grep -q 'goldengate' "$PROFILE/airootfs/etc/plymouth/plymouthd.conf" || { echo "构建自检失败: Plymouth 默认主题未配置" >&2; exit 1; }

echo
echo "ISO 构建完成:"
ls -lh "$OUT"/*.iso
( cd "$OUT" && sha256sum ./*.iso | tee SHA256SUMS )