#!/usr/bin/env bash
# GoldenGate OS 2.0 — 静态自检（本地 / CI 均可运行，不修改系统）
set -uo pipefail
ROOT="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
cd "$ROOT" || exit 1
FAIL=0
ok()   { printf '  [OK]   %s\n' "$*"; }
fail() { printf '  [FAIL] %s\n' "$*"; FAIL=$((FAIL + 1)); }

echo "== 1. Shell 语法检查 (bash -n)"
while IFS= read -r -d '' f; do
  if head -n1 "$f" | grep -qE '^#!.*(bash|sh)'; then
    if bash -n "$f" 2>/tmp/gg_syntax_err; then ok "$f"; else fail "$f: $(cat /tmp/gg_syntax_err)"; fi
  fi
done < <(find . -path ./.git -prune -o -path ./out -prune -o -path './iso/profile/airootfs/opt' -prune -o -type f -print0)
rm -f /tmp/gg_syntax_err

echo "== 2. 必需素材与许可"
for w in wallpaper-01-golden-gate-dawn.png wallpaper-02-liquid-glass-flow.png \
         wallpaper-03-liquid-glass-night.png wallpaper-04-golden-gate-night.png \
         wallpaper-05-golden-gate-light.png wallpaper-06-golden-gate-dark.png \
         wallpaper-07-golden-gate-bridge.png; do
  [[ -s "assets/wallpapers/$w" ]] && ok "assets/wallpapers/$w" || fail "缺少壁纸 $w"
done
[[ -s assets/icons/orange.svg ]] && ok "assets/icons/orange.svg（橙子 Logo）" || fail "缺少 orange.svg"
grep -q '#FFA223' assets/icons/orange.svg && ok "orange.svg 为橙色橙子" || fail "orange.svg 颜色不正确"
[[ ! -e assets/icons/apple.svg ]] && ok "已移除苹果 Logo 素材" || fail "apple.svg 仍存在"
[[ -s assets/icons/avatar.png ]] && ok "assets/icons/avatar.png" || fail "缺少 avatar.png"
for f in third_party/aurora/NOTICE.md third_party/aurora/LICENSE third_party/aurora/UPSTREAM.md; do
  [[ -s "$f" ]] && ok "$f" || fail "缺少 Aurora 归属文件 $f"
done
grep -q 'based on Aurora by xt0n1' third_party/aurora/UPSTREAM.md && ok "UPSTREAM.md 声明 based on Aurora by xt0n1" || fail "UPSTREAM.md 缺少归属声明"

echo "== 3. v2 核心脚本"
for f in scripts/fetch-aurora.sh scripts/goldengate-provision scripts/goldengate-perftier scripts/goldengate-system-tune scripts/setup-goldengate-integration.sh; do
  [[ -s "$f" && -x "$f" || "$f" == scripts/fetch-aurora.sh && -s "$f" ]] && ok "$f" || fail "缺少或不可执行: $f"
done
for pat in '1.5.2-1' '6011d7843ddc749c7aea60398c0b3daacd38b7c9afa1584260bfb3b471270f64' 'UPSTREAM.md'; do
  grep -q "$pat" scripts/fetch-aurora.sh && ok "fetch-aurora.sh 含 $pat" || fail "fetch-aurora.sh 缺少 $pat"
done
for pat in 'goldengate-orange' 'install.sh" --yes' 'goldengate-perftier auto' 'goldengate-system-tune' 'provisioned' 'fcitx5'; do
  grep -q "$pat" scripts/goldengate-provision && ok "goldengate-provision 含 $pat" || fail "goldengate-provision 缺少 $pat"
done
for pat in 'auto|full|balanced|low|status' 'lspci' 'LatencyPolicy' 'AnimationDurationFactor' 'baloofilerc' 'Indexing-Enabled' \
           'kscreen-doctor' 'nouveau' 'profile_values' 'wobblywindows' 'translucency' 'loadedEffects' 'balooctl6'; do
  grep -Eq "$pat" scripts/goldengate-perftier && ok "goldengate-perftier 含 $pat" || fail "goldengate-perftier 缺少 $pat"
done
grep -q 'aurora-theme.pkg.tar.zst' scripts/setup-goldengate-integration.sh && ok "集成脚本安装 aurora-theme 本地包" || fail "集成脚本未安装 aurora-theme"
grep -q '90-goldengate-vm-kwin' scripts/setup-goldengate-integration.sh && ok "仅虚拟机注入 KWin 兼容参数" || fail "缺少虚拟机 KWin 兼容生成器"
grep -q 'sed -i.*CheckSpace' scripts/setup-goldengate-integration.sh && ok "Aurora 包安装跳过全盘剩余空间检查" || fail "缺少 CheckSpace 兼容处理"
for pat in '00-goldengate-zram.conf' '90-aurora-zram.conf' '99-goldengate-thp.conf' '99-goldengate-memory.conf' '99-goldengate-zram-swappiness.rules' 'goldengate-system-tune'; do
  grep -q "$pat" scripts/setup-goldengate-integration.sh && ok "系统调优集成含 $pat" || fail "系统调优集成缺少 $pat"
done

echo "== 3b. perftier 自适应分档逻辑自测"
TMP_GG="$(mktemp -d)"
trap 'rm -rf "$TMP_GG"' EXIT
mkdir -p "$TMP_GG/nouveau4k" "$TMP_GG/nvidia1080p" "$TMP_GG/nvidia4k" "$TMP_GG/bin" "$TMP_GG/home"
cat >"$TMP_GG/nouveau4k/lspci" <<'FAKE'
#!/bin/sh
if [ "${1:-}" = "-k" ]; then
  echo "01:00.0 VGA compatible controller: NVIDIA Corporation GP107 [GeForce GTX 1050 Ti]"
  echo "	Kernel driver in use: nouveau"
else
  echo "01:00.0 VGA compatible controller: NVIDIA Corporation GP107 [GeForce GTX 1050 Ti]"
fi
FAKE
cat >"$TMP_GG/nouveau4k/kscreen-doctor" <<'FAKE'
#!/bin/sh
printf 'Output: 1 DP-1\n\tModes: 1:3840x2160@60*! 2:1920x1080@60\n\tGeometry: 0,0 3840x2160\n'
FAKE
cp "$TMP_GG/nouveau4k/lspci" "$TMP_GG/nvidia1080p/lspci"
sed -i 's/nouveau/nvidia/' "$TMP_GG/nvidia1080p/lspci"
cat >"$TMP_GG/nvidia1080p/nvidia-smi" <<'FAKE'
#!/bin/sh
if [ "${1:-}" = "-L" ]; then echo "GPU 0: NVIDIA GeForce GTX 1050 Ti"; fi
FAKE
cat >"$TMP_GG/nvidia1080p/kscreen-doctor" <<'FAKE'
#!/bin/sh
printf 'Output: 1 DP-1\n\tModes: 1:1920x1080@60*! 2:3840x2160@60\n\tGeometry: 0,0 1920x1080\n'
FAKE
cp "$TMP_GG/nvidia1080p/nvidia-smi" "$TMP_GG/nvidia4k/nvidia-smi"
cp "$TMP_GG/nvidia1080p/kscreen-doctor" "$TMP_GG/nvidia4k/kscreen-doctor"
sed -i 's/1920x1080@60\*!/3840x2160@60*!/; s/Geometry: 0,0 1920x1080/Geometry: 0,0 3840x2160/' "$TMP_GG/nvidia4k/kscreen-doctor"
cat >"$TMP_GG/nvidia4k/lspci" <<'FAKE'
#!/bin/sh
echo "01:00.0 VGA compatible controller: NVIDIA Corporation GP107 [GeForce GTX 1050 Ti]"
FAKE
cat >"$TMP_GG/bin/kwriteconfig6" <<'FAKE'
#!/bin/sh
printf '%s\n' "$*" >>"$GG_KW_LOG"
FAKE
chmod +x "$TMP_GG"/*/*
run_tier() { PATH="$TMP_GG/$1:$PATH" bash -c 'source scripts/goldengate-perftier; detect_tier'; }
got="$(run_tier nouveau4k)"
[[ "$got" == "low" ]] && ok "GTX 1050 Ti + nouveau + 4K → low" || fail "nouveau 4K 分档错误: $got"
got="$(run_tier nvidia1080p)"
[[ "$got" == "balanced" ]] && ok "GTX 1050 Ti + NVIDIA 驱动 + 1080P → balanced" || fail "NVIDIA 1080P 分档错误: $got"
got="$(run_tier nvidia4k)"
[[ "$got" == "balanced" ]] && ok "GTX 1050 Ti + NVIDIA 驱动 + 4K → balanced" || fail "NVIDIA 4K 分档错误: $got"
got="$(PATH="$TMP_GG/nvidia4k:$PATH" bash -c 'source scripts/goldengate-perftier; profile_values balanced 1')"
[[ "$got" == "6 1 125 1 smooth" ]] && ok "4K balanced 参数为 6/1/125/1" || fail "4K balanced 参数错误: $got"
got="$(PATH="$TMP_GG/nvidia4k:$PATH" bash -c 'source scripts/goldengate-perftier; profile_values low 1')"
[[ "$got" == "3 0 110 0.5 fast" ]] && ok "4K low 参数为 3/0/110/0.5" || fail "4K low 参数错误: $got"
GG_KW_LOG="$TMP_GG/kw.log" HOME="$TMP_GG/home" XDG_CONFIG_HOME="$TMP_GG/home/.config" \
  PATH="$TMP_GG/nouveau4k:$TMP_GG/bin:$PATH" \
  bash -c 'source scripts/goldengate-perftier; apply_tier "$(detect_tier)"' >/dev/null
if [[ "$(cat "$TMP_GG/home/.config/goldengate/perftier" 2>/dev/null)" == "low" ]] \
   && grep -q 'BlurStrength 3' "$TMP_GG/kw.log" \
   && grep -q 'AnimationDurationFactor 0.5' "$TMP_GG/kw.log" \
   && grep -q 'wobblywindowsEnabled false' "$TMP_GG/kw.log" \
   && grep -q 'translucencyEnabled false' "$TMP_GG/kw.log"; then
  ok "apply_tier 写入低档参数与特效开关"
else
  fail "apply_tier 写入结果不符合预期"
fi
status_out="$(
  HOME="$TMP_GG/home" XDG_CONFIG_HOME="$TMP_GG/home/.config" \
    PATH="$TMP_GG/nouveau4k:$TMP_GG/bin:$PATH" \
    bash -c 'source scripts/goldengate-perftier; print_status'
)"
if [[ "$(grep -c '^推荐档位:' <<<"$status_out")" -eq 1 ]] \
   && grep -q '推荐档位: low（blur=3, noise=0, saturation=110, animation=0.5）' <<<"$status_out"; then
  ok "status 推荐档位输出单行且参数完整"
else
  fail "status 推荐档位输出异常: $status_out"
fi

echo "== 4. v2 主镜像不再合并大型国产应用"
for pkg in wps-office linuxqq wechat-universal-bwrap wechat-bin; do
  if grep -Ev '^\s*#' scripts/packages.sh | grep -q "^${pkg}$"; then fail "主镜像清单仍含 $pkg"; else ok "主镜像清单不含 $pkg"; fi
done
if grep -q 'build-aur.sh' .github/workflows/build-iso.yml; then fail "v2 CI 仍在构建大应用包"; else ok "v2 CI 不构建大应用包"; fi
grep -q 'branches: \[v2\]' .github/workflows/build-iso.yml && ok "v2 CI 仅在 v2 分支触发" || fail "v2 CI 触发分支不正确"
grep -q 'v2-latest' .github/workflows/build-iso.yml && ok "v2 CI 发布 v2-latest（不覆盖旧版 iso-latest）" || fail "缺少 v2-latest 发布"
if grep -q 'gh release delete iso-latest' .github/workflows/build-iso.yml; then fail "v2 CI 会覆盖旧版 iso-latest"; else ok "旧版 iso-latest 不会被覆盖"; fi

echo "== 5. Live ISO 与安装器接入 v2"
grep -q 'setup-goldengate-integration.sh' iso/profile/airootfs/root/customize_airootfs.sh && ok "Live 构建期调用 v2 集成脚本" || fail "Live 未调用 v2 集成脚本"
grep -q 'fetch-aurora.sh' iso/build.sh && ok "iso/build.sh 下载固定 Aurora 包" || fail "iso/build.sh 未调用 fetch-aurora.sh"
grep -q 'setup-goldengate-integration.sh' scripts/chroot-setup.sh && ok "目标系统 chroot 安装 v2 集成" || fail "chroot-setup.sh 未接入 v2 集成"
grep -q '/opt/aurora' install.sh && ok "安装器复制 /opt/aurora 到目标系统" || fail "install.sh 未复制 Aurora 包"
if grep -q 'apply-theme.sh' iso/profile/airootfs/root/customize_airootfs.sh scripts/chroot-setup.sh; then fail "v2 流程仍在调用旧 apply-theme.sh"; else ok "v2 流程已与旧主题解耦"; fi

echo "== 5b. 独立应用包"
[[ -s scripts/build-app-pack.sh ]] && ok "scripts/build-app-pack.sh 存在" || fail "缺少应用包构建脚本"
[[ -s .github/workflows/build-apps.yml ]] && ok "build-apps.yml 存在" || fail "缺少应用包工作流"
for pat in 'wps-office' 'linuxqq' 'wechat-universal-bwrap' 'WECHAT_ALIAS_ICON=yes' 'pactree' 'install-apps.sh'; do
  grep -q "$pat" scripts/build-aur.sh scripts/build-app-pack.sh && ok "应用包脚本含 $pat" || fail "应用包脚本缺少 $pat"
done
grep -q 'apps-latest' .github/workflows/build-apps.yml && ok "应用包发布 apps-latest（不覆盖主镜像）" || fail "应用包发布标签缺失"
if grep -q 'build-aur.sh' .github/workflows/build-iso.yml; then fail "主镜像 CI 不应调用 build-aur.sh"; else ok "主镜像 CI 与应用包构建解耦"; fi

echo "== 6. 配置文件检查（XML / INI / desktop）"
if command -v python3 >/dev/null 2>&1; then
  python3 - <<'PY' || FAIL=$((FAIL + 1))
import sys, glob, configparser, xml.etree.ElementTree as ET
bad = 0
try:
    ET.parse('configs/fonts.conf')
    print('  [OK]   configs/fonts.conf XML 合法')
except Exception as e:
    print('  [FAIL] configs/fonts.conf:', e); bad += 1
for f in glob.glob('iso/profile/**/*.desktop', recursive=True) + glob.glob('iso/profile/airootfs/etc/sddm.conf.d/*.conf'):
    cp = configparser.ConfigParser(interpolation=None, strict=False)
    try:
        cp.read(f, encoding='utf-8')
        print(f'  [OK]   {f}')
    except Exception as e:
        print(f'  [FAIL] {f}:', e); bad += 1
sys.exit(bad)
PY
else
  echo "  [SKIP] 未安装 python3"
fi

echo "== 7. archiso profile 关键项"
for key in 'iso_name=' 'iso_label=' 'bootmodes=' 'pacman_conf=' 'airootfs_image_type=' 'file_permissions='; do
  grep -q "$key" iso/profile/profiledef.sh && ok "profiledef.sh 含 $key" || fail "profiledef.sh 缺少 $key"
done
[[ -s iso/profile/packages.x86_64 ]] && ok "packages.x86_64 存在（$(wc -l < iso/profile/packages.x86_64) 行）" || fail "packages.x86_64 为空"
[[ -s iso/profile/airootfs/root/customize_airootfs.sh ]] && ok "customize_airootfs.sh 存在" || fail "缺少 customize_airootfs.sh"
[[ -L iso/profile/airootfs/etc/systemd/system/display-manager.service ]] && ok "display-manager.service → sddm" || fail "缺少 display-manager.service 软链"
[[ -f iso/profile/airootfs/etc/sddm.conf.d/10-goldengate-live.conf ]] && ok "SDDM 自动登录配置存在" || fail "缺少 SDDM 自动登录配置"
grep -q 'Current=breeze' iso/profile/airootfs/etc/sddm.conf.d/10-goldengate-live.conf && ok "SDDM 主题指向存在的 breeze" || fail "SDDM 主题未修正"
[[ ! -e iso/profile/airootfs/etc/systemd/system/getty@tty1.service.d/autologin.conf ]] && ok "已移除 tty1 root 自动登录" || fail "tty1 自动登录仍存在"

echo "== 8. 软件包清单关键项"
for pkg in plasma-meta sddm firefox fcitx5 fcitx5-chinese-addons fcitx5-configtool fcitx5-gtk fcitx5-qt ksshaskpass zram-generator pciutils kscreen; do
  pkgs="$( source scripts/packages.sh; gg_package_list live; gg_package_list target )"
  grep -qx "$pkg" <<<"$pkgs" && ok "软件包: $pkg" || fail "软件包缺失: $pkg"
done

if [[ -n "${GITHUB_ACTIONS:-}" ]] && command -v yamllint >/dev/null 2>&1; then
  echo "== 9. YAML 检查"
  yamllint -d relaxed .github/workflows/build-iso.yml && ok "build-iso.yml" || fail "build-iso.yml"
fi

echo
if [[ "$FAIL" -eq 0 ]]; then
  echo "全部静态检查通过 ✅"
else
  echo "静态检查失败：$FAIL 项 ❌"
  exit 1
fi
