#!/usr/bin/env bash
# ============================================================================
# GoldenGate OS — 打包 NVIDIA 580xx 离线驱动包（GTX 1050 Ti / Pascal）
# 产出: <输出目录>/goldengate-nvidia-580xx-1050ti.tar.zst
# 用法（Arch Linux / archlinux 容器内 root）:
#   sudo bash scripts/build-nvidia-pack.sh [输出目录]
# ============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${1:-$ROOT/out-nvidia}"
WORK=/tmp/gg-nvidia-pack

[[ "$(id -u)" -eq 0 ]] || { echo "build-nvidia-pack.sh 需要 root（Arch 容器内）" >&2; exit 1; }
rm -rf "$WORK"
mkdir -p "$WORK/packages" "$OUT"

echo "==> [1/3] 构建驱动包与依赖闭包"
bash "$ROOT/scripts/build-nvidia-pkgs.sh" "$WORK/packages"

echo "==> [2/3] 放入安装脚本与说明"
cp -f "$ROOT/scripts/install-nvidia-580xx.sh" "$WORK/install-nvidia-580xx.sh"
cp -f "$ROOT/scripts/goldengate-nvidia" "$WORK/goldengate-nvidia"
chmod 755 "$WORK/install-nvidia-580xx.sh" "$WORK/goldengate-nvidia"
cat >"$WORK/README.txt" <<'README_EOF'
GoldenGate OS — NVIDIA 580xx 离线驱动包（GTX 1050 Ti / Pascal）
================================================================

适用：GoldenGate OS 2.0（Arch Linux）及 Arch Linux x86_64
驱动：NVIDIA 580xx 遗留闭源分支（支持 GTX 1050 Ti / GP107 等 Pascal 显卡）

安装（在目标系统上执行，无需联网）：
  cat goldengate-nvidia-580xx-1050ti.tar.zst.part-* > goldengate-nvidia-580xx-1050ti.tar.zst   # 如为分卷
  sha256sum -c SHA256SUMS
  tar --zstd -xf goldengate-nvidia-580xx-1050ti.tar.zst
  sudo ./install-nvidia-580xx.sh

安装完成后重启，然后检查：
  goldengate-nvidia status
  goldengate-perftier auto

说明：DKMS 会为当前内核编译 NVIDIA 模块，需要已安装 linux-headers（脚本在联网时会自动补装，离线包已包含 dkms/gcc/make 等工具链依赖）。
README_EOF

echo "==> [3/3] 打包 tar.zst"
TARBALL="$OUT/goldengate-nvidia-580xx-1050ti.tar.zst"
rm -f "$TARBALL"
tar --zstd -cf "$TARBALL" -C "$WORK" packages install-nvidia-580xx.sh goldengate-nvidia README.txt
( cd "$OUT" && sha256sum "$(basename "$TARBALL")" >"$(basename "$TARBALL").sha256" )
echo "驱动离线包完成: $TARBALL ($(du -h "$TARBALL" | awk '{print $1}'))"
ls -lh "$OUT"