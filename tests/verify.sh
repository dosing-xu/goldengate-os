#!/usr/bin/env bash
# GoldenGate OS — 静态自检（本地 / CI 均可运行，不修改系统）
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

echo "== 2. 布局脚本 JS 语法检查"
if command -v node >/dev/null 2>&1; then
  if node --check scripts/layout.js; then ok "scripts/layout.js"; else fail "scripts/layout.js 语法错误"; fi
else
  echo "  [SKIP] 未安装 node"
fi

echo "== 3. 资源完整性"
for w in wallpaper-01-golden-gate-dawn.png wallpaper-02-liquid-glass-flow.png \
         wallpaper-03-liquid-glass-night.png wallpaper-04-golden-gate-night.png \
         wallpaper-05-golden-gate-light.png wallpaper-06-golden-gate-dark.png \
         wallpaper-07-golden-gate-bridge.png; do
  [[ -s "assets/wallpapers/$w" ]] && ok "assets/wallpapers/$w" || fail "缺少壁纸 $w"
done
[[ -s assets/photos/widget-flowers.png ]] && ok "assets/photos/widget-flowers.png" || fail "缺少小组件照片素材"
for pm in org.goldengate.menubar org.goldengate.status org.goldengate.widgets; do
  [[ -s "assets/plasmoids/$pm/metadata.json" && -s "assets/plasmoids/$pm/contents/ui/main.qml" ]] \
    && ok "plasmoid $pm" || fail "缺少 plasmoid $pm"
done
for pat in 'org.goldengate.menubar' 'org.goldengate.status' 'org.goldengate.widgets' 'GG_TUNE_ONLY' 'wallpaper-06-golden-gate-dark'; do
  grep -q "$pat" scripts/layout.js && ok "layout.js 含 $pat" || fail "layout.js 缺少 $pat"
done
[[ -s assets/icons/orange.svg ]] && ok "assets/icons/orange.svg（原创橙子 Logo）" || fail "缺少 orange.svg"
[[ -s assets/icons/avatar.png ]] && ok "assets/icons/avatar.png" || fail "缺少 avatar.png"
grep -q '#FFA223' assets/icons/orange.svg && ok "orange.svg 为橙色渐变橙子" || fail "orange.svg 颜色不正确"
[[ ! -e assets/icons/apple.svg ]] && ok "已移除苹果 Logo 素材" || fail "apple.svg 仍存在"
grep -q 'splash/images/logo.svg' scripts/apply-theme.sh && ok "开机动画 Logo 替换为橙子" || fail "缺少开机动画 Logo 替换逻辑"

echo "== 4. 配置文件检查（XML / INI / desktop）"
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

echo "== 5. archiso profile 关键项"
for key in 'iso_name=' 'iso_label=' 'bootmodes=' 'pacman_conf=' 'airootfs_image_type=' 'file_permissions='; do
  grep -q "$key" iso/profile/profiledef.sh && ok "profiledef.sh 含 $key" || fail "profiledef.sh 缺少 $key"
done
[[ -s iso/profile/packages.x86_64 ]] && ok "packages.x86_64 存在（$(wc -l < iso/profile/packages.x86_64) 行）" || fail "packages.x86_64 为空"
[[ -s iso/profile/airootfs/root/customize_airootfs.sh ]] && ok "customize_airootfs.sh 存在" || fail "缺少 customize_airootfs.sh"
[[ -L iso/profile/airootfs/etc/systemd/system/display-manager.service ]] && ok "display-manager.service → sddm" || fail "缺少 display-manager.service 软链"
[[ -L iso/profile/airootfs/etc/systemd/system/multi-user.target.wants/NetworkManager.service ]] && ok "NetworkManager.service 已启用" || fail "缺少 NetworkManager.service 软链"
[[ -f iso/profile/airootfs/etc/sddm.conf.d/10-goldengate-live.conf ]] && ok "SDDM 自动登录配置存在" || fail "缺少 SDDM 自动登录配置"
[[ ! -e iso/profile/airootfs/etc/systemd/system/getty@tty1.service.d/autologin.conf ]] && ok "已移除 tty1 root 自动登录（避免与 SDDM 争抢）" || fail "tty1 自动登录仍存在"

echo "== 5b. 性能与易用性配置"
for pat in 'zram-generator.conf' 'vm.swappiness' 'LatencyPolicy Low' 'Indexing-Enabled false' 'VirtualKeyboardEnabled true' 'InputMethod "$vk_desktop"' 'Hidden=true' 'VirtualKeyboardLoader' '90-goldengate-vm-kwin' 'KWIN_DRM_USE_MODIFIERS=0' 'KWIN_DRM_NO_DIRECT_SCANOUT=1' 'KWIN_DRM_DISABLE_TRIPLE_BUFFERING=1' 'notify-send' 'plasmoids"/org.goldengate' 'kscreenlockerrc' 'GG_TUNE_ONLY=true' 'cursors_scalable'; do
  grep -q "$pat" scripts/apply-theme.sh scripts/goldengate-layout && ok "已包含: $pat" || fail "缺少: $pat"
done
for pkg in zram-generator spectacle xdg-desktop-portal-kde plasma-systemmonitor haruna fastfetch firefox-i18n-zh-cn kde-gtk-config libnotify; do
  pkgs="$( source scripts/packages.sh; gg_package_list live; gg_package_list target )"
  grep -qx "$pkg" <<<"$pkgs" && ok "软件包: $pkg" || fail "软件包缺失: $pkg"
done
# zram 配置模板需在 root 阶段写入，保证 Live 与安装到硬盘的系统同时生效
grep -q 'cat >/etc/systemd/zram-generator.conf' scripts/apply-theme.sh && ok "zram-generator.conf 由 root 阶段写入" || fail "缺少 zram-generator.conf 写入"

echo "== 5c. 第三方中文应用（WPS Office / 微信 / QQ）"
[[ -s scripts/build-aur.sh ]] && ok "scripts/build-aur.sh 存在" || fail "缺少 scripts/build-aur.sh"
for pat in 'wps-office' 'linuxqq' 'wechat-universal-bwrap' 'WECHAT_ALIAS_ICON=yes' 'makepkg'; do
  grep -q "$pat" scripts/build-aur.sh && ok "build-aur.sh 含 $pat" || fail "build-aur.sh 缺少 $pat"
done
grep -q 'Build third-party apps' .github/workflows/build-iso.yml && ok "CI 已接入第三方应用构建" || fail "CI 未接入第三方应用构建"
grep -q 'aurpkgs' iso/profile/airootfs/root/customize_airootfs.sh && ok "Live 构建期安装第三方应用" || fail "Live 未安装第三方应用"
grep -q 'aurpkgs' scripts/chroot-setup.sh && grep -q 'aurpkgs' install.sh && ok "安装到硬盘时同步安装第三方应用" || fail "目标系统未接入第三方应用"
for pat in 'wps-office-wps.desktop' 'wps-office-et.desktop' 'wps-office-wpp.desktop'; do
  grep -q "$pat" scripts/layout.js iso/profile/airootfs/root/customize_airootfs.sh scripts/chroot-setup.sh && ok "Dock/默认关联含 $pat" || fail "缺少 $pat"
done
for pat in 'wechat-universal.desktop' 'qq.desktop'; do
  grep -q "$pat" scripts/layout.js && ok "Dock 含 $pat" || fail "Dock 缺少 $pat"
done
for pkg in fontconfig xorg-mkfontscale bubblewrap flatpak-xdg-utils pipewire-jack openslide gjs libayatana-appindicator; do
  pkgs="$( source scripts/packages.sh; gg_package_list live; gg_package_list target )"
  grep -qx "$pkg" <<<"$pkgs" && ok "第三方应用依赖: $pkg" || fail "第三方应用依赖缺失: $pkg"
done

echo "== 6. 测试辅助桩可用"
[[ -x tests/stub-kwriteconfig6 ]] && ok "tests/stub-kwriteconfig6 可执行" || fail "测试桩不可执行"

if [[ -n "${GITHUB_ACTIONS:-}" ]] && command -v yamllint >/dev/null 2>&1; then
  echo "== 7. YAML 检查"
  yamllint -d relaxed .github/workflows/build-iso.yml && ok "build-iso.yml" || fail "build-iso.yml"
fi

echo
if [[ "$FAIL" -eq 0 ]]; then
  echo "全部静态检查通过 ✅"
else
  echo "静态检查失败：$FAIL 项 ❌"
  exit 1
fi