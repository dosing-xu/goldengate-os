#!/usr/bin/env bash
# ============================================================================
# GoldenGate OS — 构建 NVIDIA 580xx 遗留驱动离线包（GTX 1050 Ti / Pascal）
# 输出目录包含：nvidia-580xx-utils / nvidia-580xx-dkms / opencl-nvidia-580xx
# 及完整官方依赖闭包（dkms、gcc、make、egl-wayland 等），可在无网络环境安装。
# 用法（Arch Linux / archlinux 容器内 root）:
#   sudo bash scripts/build-nvidia-pkgs.sh [输出目录]
# ============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${1:-$ROOT/out-nvidia/packages}"
WORK=/tmp/gg-nvidia-build
AUR_OUT="$WORK/aur-out"
EMPTY_HOOKS="$WORK/empty-hooks"

[[ "$(id -u)" -eq 0 ]] || { echo "build-nvidia-pkgs.sh 需要 root（Arch 容器内）" >&2; exit 1; }
rm -rf "$WORK"
mkdir -p "$WORK" "$AUR_OUT" "$EMPTY_HOOKS" "$OUT"

echo "==> [1/5] 准备 AUR 打包环境"
pacman -Syu --noconfirm --needed \
  base-devel sudo file git curl libarchive xz zstd patchelf pacman-contrib patch >/dev/null
if ! id builder >/dev/null 2>&1; then
  useradd -m -s /bin/bash builder
fi
echo 'builder ALL=(ALL) NOPASSWD: ALL' >/etc/sudoers.d/90-goldengate-builder
chmod 440 /etc/sudoers.d/90-goldengate-builder

MAKEPKG_CONF="$WORK/makepkg.conf"
sed 's/^OPTIONS=.*/OPTIONS=(strip docs !libtool !staticlibs emptydirs zipman purge !debug !lto)/' \
  /etc/makepkg.conf >"$MAKEPKG_CONF"

echo "==> [2/5] 构建 AUR nvidia-580xx-utils（含 nvidia-580xx-dkms / opencl-nvidia-580xx）"
SRC_DIR="$WORK/src/nvidia-580xx-utils"
git clone --depth 1 https://aur.archlinux.org/nvidia-580xx-utils.git "$SRC_DIR"
chown -R builder:builder "$WORK/src" "$AUR_OUT"
(
  cd "$SRC_DIR"
  runuser -u builder -- env HOME=/home/builder \
    PKGDEST="$AUR_OUT" \
    makepkg --config "$MAKEPKG_CONF" -d -f --noconfirm --noprogressbar --cleanbuild --clean
)
rm -rf "$SRC_DIR"

echo "==> [3/5] 校验 AUR 驱动包"
ls -lh "$AUR_OUT"
for expect in nvidia-580xx-utils- nvidia-580xx-dkms- opencl-nvidia-580xx-; do
  ls "$AUR_OUT"/${expect}*.pkg.tar.zst >/dev/null 2>&1 || { echo "缺少预期驱动包: $expect" >&2; exit 1; }
done

echo "==> [4/5] 解析并下载官方运行时/编译依赖闭包"
# 空 hookdir 避免在构建容器内触发 systemd / dkms hooks
pacman -U --noconfirm --needed --hookdir "$EMPTY_HOOKS" "$AUR_OUT"/*.pkg.tar.zst >/dev/null
pkgname_of_file() { pacman -Qp "$1" 2>/dev/null | awk '{print $1}'; }
mapfile -t AUR_NAMES < <(for f in "$AUR_OUT"/*.pkg.tar.zst; do pkgname_of_file "$f"; done | grep -v '^$' | sort -u)
# 只取驱动安装必需的三个包：utils 依赖会带入 dkms，dkms 依赖带入编译工具链
mapfile -t CLOSURE < <(
  for p in nvidia-580xx-utils nvidia-580xx-dkms opencl-nvidia-580xx; do
    pactree -u "$p" 2>/dev/null || echo "$p"
  done | sed -E 's/[<>=].*$//' | grep -E '^[a-z0-9@._+-]+$' | sort -u
)
is_aur_pkg() {
  local n="$1" a
  for a in "${AUR_NAMES[@]}"; do [[ "$a" == "$n" ]] && return 0; done
  return 1
}
OFFICIAL=()
for n in "${CLOSURE[@]}"; do
  is_aur_pkg "$n" || OFFICIAL+=("$n")
done
echo "    闭包共 ${#CLOSURE[@]} 个包，其中官方仓库依赖 ${#OFFICIAL[@]} 个"

DEP_CACHE="$WORK/official-cache"
EMPTY_DB="$WORK/empty-pacman-db"
mkdir -p "$DEP_CACHE" "$EMPTY_DB/local" "$EMPTY_DB/sync"
cp -a /var/lib/pacman/sync/. "$EMPTY_DB/sync/"
if ((${#OFFICIAL[@]})); then
  pacman --dbpath "$EMPTY_DB" --cachedir "$DEP_CACHE" -Syw --noconfirm "${OFFICIAL[@]}"
fi

echo "==> [5/5] 汇总离线包到 $OUT"
rm -f "$OUT"/*.pkg.tar.zst
cp -f "$AUR_OUT"/*.pkg.tar.zst "$OUT"/
for f in "$DEP_CACHE"/*.pkg.tar.zst; do
  [[ -f "$f" ]] || continue
  real="$(pkgname_of_file "$f" || true)"
  [[ -n "$real" ]] || continue
  if printf '%s\n' "${OFFICIAL[@]}" | grep -qxF "$real"; then
    cp -f "$f" "$OUT/" 2>/dev/null || true
  fi
done
COUNT=$(ls "$OUT"/*.pkg.tar.zst 2>/dev/null | wc -l)
((${COUNT} > 0)) || { echo "没有生成任何离线包" >&2; exit 1; }
printf '%s\n' "${AUR_NAMES[@]}" >"$OUT/aur-packages.txt"
( cd "$OUT" && sha256sum ./*.pkg.tar.zst > SHA256SUMS )
echo "NVIDIA 580xx 离线包完成: $COUNT 个包 -> $OUT ($(du -sh "$OUT" | awk '{print $1}'))"
ls -lh "$OUT"/nvidia-580xx-* "$OUT"/opencl-nvidia-580xx-* 2>/dev/null || true