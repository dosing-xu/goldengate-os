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
[[ -s assets/icons/launchpad.png ]] && ok "assets/icons/launchpad.png（macOS 12 原版 Launchpad 图标）" || fail "缺少 launchpad.png"
file assets/icons/launchpad.png | grep -q '1024 x 1024.*RGBA' && ok "launchpad.png 为 1024×1024 RGBA（透明底）" || fail "launchpad.png 规格不正确"
for s in 32 48 64 128 256 512; do
  [[ -s "assets/icons/launchpad-$s.png" ]] || fail "缺少 launchpad-$s.png"
done
[[ ! -e assets/icons/launchpad.svg ]] && ok "已移除错误的 WhiteSur launchpad.svg" || fail "launchpad.svg 仍存在"
[[ -s assets/icons/store.svg ]] && ok "assets/icons/store.svg（自研 App Store 图标）" || fail "缺少 store.svg"
grep -q '4FC3FF\|0A84FF' assets/icons/store.svg && ok "store.svg 为蓝色 macOS App Store 风格" || fail "store.svg 内容不正确"
for f in apps/goldengate-store/goldengate-store.py apps/goldengate-store/org.goldengate.store.desktop; do
  [[ -s "$f" ]] && ok "$f" || fail "缺少: $f"
done
[[ -x apps/goldengate-store/goldengate-store.py ]] && ok "goldengate-store.py 可执行" || fail "goldengate-store.py 不可执行"
grep -q 'org.goldengate.store.desktop' scripts/layout.js && ok "Dock 已换用自研应用商店" || fail "layout.js 未换用自研应用商店"
grep -q 'packagekit-qt6\|^packagekit$' scripts/packages.sh && fail "packages.sh 仍包含 packagekit（已改用自研应用商店）" || ok "已移除 PackageKit 依赖"
grep -q 'python-gobject' scripts/packages.sh && grep -q '^gtk3$' scripts/packages.sh && grep -q 'archlinux-appstream-data' scripts/packages.sh && ok "应用商店运行依赖已入包清单" || fail "应用商店运行依赖缺失"
grep -q 'goldengate-store' scripts/setup-goldengate-integration.sh && ok "集成脚本安装自研应用商店" || fail "集成脚本未安装应用商店"
grep -q 'NOPASSWD: /usr/bin/pacman' scripts/setup-goldengate-integration.sh && ok "应用商店 pacman 授权已配置" || fail "缺少应用商店 pacman 授权"
grep -q 'mirrors.aliyun.com/archlinux' scripts/setup-goldengate-integration.sh && ok "国内 Arch 镜像已配置" || fail "缺少国内 Arch 镜像配置"
[[ ! -e assets/icons/apple.svg ]] && ok "已移除苹果 Logo 素材" || fail "apple.svg 仍存在"
[[ -s assets/icons/avatar.png ]] && ok "assets/icons/avatar.png" || fail "缺少 avatar.png"
for f in third_party/aurora/NOTICE.md third_party/aurora/LICENSE third_party/aurora/UPSTREAM.md; do
  [[ -s "$f" ]] && ok "$f" || fail "缺少 Aurora 归属文件 $f"
done
grep -q 'based on Aurora by xt0n1' third_party/aurora/UPSTREAM.md && ok "UPSTREAM.md 声明 based on Aurora by xt0n1" || fail "UPSTREAM.md 缺少归属声明"

echo "== 3. 自研 GoldenGate Shell 核心脚本与素材"
for f in scripts/fetch-upstream.sh scripts/apply-theme.sh scripts/goldengate-provision \
         scripts/goldengate-perftune scripts/goldengate-perftier scripts/goldengate-system-tune scripts/goldengate-layout \
         scripts/goldengate-appearance scripts/goldengate-dock scripts/layout.js scripts/setup-goldengate-integration.sh; do
  [[ -s "$f" ]] && ok "$f" || fail "缺少: $f"
done
for f in scripts/goldengate-provision scripts/goldengate-perftune scripts/goldengate-perftier scripts/goldengate-system-tune \
         scripts/goldengate-layout scripts/goldengate-appearance scripts/goldengate-dock scripts/setup-goldengate-integration.sh; do
  [[ -x "$f" ]] && ok "$f 可执行" || fail "$f 不可执行"
done
for pat in 'cf4df59ce91004f7ea39358b1b8ff917d5c329f7' '73d8040da51a9ed74e47c7366e7e9ff437601a5c' '839848b9a8a38a92a6936e30c4abe35cc6f2546d' 'WhiteSur-kde' 'WhiteSur-icon-theme' 'MacTahoe-icon-theme'; do
  grep -q "$pat" scripts/fetch-upstream.sh && ok "fetch-upstream.sh 含 $pat" || fail "fetch-upstream.sh 缺少 $pat"
done
for pat in 'goldengate-layout --apply' 'org.goldengate' 'goldengate-perftier auto' 'goldengate-system-tune' 'provisioned' 'fcitx5'; do
  grep -q "$pat" scripts/goldengate-provision && ok "goldengate-provision 含 $pat" || fail "goldengate-provision 缺少 $pat"
done
if grep -qi 'aurora' scripts/goldengate-provision; then
  fail "goldengate-provision 仍依赖 Aurora"
else
  ok "goldengate-provision 已与 Aurora 解耦"
fi
for pat in 'apply-theme.sh' 'skip-tuning' 'goldengate-provision.desktop' '00-goldengate-zram.conf' \
           '90-goldengate-zram.conf' '99-goldengate-thp.conf' '99-goldengate-memory.conf' \
           '99-goldengate-zram-swappiness.rules' '90-goldengate-vm-kwin'; do
  grep -q "$pat" scripts/setup-goldengate-integration.sh && ok "集成脚本含 $pat" || fail "集成脚本缺少 $pat"
done
for pat in 'skip-tuning' 'WhiteSur-kde/install.sh' 'WhiteSur-icon-theme/install.sh' 'MacTahoe-icon-theme/cursors/install.sh' 'plasmoids' 'cursors_scalable'; do
  grep -q "$pat" scripts/apply-theme.sh && ok "apply-theme.sh 含 $pat" || fail "apply-theme.sh 缺少 $pat"
done
for pat in 'cleanup_non_apple_visuals_root' 'cleanup_non_apple_visuals_user' '--cleanup-visuals' '/usr/share/plasma/desktoptheme' '/usr/share/plasma/look-and-feel' '/usr/share/sddm/themes' 'WhiteSurLiquid-dark' 'WhiteSur-dark' 'MacTahoe-dark-cursors'; do
  grep -q -- "$pat" scripts/apply-theme.sh && ok "apply-theme.sh 清理逻辑含 $pat" || fail "apply-theme.sh 清理逻辑缺少 $pat"
done
for pat in 'set size' 'set autohide' 'dock.conf' 'goldengate-layout --tune'; do
  grep -q "$pat" scripts/goldengate-dock && ok "goldengate-dock 含 $pat" || fail "goldengate-dock 缺少 $pat"
done
for pat in 'load_dock_settings' 'DOCK_CONFIG' 'tune_layout' 'GG_DOCK_HEIGHT = ${dock_height}' 'GG_DOCK_AUTOHIDE = ${dock_autohide}'; do
  grep -q "$pat" scripts/goldengate-layout && ok "goldengate-layout 含 $pat" || fail "goldengate-layout 缺少 $pat"
done
for pat in '程序坞' 'QQC2.Slider' 'goldengate-dock get' 'goldengate-dock set size' 'goldengate-dock set autohide' 'dockSliderTimer' 'dockAutohideSwitch'; do
  grep -q "$pat" assets/plasmoids/org.goldengate.status/contents/ui/main.qml && ok "main.qml 含 $pat" || fail "main.qml 缺少 $pat"
done
grep -q 'dock.hiding = dockAutohide ? "autohide" : "none"' scripts/layout.js && ok "layout.js 自动隐藏使用 autohide" || fail "layout.js 自动隐藏模式不对"
for pat in 'org.kde.plasma.appmenu' 'org.goldengate.status' 'org.goldengate.widgets' \
           'org.kde.plasma.icontasks' 'org.goldengate.dockseparator' 'preferred://browser' 'addWidget("org.goldengate.widgets"' \
           'org.goldengate.launchpad'; do
  grep -q "$pat" scripts/layout.js && ok "layout.js 含 $pat" || fail "layout.js 缺少 $pat"
done
for f in assets/plasmoids/org.goldengate.*/metadata.json; do
  python3 -m json.tool "$f" >/dev/null 2>&1 && ok "$f JSON 合法" || fail "$f JSON 非法"
done
for f in assets/plasmoids/org.goldengate.*/contents/ui/main.qml; do
  [[ -s "$f" ]] && ok "$f" || fail "缺少 $f"
done
if python3 - <<'PY'
import glob, sys
bad = []
for path in sorted(glob.glob('assets/plasmoids/org.goldengate.*/contents/ui/main.qml')):
    s = open(path, encoding='utf-8').read()
    depth = 0; i = 0; instr = False; esc = False; block = False; linecmt = False
    while i < len(s):
        c = s[i]; n = s[i+1] if i+1 < len(s) else ''
        if c == '\n': linecmt = False
        if linecmt: i += 1; continue
        if block:
            if c == '*' and n == '/': block = False; i += 2; continue
            i += 1; continue
        if instr:
            if esc: esc = False
            elif c == '\\': esc = True
            elif c == '"': instr = False
            i += 1; continue
        if c == '/' and n == '/': linecmt = True; i += 2; continue
        if c == '/' and n == '*': block = True; i += 2; continue
        if c == '"': instr = True; i += 1; continue
        if c == '{': depth += 1
        elif c == '}':
            depth -= 1
            if depth < 0: break
        i += 1
    if depth != 0: bad.append(path + ' depth=' + str(depth))
sys.exit(1 if bad else 0)
PY
then ok "QML 大括号平衡"; else fail "QML 大括号不平衡"; fi
grep -q 'macOS 12 Monterey' assets/plasmoids/org.goldengate.status/contents/ui/main.qml && ok "状态栏以 macOS 12 Monterey 为基线" || fail "状态栏基线文案未更新"
grep -q 'hasBattery' assets/plasmoids/org.goldengate.status/contents/ui/main.qml && ok "桌面主机自动隐藏电池图标" || fail "状态栏缺少电池自适应隐藏"

for pat in 'auto|full|balanced|low|status' 'lspci' 'LatencyPolicy' 'AnimationDurationFactor' 'baloofilerc' 'Indexing-Enabled' \
           'kscreen-doctor' 'nouveau' 'profile_values' 'wobblywindows' 'translucency' 'loadedEffects' 'balooctl6'; do
  grep -Eq "$pat" scripts/goldengate-perftier && ok "goldengate-perftier 含 $pat" || fail "goldengate-perftier 缺少 $pat"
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

echo "== 3c. perftune 调优与回滚自测"
TMP_PERF="$(mktemp -d)"
mkdir -p "$TMP_PERF/etc/systemd" "$TMP_PERF/etc/sysctl.d"
printf 'legacy-zstd\n' >"$TMP_PERF/etc/systemd/zram-generator.conf"
printf 'legacy-swappiness100\n' >"$TMP_PERF/etc/sysctl.d/99-goldengate-zram.conf"
env GOLDENGATE_PERF_ROOT="$TMP_PERF" GOLDENGATE_PERF_ALLOW_NONROOT=1 GOLDENGATE_PERF_NO_RUNTIME=1 \
  bash scripts/goldengate-perftune install >/dev/null
if [[ -f "$TMP_PERF/etc/sysctl.d/99-goldengate-memory.conf" ]] \
   && grep -q 'vm.swappiness = 10' "$TMP_PERF/etc/sysctl.d/99-goldengate-memory.conf" \
   && grep -q 'vm.page-cluster = 0' "$TMP_PERF/etc/sysctl.d/99-goldengate-memory.conf" \
   && grep -q 'compression-algorithm = lz4' "$TMP_PERF/etc/systemd/zram-generator.conf.d/90-goldengate-zram.conf" \
   && grep -q 'mq-deadline' "$TMP_PERF/etc/udev/rules.d/60-goldengate-io-scheduler.rules" \
   && [[ ! -e "$TMP_PERF/etc/systemd/zram-generator.conf" ]] \
   && [[ ! -e "$TMP_PERF/etc/sysctl.d/99-goldengate-zram.conf" ]]; then
  ok "perftune install 写入统一配置并清理旧冲突文件"
else
  fail "perftune install 配置写入不正确"
fi
if env GOLDENGATE_PERF_ROOT="$TMP_PERF" GOLDENGATE_PERF_ALLOW_NONROOT=1 GOLDENGATE_PERF_NO_RUNTIME=1 \
     bash scripts/goldengate-perftune apply >/dev/null \
   && ls "$TMP_PERF/var/lib/goldengate/perf-backups"/*-apply-* >/dev/null 2>&1; then
  ok "perftune apply 自动创建运行前快照"
else
  fail "perftune apply 未创建快照"
fi
if env GOLDENGATE_PERF_ROOT="$TMP_PERF" GOLDENGATE_PERF_ALLOW_NONROOT=1 GOLDENGATE_PERF_NO_RUNTIME=1 \
     bash scripts/goldengate-perftune rollback pre-optimize >/dev/null \
   && [[ "$(cat "$TMP_PERF/etc/systemd/zram-generator.conf" 2>/dev/null)" == "legacy-zstd" ]] \
   && [[ "$(cat "$TMP_PERF/etc/sysctl.d/99-goldengate-zram.conf" 2>/dev/null)" == "legacy-swappiness100" ]] \
   && [[ ! -e "$TMP_PERF/etc/sysctl.d/99-goldengate-memory.conf" ]] \
   && [[ ! -e "$TMP_PERF/etc/systemd/zram-generator.conf.d/90-goldengate-zram.conf" ]]; then
  ok "perftune rollback pre-optimize 恢复旧配置并移除新配置"
else
  fail "perftune rollback pre-optimize 回滚结果不正确"
fi
if ! grep -q 'vm.swappiness = 100' scripts/apply-theme.sh scripts/setup-goldengate-integration.sh; then
  ok "旧版 swappiness=100 冲突配置已移除"
else
  fail "仍存在旧版 swappiness=100 配置"
fi
if grep -q 'systemctl disable docker.service docker.socket containerd.service' scripts/chroot-setup.sh; then
  ok "Docker 默认不自启（保留安装，按需 systemctl start docker）"
else
  fail "Docker 仍默认开机自启"
fi
rm -rf "$TMP_PERF"

echo "== 4. v2 主镜像不再合并大型国产应用"
for pkg in wps-office linuxqq wechat-universal-bwrap wechat-bin; do
  if grep -Ev '^\s*#' scripts/packages.sh | grep -q "^${pkg}$"; then fail "主镜像清单仍含 $pkg"; else ok "主镜像清单不含 $pkg"; fi
done
if grep -q 'build-aur.sh' .github/workflows/build-iso.yml; then fail "v2 CI 仍在构建大应用包"; else ok "v2 CI 不构建大应用包"; fi
grep -q 'branches: \[v2\]' .github/workflows/build-iso.yml && ok "v2 CI 仅在 v2 分支触发" || fail "v2 CI 触发分支不正确"
grep -q 'v2-latest' .github/workflows/build-iso.yml && ok "v2 CI 发布 v2-latest（不覆盖旧版 iso-latest）" || fail "缺少 v2-latest 发布"
if grep -q 'gh release delete iso-latest' .github/workflows/build-iso.yml; then fail "v2 CI 会覆盖旧版 iso-latest"; else ok "旧版 iso-latest 不会被覆盖"; fi

echo "== 5. Live ISO 与安装器接入自研 Shell"
grep -q 'setup-goldengate-integration.sh' iso/profile/airootfs/root/customize_airootfs.sh && ok "Live 构建期调用自研 Shell 集成脚本" || fail "Live 未调用集成脚本"
grep -q 'fetch-upstream.sh' iso/build.sh && ok "iso/build.sh 准备固定上游主题资源" || fail "iso/build.sh 未调用 fetch-upstream.sh"
if grep -q 'fetch-aurora.sh' iso/build.sh; then fail "iso/build.sh 仍下载 Aurora"; else ok "iso/build.sh 已移除 Aurora 依赖"; fi
grep -q 'setup-goldengate-integration.sh' scripts/chroot-setup.sh && ok "目标系统 chroot 安装自研 Shell" || fail "chroot-setup.sh 未接入集成脚本"
grep -q 'apply-theme.sh' scripts/setup-goldengate-integration.sh && ok "集成脚本应用自研桌面主题" || fail "集成脚本未调用 apply-theme.sh"
grep -q '/opt/goldengate/upstream' install.sh && ok "安装器复制自研 Shell 主题资源" || fail "install.sh 未复制 upstream 资源"
grep -q -- '--upstream /opt/goldengate/upstream' install.sh && ok "安装器向 chroot 传入 upstream 路径" || fail "install.sh 未传入 --upstream"
if grep -q 'aurora-theme.pkg.tar.zst' iso/build.sh scripts/setup-goldengate-integration.sh install.sh; then
  fail "主流程仍依赖 Aurora 包"
else
  ok "主流程已不再依赖 Aurora 包"
fi
if grep -q '^GTK_IM_MODULE=' iso/profile/airootfs/etc/environment.d/10-goldengate-fcitx5.conf; then
  fail "Live 仍设置 GTK_IM_MODULE（会弹 Wayland 输入法诊断）"
else
  ok "Live 不再设置 GTK_IM_MODULE/QT_IM_MODULE"
fi
grep -q '^XMODIFIERS=@im=fcitx' iso/profile/airootfs/etc/environment.d/10-goldengate-fcitx5.conf && ok "XMODIFIERS 保留供 XWayland 使用" || fail "XMODIFIERS 缺失"

echo "== 5a. 双系统安装（--dual-boot）"
for pat in 'DUAL_BOOT=0' 'MIN_DUAL_ROOT_GIB' '--dual-boot' 'find_existing_esp' 'sgdisk --set-alignment=2048' 'GG-BOOT' 'GG-ROOT' '--esp-path=/efi --boot-path=/boot install' 'BitLocker'; do
  grep -q -- "$pat" install.sh scripts/chroot-setup.sh && ok "双系统脚本含 $pat" || fail "双系统脚本缺少 $pat"
done
if grep -q 'sgdisk --zap-all "\$DISK"' install.sh; then
  # 只应存在于非双系统分支；确认双系统分支之前有 DUAL_BOOT 条件
  awk '/if \[\[ "\$DUAL_BOOT" -eq 1 \]\]; then/{in_dual=1} /^else$/{if(in_dual) in_dual=0} /sgdisk --zap-all "\$DISK"/{if(in_dual) exit 1}' install.sh \
    && ok "双系统分支不执行 sgdisk --zap-all" || fail "双系统分支仍会清空整盘"
else
  ok "双系统分支不执行 sgdisk --zap-all"
fi
grep -q 'goldengate-install-dualboot.desktop' iso/profile/airootfs/root/customize_airootfs.sh && ok "Live 提供双系统安装入口" || fail "缺少双系统安装入口"
grep -q -- '--dual-boot' iso/profile/airootfs/etc/motd && ok "motd 说明双系统命令" || fail "motd 缺少双系统说明"
grep -q 'os-prober' scripts/packages.sh && ok "目标系统包含 os-prober" || fail "缺少 os-prober"

echo "== 5b. 独立应用包"
[[ -s scripts/build-app-pack.sh ]] && ok "scripts/build-app-pack.sh 存在" || fail "缺少应用包构建脚本"
[[ -s .github/workflows/build-apps.yml ]] && ok "build-apps.yml 存在" || fail "缺少应用包工作流"
for pat in 'wps-office' 'linuxqq' 'wechat-universal-bwrap' 'WECHAT_ALIAS_ICON=yes' 'pactree' 'install-apps.sh'; do
  grep -q "$pat" scripts/build-aur.sh scripts/build-app-pack.sh && ok "应用包脚本含 $pat" || fail "应用包脚本缺少 $pat"
done
grep -q 'apps-latest' .github/workflows/build-apps.yml && ok "应用包发布 apps-latest（不覆盖主镜像）" || fail "应用包发布标签缺失"
if grep -q 'build-aur.sh' .github/workflows/build-iso.yml; then fail "主镜像 CI 不应调用 build-aur.sh"; else ok "主镜像 CI 与应用包构建解耦"; fi

echo "== 5c. NVIDIA 580xx / GTX 1050 Ti 离线驱动"
for f in scripts/goldengate-nvidia scripts/install-nvidia-580xx.sh scripts/build-nvidia-pkgs.sh scripts/build-nvidia-pack.sh .github/workflows/build-nvidia-driver.yml; do
  [[ -s "$f" ]] && ok "$f 存在" || fail "缺少: $f"
done
for f in scripts/goldengate-nvidia scripts/install-nvidia-580xx.sh scripts/build-nvidia-pkgs.sh scripts/build-nvidia-pack.sh; do
  [[ -x "$f" ]] && ok "$f 可执行" || fail "$f 不可执行"
done
for pat in 'nvidia-580xx-dkms' 'nvidia-580xx-utils' 'opencl-nvidia-580xx' 'pactree' 'linux-headers' 'dkms autoinstall'; do
  grep -q "$pat" scripts/build-nvidia-pkgs.sh scripts/install-nvidia-580xx.sh && ok "驱动脚本含 $pat" || fail "驱动脚本缺少 $pat"
done
for pat in 'blacklist nouveau' 'modeset=1' 'nvidia_drm' 'mkinitcpio -P' '10de:1c8'; do
  grep -q "$pat" scripts/goldengate-nvidia && ok "goldengate-nvidia 含 $pat" || fail "goldengate-nvidia 缺少 $pat"
done
grep -q 'goldengate-nvidia' scripts/setup-goldengate-integration.sh && ok "集成脚本安装 goldengate-nvidia" || fail "集成脚本未安装 goldengate-nvidia"
grep -q 'goldengate-nvidia' iso/profile/profiledef.sh && ok "profiledef 含 goldengate-nvidia 权限" || fail "profiledef 缺少 goldengate-nvidia"
grep -q 'nvidia-latest' .github/workflows/build-nvidia-driver.yml && ok "驱动工作流发布 nvidia-latest" || fail "驱动工作流发布标签缺失"
TMP_NV="$(mktemp -d)"
cat >"$TMP_NV/lspci" <<'FAKE'
#!/bin/sh
echo "01:00.0 VGA compatible controller [0300]: NVIDIA Corporation GP107 [GeForce GTX 1050 Ti] [10de:1c82] (rev a1)"
FAKE
chmod +x "$TMP_NV/lspci"
nv_out="$(PATH="$TMP_NV:$PATH" bash scripts/goldengate-nvidia detect 2>&1 || true)"
if grep -q 'GTX 1050 Ti' <<<"$nv_out"; then
  ok "goldengate-nvidia detect 识别 GTX 1050 Ti（10de:1c82）"
else
  fail "goldengate-nvidia detect 未识别 GTX 1050 Ti"
fi
rm -rf "$TMP_NV"

echo "== 5d. 启动画面 / 联网向导 / 按显卡条件集成离线驱动"
grep -qx 'plymouth' <(source scripts/packages.sh; gg_package_list live) && ok "Live 软件包包含 plymouth" || fail "Live 缺少 plymouth"
grep -qx 'plymouth' <(source scripts/packages.sh; gg_package_list target) && ok "目标软件包包含 plymouth" || fail "目标缺少 plymouth"
grep -q 'HOOKS=(base udev plymouth' iso/profile/airootfs/etc/mkinitcpio.conf.d/archiso.conf && ok "Live mkinitcpio 已加入 plymouth 钩子" || fail "Live mkinitcpio 缺少 plymouth 钩子"
[[ -s assets/boot/goldengate/goldengate.plymouth ]] && ok "Plymouth 主题配置存在" || fail "缺少 goldengate.plymouth"
grep -q 'ModuleName=two-step' assets/boot/goldengate/goldengate.plymouth && ok "Plymouth 主题使用 two-step（动画帧 + 进度条）" || fail "Plymouth 主题模块不正确"
grep -q 'ProgressBarWidth=280' assets/boot/goldengate/goldengate.plymouth && grep -q 'ProgressBarHeight=6' assets/boot/goldengate/goldengate.plymouth && ok "Plymouth 细进度条尺寸已配置" || fail "Plymouth 进度条参数缺失"
anim_count="$(find assets/boot/goldengate -maxdepth 1 -name 'animation-*.png' | wc -l)"
[[ "$anim_count" -ge 48 ]] && ok "Plymouth 橙子呼吸动画帧: $anim_count 帧" || fail "Plymouth 动画帧不足: $anim_count"
grep -q 'Theme=goldengate' scripts/setup-goldengate-integration.sh && grep -q 'Theme=goldengate' scripts/chroot-setup.sh && ok "集成脚本/目标系统均写入 Plymouth 主题" || fail "Plymouth 主题配置未接入"
grep -q 'plymouth' scripts/chroot-setup.sh && ok "chroot-setup 配置 Plymouth 钩子" || fail "chroot-setup 未配置 Plymouth"
[[ -L iso/profile/airootfs/etc/systemd/system/systemd-time-wait-sync.service ]] && [[ "$(readlink iso/profile/airootfs/etc/systemd/system/systemd-time-wait-sync.service)" == "/dev/null" ]] && ok "Live 已屏蔽 systemd-time-wait-sync" || fail "Live 未屏蔽 systemd-time-wait-sync"
grep -q 'ln -sfn /dev/null /etc/systemd/system/systemd-time-wait-sync.service' scripts/chroot-setup.sh && ok "目标系统安装时屏蔽 systemd-time-wait-sync" || fail "目标系统未屏蔽 systemd-time-wait-sync"
grep -q 'splash vt.global_cursor_default=0' iso/profile/efiboot/loader/entries/01-goldengate.conf && ok "systemd-boot Live 启动项启用 quiet+splash" || fail "systemd-boot Live 启动项缺少 splash"
grep -q 'modprobe.blacklist=nouveau' iso/profile/efiboot/loader/entries/01-goldengate.conf && ok "Live 默认启动项禁用 nouveau（规避双显卡启动卡死）" || fail "Live 默认启动项未禁用 nouveau"
[[ -s iso/profile/efiboot/loader/entries/02-goldengate-compat.conf ]] && ! grep -q 'modprobe.blacklist=nouveau' iso/profile/efiboot/loader/entries/02-goldengate-compat.conf && ok "保留 NVIDIA 开源驱动兼容启动项" || fail "缺少兼容启动项"
grep -q 'splash' iso/profile/grub/grub.cfg && grep -q 'goldengate-compat' iso/profile/grub/grub.cfg && ok "GRUB Live 菜单已启用 splash 与兼容项" || fail "GRUB Live 菜单未更新"
grep -q 'splash' iso/profile/syslinux/archiso_sys-linux.cfg && grep -q 'arch_compat' iso/profile/syslinux/archiso_sys-linux.cfg && ok "syslinux Live 菜单已启用 splash 与兼容项" || fail "syslinux Live 菜单未更新"
grep -q 'mkinitcpio -P' iso/profile/airootfs/root/customize_airootfs.sh && ok "Live 构建期重建 initramfs 以打包 Plymouth 主题" || fail "Live 构建期未重建 initramfs"
grep -q 'splash vt.global_cursor_default=0' scripts/chroot-setup.sh && ok "目标系统 systemd-boot/GRUB 启动参数含 splash" || fail "目标系统启动参数缺少 splash"
[[ -x scripts/goldengate-net-setup ]] && ok "scripts/goldengate-net-setup 可执行" || fail "scripts/goldengate-net-setup 不可执行"
python3 -m py_compile scripts/goldengate-net-setup && ok "goldengate-net-setup Python 语法通过" || fail "goldengate-net-setup Python 语法失败"
for pat in 'nmcli' '"device", "wifi", "connect"' '"curl", "-fsSI"' '已联网，继续安装' '--ensure'; do
  grep -q -- "$pat" scripts/goldengate-net-setup && ok "联网向导含 $pat" || fail "联网向导缺少 $pat"
done
grep -q 'NET_SETUP=/usr/local/bin/goldengate-net-setup' iso/profile/airootfs/usr/local/bin/goldengate-install-live && grep -q '"$NET_SETUP" --ensure' iso/profile/airootfs/usr/local/bin/goldengate-install-live && ok "Live 安装入口先弹出联网向导" || fail "Live 安装入口未接联网向导"
grep -q 'Exec=/usr/local/bin/goldengate-install-live' iso/profile/airootfs/root/customize_airootfs.sh && ok "桌面安装图标改为用户态联网向导入口" || fail "桌面安装图标未更新"
grep -q 'net_mirror_reachable' install.sh && ok "安装器内含网络预检（未联网不做磁盘改动）" || fail "安装器缺少网络预检"
# Live 必须自带 install.sh 预检的每一个磁盘工具，否则会报“缺少安装所需工具，请确认是在 Arch Live 环境中运行”
live_pkgs="$(source scripts/packages.sh; gg_package_list live)"
for tool in pacstrap genfstab arch-chroot sgdisk mkfs.fat mkfs.ext4 blkid lsblk parted rsync mkswap fallocate partprobe; do
  grep -q "for tool in [^;]*\b${tool}\b" install.sh || fail "install.sh 预检清单中找不到 $tool（与自检不同步）"
  case "$tool" in
    pacstrap|genfstab|arch-chroot) provider=arch-install-scripts ;;
    sgdisk) provider=gptfdisk ;;
    mkfs.fat) provider=dosfstools ;;
    mkfs.ext4) provider=e2fsprogs ;;
    blkid|lsblk|mkswap|fallocate) provider=util-linux ;;
    parted|partprobe) provider=parted ;;
    rsync) provider=rsync ;;
  esac
  grep -qx "$provider" <<<"$live_pkgs" && ok "Live 软件包含 $provider（提供 $tool）" || fail "Live 缺少 $provider（安装器预检需要 $tool）"
done
grep -q 'missing_tools' iso/profile/airootfs/root/customize_airootfs.sh && ok "Live 构建期校验安装器磁盘工具（缺工具即构建失败）" || fail "Live 构建期缺少安装器工具校验"
grep -q 'nvidia-offline' iso/build.sh && grep -q 'nvidia-latest' iso/build.sh && ok "iso/build.sh 将优化版驱动包打进 ISO（必要时从 nvidia-latest 获取）" || fail "iso/build.sh 未集成驱动包"
grep -q 'detect-1050ti' scripts/goldengate-nvidia install.sh scripts/chroot-setup.sh && ok "驱动包按 GTX 1050 Ti 条件安装" || fail "缺少 detect-1050ti 条件"
grep -q 'install-nvidia-580xx.sh' scripts/chroot-setup.sh && ok "chroot 安装阶段调用 ISO 内置驱动安装脚本" || fail "chroot 未调用驱动安装脚本"
if grep -qE '^[[:space:]]*(echo|printf).*blacklist nouveau' scripts/chroot-setup.sh; then
  fail "chroot-setup 仍无条件写 nouveau 黑名单"
else
  ok "非 1050 Ti 机器不会被无条件写 nouveau 黑名单"
fi
grep -q 'goldengate-net-setup' scripts/setup-goldengate-integration.sh && [[ -x scripts/goldengate-net-setup ]] && ok "联网向导已纳入集成脚本且可执行" || fail "联网向导未纳入集成脚本或缺少执行权限"
grep -q 'SDDM_THEME' scripts/apply-theme.sh && grep -q '10-goldengate-live.conf' scripts/apply-theme.sh && ok "Live SDDM 使用轻量 breeze 自动登录（避免主题冲突）" || fail "Live SDDM 主题冲突保护缺失"
TMP_GPU="$(mktemp -d)"
cat >"$TMP_GPU/lspci" <<'FAKE'
#!/bin/sh
echo "01:00.0 VGA compatible controller [0300]: NVIDIA Corporation GP107 [GeForce GTX 1050 Ti] [10de:1c82] (rev a1)"
FAKE
chmod +x "$TMP_GPU/lspci"
PATH="$TMP_GPU:$PATH" bash scripts/goldengate-nvidia detect-1050ti >/dev/null 2>&1 && ok "detect-1050ti 对 1050 Ti 返回 0" || fail "detect-1050ti 未匹配 1050 Ti"
cat >"$TMP_GPU/lspci" <<'FAKE'
#!/bin/sh
echo "00:02.0 VGA compatible controller [0300]: Intel Corporation UHD Graphics 620 [8086:5917] (rev 07)"
FAKE
PATH="$TMP_GPU:$PATH" bash scripts/goldengate-nvidia detect-1050ti >/dev/null 2>&1 && fail "detect-1050ti 误把 Intel 核显当 1050 Ti" || ok "detect-1050ti 对 Intel 核显返回非 0"
cat >"$TMP_GPU/lspci" <<'FAKE'
#!/bin/sh
echo "01:00.0 VGA compatible controller [0300]: NVIDIA Corporation AD102 [GeForce RTX 4090] [10de:2684] (rev a1)"
FAKE
PATH="$TMP_GPU:$PATH" bash scripts/goldengate-nvidia detect-1050ti >/dev/null 2>&1 && fail "detect-1050ti 误把 RTX 4090 当 1050 Ti" || ok "detect-1050ti 对其他 NVIDIA 显卡返回非 0"
rm -rf "$TMP_GPU"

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
pkgs_all="$( source scripts/packages.sh; gg_package_list live; gg_package_list target )"
if grep -qE '^#|^-|Aurora|1\.5\.2' <<<"$pkgs_all"; then
  fail "软件包清单混入注释或说明文字（会导致 pacstrap 失败）"
else
  ok "软件包清单已过滤注释并保持纯包名"
fi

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
