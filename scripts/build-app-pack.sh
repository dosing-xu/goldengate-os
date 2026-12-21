#!/usr/bin/env bash
# ============================================================================
# GoldenGate OS 2.0 — 构建独立离线应用包（WPS Office / 微信 Linux / QQ Linux）
# 不进入主 ISO；在 Arch Linux / archlinux 容器中运行，生成一个可离线安装的 tar.zst。
# 用法: sudo bash scripts/build-app-pack.sh [输出目录]
# ============================================================================
set -euo pipefail

ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
OUT="${1:-$ROOT/out-apps}"
WORK=/tmp/gg-app-pack
PKGS="$WORK/packages"

[[ "$(id -u)" -eq 0 ]] || { echo "build-app-pack.sh 需要 root（Arch 容器内）" >&2; exit 1; }
rm -rf "$WORK"
mkdir -p "$PKGS" "$OUT"

echo "==> [1/5] 构建 WPS Office / 微信 / QQ（AUR 官方二进制重打包）"
KEEP_PACMAN_CACHE=1 bash "$ROOT/scripts/build-aur.sh" "$PKGS"

echo "==> [2/5] 安装到构建容器以计算完整运行时依赖"
pacman -U --noconfirm --needed "$PKGS"/*.pkg.tar.zst

pkgname_of_file() { pacman -Qp "$1" 2>/dev/null | awk '{print $1}'; }
mapfile -t APP_PKGS < <(for f in "$PKGS"/*.pkg.tar.zst; do pkgname_of_file "$f"; done | grep -v '^$' | sort -u)
[[ ${#APP_PKGS[@]} -gt 0 ]] || { echo "未解析到应用包名" >&2; exit 1; }
CLOSURE_RAW="$WORK/closure.txt"
: > "$CLOSURE_RAW"
for p in "${APP_PKGS[@]}"; do pactree -u "$p" >> "$CLOSURE_RAW" 2>/dev/null || echo "$p" >> "$CLOSURE_RAW"; done
mapfile -t CLOSURE < <(sed '/^$/d' "$CLOSURE_RAW" | sort -u)
is_app_pkg() { local n="$1" a; for a in "${APP_PKGS[@]}"; do [[ "$a" == "$n" ]] && return 0; done; return 1; }

echo "==> [3/5] 下载官方仓库运行时依赖（${#CLOSURE[@]} 个包）"
OFFICIAL=()
for n in "${CLOSURE[@]}"; do
  is_app_pkg "$n" || OFFICIAL+=("$n")
done
# 用空的临时 cachedir 重新下载依赖闭包，确保不混入构建工具缓存；已安装的同版本包也强制下载
DEP_CACHE="$WORK/official-cache"
EMPTY_DB="$WORK/empty-pacman-db"
mkdir -p "$DEP_CACHE" "$EMPTY_DB/local" "$EMPTY_DB/sync"
if ((${#OFFICIAL[@]})); then
  # 用空 local db + 同步仓库索引，强制下载闭包内全部官方包（包括构建容器已预装的 glibc 等基础库）
  cp -a /var/lib/pacman/sync/. "$EMPTY_DB/sync/"
  pacman --dbpath "$EMPTY_DB" --cachedir "$DEP_CACHE" -Syw --noconfirm "${OFFICIAL[@]}"
fi
# 仅复制闭包内包，避免带入构建工具链
for f in "$DEP_CACHE"/*.pkg.tar.zst; do
  [[ -f "$f" ]] || continue
  real="$(pkgname_of_file "$f" || true)"
  [[ -n "$real" ]] || continue
  is_app_pkg "$real" && continue
  if printf '%s\n' "${OFFICIAL[@]}" | grep -qxF "$real"; then
    cp -f "$f" "$PKGS/" 2>/dev/null || true
  fi
done

echo "==> [4/5] 组装离线包 payload"
# 安装器随包分发
cat >"$WORK/install-apps.sh" <<'INSTALL_EOF'
#!/usr/bin/env bash
# GoldenGate OS 2.0 独立应用离线安装器（WPS Office / 微信 / QQ）
set -euo pipefail
[[ "$(id -u)" -eq 0 ]] || { echo "请用 sudo 运行本脚本" >&2; exit 1; }
HERE="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PKGS="$HERE/packages"
[[ -d "$PKGS" ]] || { echo "缺少 packages 目录" >&2; exit 1; }
CONF=/tmp/pacman-nospace-ggapps.conf
cp /etc/pacman.conf "$CONF"
sed -i 's/^CheckSpace/#CheckSpace/' "$CONF"
pacman -U --config "$CONF" --noconfirm --needed "$PKGS"/*.pkg.tar.zst
rm -f "$CONF"
update-desktop-database /usr/share/applications >/dev/null 2>&1 || true
update-mime-database /usr/share/mime >/dev/null 2>&1 || true
fc-cache -f >/dev/null 2>&1 || true
echo "WPS Office、微信、QQ 离线应用包安装完成；注销重新登录后生效。"
INSTALL_EOF
chmod 755 "$WORK/install-apps.sh"
cat >"$WORK/README.txt" <<'README_EOF'
GoldenGate OS 2.0 — 独立离线应用包
包含：WPS Office（替代 Microsoft Office，兼容 docx/xlsx/pptx）、微信 Linux 版、QQ Linux 版及其运行时依赖。
安装：解压后执行 sudo ./install-apps.sh
README_EOF

COUNT=$(ls "$PKGS"/*.pkg.tar.zst 2>/dev/null | wc -l)
[[ "$COUNT" -gt 0 ]] || { echo "没有生成任何软件包" >&2; exit 1; }
TARBALL="$OUT/goldengate-apps-2.0.tar.zst"
rm -f "$TARBALL"
tar --zstd -cf "$TARBALL" -C "$WORK" packages install-apps.sh README.txt
echo "==> [5/5] 应用包完成: $TARBALL ($(du -h "$TARBALL" | awk '{print $1}'), $COUNT 个包)"
ls -lh "$PKGS" | tail -n +2 | awk '{print $5, $9}' | grep -E 'wps-office|linuxqq|wechat' || true
