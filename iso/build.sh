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
for tool in mkarchiso rsync curl tar; do
  command -v "$tool" >/dev/null 2>&1 || { echo "缺少命令: $tool（Arch 上执行: pacman -S --needed archiso rsync curl）" >&2; exit 1; }
done

echo "==> 1/4 同步 GoldenGate 源码到 airootfs/opt/goldengate/src"
rm -rf "$PROFILE/airootfs/opt/goldengate/src"
mkdir -p "$PROFILE/airootfs/opt/goldengate/src"
rsync -a \
  --exclude '.git' --exclude 'out' --exclude 'iso/profile' --exclude '*.iso' \
  --exclude 'iso/upstream' --exclude '.github' \
  "$ROOT"/ "$PROFILE/airootfs/opt/goldengate/src/"

echo "==> 2/4 准备自研 Shell 所需的图标 / 窗口装饰 / 登录主题上游资源（固定版本）"
rm -rf "$PROFILE/airootfs/opt/aurora"
bash "$ROOT/scripts/fetch-upstream.sh" "$PROFILE/airootfs/opt/goldengate/upstream"

echo "==> 3/4 生成 Live 软件包列表 $PROFILE/packages.x86_64"
# shellcheck source=../scripts/packages.sh
( source "$ROOT/scripts/packages.sh"; gg_package_list live ) >"$PROFILE/packages.x86_64"
echo "    共 $(wc -l <"$PROFILE/packages.x86_64") 个软件包"

echo "==> 4/4 mkarchiso 构建 ISO（Arch + KDE + 自研 GoldenGate Shell，首次需下载软件包）"
mkdir -p "$OUT"
rm -rf "$WORK"
export SOURCE_DATE_EPOCH="${SOURCE_DATE_EPOCH:-$(date +%s)}"
mkarchiso -v -w "$WORK" -o "$OUT" "$PROFILE"

echo
echo "ISO 构建完成:"
ls -lh "$OUT"/*.iso
( cd "$OUT" && sha256sum ./*.iso | tee SHA256SUMS )