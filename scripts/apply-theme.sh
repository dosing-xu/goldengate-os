#!/usr/bin/env bash
# shellcheck disable=SC1111
# ============================================================================
# GoldenGate OS — 主题应用核心脚本
#
#   root 运行：安装系统级资源（壁纸/图标/布局脚本/应用菜单项/SDDM 登录主题），
#              再以目标用户身份写入桌面主题与 KDE 配置（浅色/深色两套均可用）。
#   普通用户运行：只为当前用户重新应用配置（用于切换外观），不触碰系统目录。
#
# 用法:
#   sudo bash apply-theme.sh --user goldengate --appearance dark
#   bash /usr/local/share/goldengate/scripts/apply-theme.sh --appearance light
# ============================================================================
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# shellcheck source=lib.sh
source "$SCRIPT_DIR/lib.sh"

# ------------------------------ 参数解析 ------------------------------------
TARGET_USER="${SUDO_USER:-$(id -un)}"
TARGET_HOME=""
APPEARANCE=""
WALLPAPER=""
UPSTREAM=""
SRC=""
SHARE="${GOLDENGATE_SHARE:-/usr/local/share/goldengate}"
APPLY_LAYOUT="auto"
SKIP_SDDM=0
SKIP_TUNING=0
FORCE_THEME=0
PHASE="auto"
CLEANUP_ONLY=0

usage() {
  cat <<'EOF'
用法: apply-theme.sh [选项]
  --user NAME            目标用户（root 运行时默认 SUDO_USER 或当前用户）
  --home DIR             目标用户主目录（默认从 /etc/passwd 读取）
  --appearance light|dark  外观（默认沿用已保存的外观，首次为 light）
  --wallpaper NAME       壁纸文件名（默认 light→金门晨曦 / dark→夜幕玻璃）
  --upstream DIR         上游主题源码目录（默认 /opt/goldengate/upstream，缺失时自动下载）
  --src DIR              GoldenGate 项目源码根目录（默认脚本上级目录）
  --share DIR            系统资源安装目录（默认 /usr/local/share/goldengate）
  --no-layout            应用后不立即重排桌面（安装阶段/chroot 内使用）
  --skip-sddm            不改 SDDM 登录主题
  --skip-tuning          不写入旧版 zram/sysctl 调优（由 GoldenGate 2.0 性能脚本接管）
  --force-theme          强制重新安装主题文件
  --cleanup-visuals      只清理桌面视觉层里非仿苹果的主题/图标/壁纸（root 运行会同时清理系统与用户目录）
  -h, --help             显示帮助
EOF
}

while [[ $# -gt 0 ]]; do
  case "$1" in
    --user) TARGET_USER="${2:?}"; shift 2 ;;
    --home) TARGET_HOME="${2:?}"; shift 2 ;;
    --appearance) APPEARANCE="${2:?}"; shift 2 ;;
    --wallpaper) WALLPAPER="${2:?}"; shift 2 ;;
    --upstream) UPSTREAM="${2:?}"; shift 2 ;;
    --src) SRC="${2:?}"; shift 2 ;;
    --share) SHARE="${2:?}"; shift 2 ;;
    --no-layout) APPLY_LAYOUT="no"; shift ;;
    --apply-layout) APPLY_LAYOUT="${2:?}"; shift 2 ;;
    --skip-sddm) SKIP_SDDM=1; shift ;;
    --skip-tuning) SKIP_TUNING=1; shift ;;
    --force-theme) FORCE_THEME=1; shift ;;
    --cleanup-visuals) CLEANUP_ONLY=1; shift ;;
    --phase) PHASE="${2:?}"; shift 2 ;;
    -h | --help) usage; exit 0 ;;
    *) gg_die "未知参数: $1（--help 查看用法）" ;;
  esac
done

case "$APPEARANCE" in
  "" | light | dark) ;;
  *) gg_die "--appearance 只能是 light 或 dark" ;;
esac

# 非 root 只能为当前用户应用
if [[ "$(id -u)" -ne 0 && "$PHASE" != "user" && "$TARGET_USER" != "$(id -un)" ]]; then
  gg_die "非 root 用户只能为当前用户 ($(id -un)) 应用主题，无法操作 $TARGET_USER（请用 sudo）"
fi

# 目标用户与主目录
if [[ -z "$TARGET_HOME" ]]; then
  TARGET_HOME="$(getent passwd "$TARGET_USER" 2>/dev/null | cut -d: -f6 || true)"
fi
[[ -n "$TARGET_HOME" && -d "$TARGET_HOME" ]] || gg_die "找不到用户 $TARGET_USER 的主目录（可用 --home 指定）"
TARGET_HOME="$(readlink -f "$TARGET_HOME")"

# 源码根（含 assets/ 与 scripts/）
if [[ -z "$SRC" ]]; then
  if [[ -d "$SCRIPT_DIR/../assets/wallpapers" ]]; then
    SRC="$(cd "$SCRIPT_DIR/.." && pwd)"
  elif [[ -d "$SHARE/assets/wallpapers" ]]; then
    SRC="$SHARE"
  elif [[ -d "$SHARE/wallpapers" ]]; then
    SRC="$SHARE"
  else
    gg_die "找不到 GoldenGate 资源目录（请用 --src 指定源码根目录）"
  fi
fi
SRC="$(readlink -f "$SRC")"
SHARE="$(readlink -m "$SHARE")"

# 资源解析：优先 $SRC，其次已安装的 $SHARE
resolve_asset() {
  local rel="$1"
  if [[ -e "$SRC/$rel" ]]; then echo "$SRC/$rel"; return 0; fi
  if [[ -e "$SHARE/$rel" ]]; then echo "$SHARE/$rel"; return 0; fi
  return 1
}

# 外观/壁纸默认值
if [[ -z "$APPEARANCE" ]]; then
  if [[ -f "$TARGET_HOME/.config/goldengate/appearance" ]]; then
    APPEARANCE="$(cat "$TARGET_HOME/.config/goldengate/appearance")"
  else
    APPEARANCE="light"
  fi
fi
if [[ "$APPEARANCE" == "dark" ]]; then
  DEFAULT_WALLPAPER="wallpaper-06-golden-gate-dark.png"
else
  DEFAULT_WALLPAPER="wallpaper-05-golden-gate-light.png"
fi
WALLPAPER="${WALLPAPER:-$DEFAULT_WALLPAPER}"

# 主题名称映射表
if [[ "$APPEARANCE" == "dark" ]]; then
  LNF_ID="com.github.vinceliuice.WhiteSurLiquid-dark"
  PLASMA_THEME="WhiteSurLiquid-dark"
  COLOR_SCHEME="WhiteSurLiquidDark"
  AURORAE_THEME="__aurorae__svg__WhiteSurLiquid-dark"
  ICON_THEME="WhiteSur-dark"
  CURSOR_THEME="MacTahoe-dark-cursors"
  KVANTUM_THEME="WhiteSurLiquidDark"
  SDDM_THEME="WhiteSur-dark"
else
  LNF_ID="com.github.vinceliuice.WhiteSurLiquid"
  PLASMA_THEME="WhiteSurLiquid"
  COLOR_SCHEME="WhiteSurLiquid"
  AURORAE_THEME="__aurorae__svg__WhiteSurLiquid"
  ICON_THEME="WhiteSur"
  CURSOR_THEME="MacTahoe-cursors"
  KVANTUM_THEME="WhiteSurLiquid"
  SDDM_THEME="WhiteSur-light"
fi

# ============================================================================
# 第一阶段：root —— 系统级资源
# ============================================================================
install_payload_root() {
  local src_wp src_icons src_layout src_scripts
  src_wp="$(resolve_asset assets/wallpapers)" || gg_die "找不到壁纸资源 assets/wallpapers"
  src_icons="$(resolve_asset assets/icons)" || gg_die "找不到图标资源 assets/icons"
  src_layout="$(resolve_asset scripts/layout.js)" || gg_die "找不到 scripts/layout.js"
  src_scripts="$(resolve_asset scripts)" || gg_die "找不到 scripts 目录"
  src_plasmoids="$(resolve_asset assets/plasmoids)" || gg_die "找不到 assets/plasmoids"
  src_photos="$(resolve_asset assets/photos)" || gg_die "找不到 assets/photos"

  gg_step "安装系统级资源 → $SHARE"
  mkdir -p "$SHARE/wallpapers" "$SHARE/icons" "$SHARE/scripts" "$SHARE/configs" "$SHARE/plasmoids" "$SHARE/photos"
  cp -f "$src_wp"/*.png "$SHARE/wallpapers/"
  cp -f "$src_icons"/* "$SHARE/icons/"
  cp -f "$src_scripts"/* "$SHARE/scripts/"
  rm -rf "$SHARE/plasmoids"/org.goldengate.*
  cp -r "$src_plasmoids"/org.goldengate.* "$SHARE/plasmoids/"
  cp -f "$src_photos"/*.png "$SHARE/photos/"
  chmod 755 "$SHARE/scripts/"*.sh "$SHARE/scripts/goldengate-layout" "$SHARE/scripts/goldengate-appearance" "$SHARE/scripts/goldengate-dock" 2>/dev/null || true
  cp -f "$src_layout" "$SHARE/layout.js"
  if src_cfg="$(resolve_asset configs)"; then cp -f "$src_cfg"/* "$SHARE/configs/" 2>/dev/null || true; fi

  # 用户头像（SDDM 登录界面 / 账户设置）
  if [[ -f "$SHARE/icons/avatar.png" ]]; then
    mkdir -p /usr/share/sddm/faces
    cp -f "$SHARE/icons/avatar.png" "/usr/share/sddm/faces/${TARGET_USER}.face.icon"
  fi

  # 系统级壁纸目录（Plasma 壁纸选择器、SDDM 背景使用）
  mkdir -p /usr/share/wallpapers/GoldenGate
  cp -f "$SHARE/wallpapers/"*.png /usr/share/wallpapers/GoldenGate/
  # 桌面小组件照片卡片（圆角透明 PNG，供 org.goldengate.widgets 引用）
  cp -f "$SHARE/photos/"*.png /usr/share/wallpapers/GoldenGate/

  # 菜单栏启动器图标（原创橙子 Logo，hicolor 供所有图标主题继承）
  mkdir -p /usr/share/icons/hicolor/scalable/apps
  cp -f "$SHARE/icons/orange.svg" /usr/share/icons/hicolor/scalable/apps/goldengate-apple.svg
  # macOS 12 原版 Launchpad 图标：多尺寸 RGBA PNG（WhiteSur SVG 带银边/阴影条，已弃用）
  rm -f /usr/share/icons/hicolor/scalable/apps/goldengate-launchpad.svg /usr/share/goldengate/launchpad.svg
  local lp_sz
  for lp_sz in 32 48 64 128 256 512; do
    if [[ -f "$SHARE/icons/launchpad-$lp_sz.png" ]]; then
      install -Dm644 "$SHARE/icons/launchpad-$lp_sz.png" "/usr/share/icons/hicolor/${lp_sz}x${lp_sz}/apps/goldengate-launchpad.png"
    fi
  done
  if [[ -f "$SHARE/icons/launchpad.png" ]]; then
    cp -f "$SHARE/icons/launchpad.png" /usr/share/goldengate/launchpad.png
  fi
  if command -v gtk-update-icon-cache >/dev/null 2>&1; then
    gtk-update-icon-cache -q -t /usr/share/icons/hicolor >/dev/null 2>&1 || true
  fi

  # 命令行工具
  install -Dm755 "$SHARE/scripts/goldengate-layout" /usr/local/bin/goldengate-layout
  install -Dm755 "$SHARE/scripts/goldengate-appearance" /usr/local/bin/goldengate-appearance
  install -Dm755 "$SHARE/scripts/goldengate-dock" /usr/local/bin/goldengate-dock

  # 应用菜单项（所有用户可见）
  mkdir -p /usr/share/applications
  cat >/usr/share/applications/goldengate-relayout.desktop <<EOF
[Desktop Entry]
Type=Application
Name=重新应用 macOS 12 Monterey 桌面布局
Name[en]=Re-apply macOS 12 Monterey Layout
Comment=重建顶部菜单栏与底部悬浮 Dock
Exec=/usr/local/bin/goldengate-layout --apply
Icon=goldengate-apple
Terminal=false
Categories=Settings;DesktopSettings;
EOF
  cat >/usr/share/applications/goldengate-appearance-dark.desktop <<EOF
[Desktop Entry]
Type=Application
Name=切换到深色外观（液态玻璃）
Name[en]=Switch to Dark Appearance
Exec=/usr/local/bin/goldengate-appearance dark
Icon=weather-clear-night
Terminal=false
Categories=Settings;DesktopSettings;
EOF
  cat >/usr/share/applications/goldengate-appearance-light.desktop <<EOF
[Desktop Entry]
Type=Application
Name=切换到浅色外观（液态玻璃）
Name[en]=Switch to Light Appearance
Exec=/usr/local/bin/goldengate-appearance light
Icon=weather-clear
Terminal=false
Categories=Settings;DesktopSettings;
EOF
  gg_ok "系统资源已安装"
}

install_sddm_root() {
  [[ "$SKIP_SDDM" -eq 1 ]] && { gg_info "跳过 SDDM 主题"; return 0; }
  local sddm_src="$UPSTREAM/WhiteSur-kde/sddm"
  if [[ ! -f "$sddm_src/install.sh" ]]; then
    gg_warn "未找到 SDDM 主题源码（$sddm_src），跳过登录界面主题"
    return 0
  fi
  gg_step "安装 SDDM 登录界面主题（WhiteSur Liquid Glass）"
  mkdir -p /usr/share/sddm/themes
  # 上游脚本会按 plasmashell 版本选择 6.2/6.0 主题并安装到 /usr/share/sddm/themes/WhiteSur-{light,dark}。
  # 在 chroot（无显示环境）里 plasmashell -v 可能探测不到版本，因此先尝试上游脚本，缺失时手动按 6.2 主题安装。
  (cd "$sddm_src" && QT_QPA_PLATFORM=offscreen bash ./install.sh </dev/null >/dev/null 2>&1) || true

  local dark_bg="/usr/share/wallpapers/GoldenGate/wallpaper-06-golden-gate-dark.png"
  local light_bg="/usr/share/wallpapers/GoldenGate/wallpaper-05-golden-gate-light.png"
  local pair name bg sver
  for pair in "WhiteSur-dark:$dark_bg" "WhiteSur-light:$light_bg"; do
    name="${pair%%:*}"; bg="${pair#*:}"
    if [[ ! -d "/usr/share/sddm/themes/$name" ]]; then
      for sver in WhiteSur-6.2 WhiteSur-6.0 WhiteSur-5.0; do
        [[ -d "$sddm_src/$sver" ]] || continue
        rm -rf "/usr/share/sddm/themes/$name"
        cp -r "$sddm_src/$sver" "/usr/share/sddm/themes/$name"
        cp -f "$sddm_src/images/background${name#WhiteSur}.jpeg" "/usr/share/sddm/themes/$name/background.jpeg" 2>/dev/null || true
        cp -f "$sddm_src/images/preview${name#WhiteSur}.jpeg" "/usr/share/sddm/themes/$name/preview.jpeg" 2>/dev/null || true
        sed -i "s/WhiteSur/${name}/g" "/usr/share/sddm/themes/$name/metadata.desktop" "/usr/share/sddm/themes/$name/Main.qml" 2>/dev/null || true
        break
      done
    fi
    if [[ -d "/usr/share/sddm/themes/$name" ]]; then
      printf '[General]\nbackground=%s\n' "$bg" >"/usr/share/sddm/themes/$name/theme.conf.user"
    else
      gg_warn "SDDM 主题目录不存在：/usr/share/sddm/themes/$name"
    fi
  done

  # 兼容性修补：WhiteSur-6.2 主题的 Main.qml 引用了 VirtualKeyboardLoader，而 Plasma 6.8 的
  # org.kde.breeze.components 已不再提供该类型，SDDM 会报 “VirtualKeyboardLoader is not a type” 并回退成残缺的登录界面。
  # 登录界面用不到屏幕键盘，这里把该块从已安装的主题里裁掉（明暗两套都处理，可重复执行）。
  for name in WhiteSur-dark WhiteSur-light; do
    local qml="/usr/share/sddm/themes/$name/Main.qml"
    [[ -f "$qml" ]] || continue
    if grep -q 'VirtualKeyboardLoader' "$qml"; then
      awk '
        /^[[:space:]]*VirtualKeyboardLoader[[:space:]]*\{/ { skip = 1; next }
        skip && /^[[:space:]]*\}[[:space:]]*$/ { skip = 0; next }
        !skip { print }
      ' "$qml" >"$qml.tmp" && mv -f "$qml.tmp" "$qml"
      gg_info "已修正 SDDM 主题 $name：移除不兼容的 VirtualKeyboardLoader 块"
    fi
  done

  mkdir -p /etc/sddm.conf.d
  cat >/etc/sddm.conf.d/10-goldengate.conf <<EOF
[Theme]
Current=${SDDM_THEME}

[General]
Numlock=on
EOF
  gg_ok "SDDM 登录主题已设置：${SDDM_THEME}"
}

# ============================================================================
# 性能调优（root）：zram 内存压缩交换 + 内核参数
#   低内存机器（4GB）/ Live 模式的 RAM overlay 下显著减少卡顿；
#   已安装到硬盘的机器同样受益（zram 优先于磁盘 swap）。
# ============================================================================
install_tuning_root() {
  gg_step "写入性能调优：zram 内存压缩交换 + sysctl"
  mkdir -p /etc/systemd /etc/sysctl.d

  cat >/etc/systemd/zram-generator.conf <<'EOF'
# GoldenGate OS — zram 内存压缩交换（zstd），由 zram-generator 在启动时自动创建
[zram0]
zram-size = min(ram / 2, 8192)
compression-algorithm = zstd
swap-priority = 100
fs-type = swap
EOF

  cat >/etc/sysctl.d/99-goldengate-zram.conf <<'EOF'
# GoldenGate OS — 配合 zram 的内核参数（zram 远比磁盘 swap 快，鼓励换出到 zram）
vm.swappiness = 100
vm.page-cluster = 0
vm.watermark_boost_factor = 0
vm.watermark_scale_factor = 125
EOF

  # 虚拟机图形兼容：VMware/KVM 等虚拟显卡（vmwgfx）上，KWin 6.8 的 OpenGL 合成会因 DRM framebuffer 创建失败
  # （GL_FRAMEBUFFER_INCOMPLETE_ATTACHMENT → GLFramebuffer 断言/段错误）而反复崩溃重启，严重时 plasmashell
  # 触发重启上限直接黑屏。用 systemd 用户环境生成器只在虚拟机里关闭 DRM modifiers / 直出扫描 / 三缓冲；
  # 物理机上 systemd-detect-virt 返回 none，不注入任何变量，保持完整性能。
  mkdir -p /usr/lib/systemd/user-environment-generators
  cat >/usr/lib/systemd/user-environment-generators/90-goldengate-vm-kwin <<'EOF'
#!/bin/sh
# GoldenGate OS — 仅在虚拟机中生效的 KWin 稳定性参数（物理机直接退出，不做任何限制）
case "$(systemd-detect-virt 2>/dev/null)" in
  ""|none|docker|podman|systemd-nspawn|lxc|lxc-libvirt|openvz|wsl|proot|pouch|container-other|private-users)
    exit 0 ;;
esac
echo "KWIN_DRM_USE_MODIFIERS=0"
echo "KWIN_DRM_NO_DIRECT_SCANOUT=1"
echo "KWIN_DRM_DISABLE_TRIPLE_BUFFERING=1"
EOF
  chmod 755 /usr/lib/systemd/user-environment-generators/90-goldengate-vm-kwin

  # 立即对当前运行的内核生效（chroot / Live 构建环境里可能不适用，忽略报错）
  sysctl -q --system >/dev/null 2>&1 || true
  gg_ok "zram-generator 与 sysctl 调优已写入"
}

# 桌面视觉层清理：只保留仿苹果 UI（WhiteSurLiquid / WhiteSur 图标 / GoldenGate）
cleanup_non_apple_visuals_root() {
  local base name d
  gg_step "清理系统桌面视觉层中非仿苹果主题"
  for base in /usr/share/wallpapers /usr/share/sddm/themes; do
    [[ -d "$base" ]] || continue
    for d in "$base"/*; do
      [[ -e "$d" || -L "$d" ]] || continue
      name="$(basename "$d")"
      if [[ "$base" == /usr/share/wallpapers ]]; then
        [[ "$name" == "GoldenGate" ]] || rm -rf "$d"
      else
        case "$name" in WhiteSur-dark | WhiteSur-light) ;; *) rm -rf "$d" ;; esac
      fi
    done
  done
  # 图标：系统目录只保留 hicolor 基础；仿苹果的 WhiteSur 图标在用户目录
  if [[ -d /usr/share/icons ]]; then
    for d in /usr/share/icons/*; do
      [[ -e "$d" || -L "$d" ]] || continue
      [[ "$(basename "$d")" == "hicolor" ]] || rm -rf "$d"
    done
  fi
  rm -rf /usr/share/plasma/desktoptheme/* 2>/dev/null || true
  rm -rf /usr/share/plasma/look-and-feel/* 2>/dev/null || true
  gg_ok "已清理系统非仿苹果主题（保留 GoldenGate 壁纸、WhiteSur SDDM、hicolor 基础图标）"
}

cleanup_non_apple_visuals_user() {
  local root="$TARGET_HOME/.local/share" cfg="$TARGET_HOME/.config" d name sub
  gg_step "清理用户主题中的非仿苹果变体"
  for sub in plasma/desktoptheme plasma/look-and-feel; do
    [[ -d "$root/$sub" ]] || continue
    for d in "$root/$sub"/*; do
      [[ -e "$d" || -L "$d" ]] || continue
      name="$(basename "$d")"
      case "$name" in
        WhiteSurLiquid | WhiteSurLiquid-dark | com.github.vinceliuice.WhiteSurLiquid | com.github.vinceliuice.WhiteSurLiquid-dark) ;;
        *) rm -rf "$d" ;;
      esac
    done
  done
  if [[ -d "$root/aurorae/themes" ]]; then
    for d in "$root/aurorae/themes"/WhiteSur*; do
      [[ -e "$d" || -L "$d" ]] || continue
      name="$(basename "$d")"
      case "$name" in WhiteSurLiquid*) ;; *) rm -rf "$d" ;; esac
    done
  fi
  if [[ -d "$root/icons" ]]; then
    for d in "$root/icons"/*; do
      [[ -e "$d" || -L "$d" ]] || continue
      name="$(basename "$d")"
      case "$name" in
        WhiteSur | WhiteSur-dark | WhiteSur-light | MacTahoe-cursors | MacTahoe-dark-cursors | hicolor) ;;
        *) rm -rf "$d" ;;
      esac
    done
  fi
  if [[ -d "$cfg/Kvantum" ]]; then
    for d in "$cfg/Kvantum"/*; do
      [[ -e "$d" || -L "$d" ]] || continue
      name="$(basename "$d")"
      case "$name" in WhiteSurLiquid | WhiteSurLiquidDark | kvantum.kvconfig) ;; *) rm -rf "$d" ;; esac
    done
  fi
  [[ "$(id -u)" -eq 0 ]] && chown -R "$TARGET_USER:$TARGET_USER" "$root" "$cfg/Kvantum" 2>/dev/null || true
  gg_ok "已清理未使用的主题变体（仅保留 WhiteSurLiquid 系列与 WhiteSur 图标 / MacTahoe 指针）"
}

# ============================================================================
# 第二阶段：目标用户 —— 主题文件 + KDE 配置 + 自启动布局
# ============================================================================
install_themes_user() {
  local need=0
  [[ "$FORCE_THEME" -eq 1 ]] && need=1
  [[ -f "$TARGET_HOME/.local/share/plasma/look-and-feel/com.github.vinceliuice.WhiteSurLiquid-dark/metadata.json" ]] || need=1
  [[ -f "$TARGET_HOME/.local/share/plasma/desktoptheme/WhiteSurLiquid-dark/metadata.desktop" ]] || need=1
  [[ -d "$TARGET_HOME/.local/share/icons/WhiteSur-dark" ]] || need=1
  [[ -d "$TARGET_HOME/.local/share/icons/MacTahoe-dark-cursors" ]] || need=1
  [[ -d "$TARGET_HOME/.config/Kvantum/WhiteSurLiquid" ]] || need=1
  [[ -d "$TARGET_HOME/.config/Kvantum/WhiteSurLiquidDark" ]] || need=1
  if [[ "$need" -eq 0 ]]; then
    gg_info "主题文件已存在，跳过安装（--force-theme 可强制重装）"
    return 0
  fi

  local log="$TARGET_HOME/.cache/goldengate-theme-install.log"
  mkdir -p "$TARGET_HOME/.cache"
  gg_step "安装主题文件到用户目录（WhiteSur Liquid + WhiteSur 图标 + MacTahoe 指针）"

  [[ -f "$UPSTREAM/WhiteSur-kde/install.sh" ]] || gg_die "缺少上游主题：$UPSTREAM/WhiteSur-kde/install.sh"
  [[ -f "$UPSTREAM/WhiteSur-icon-theme/install.sh" ]] || gg_die "缺少上游主题：$UPSTREAM/WhiteSur-icon-theme/install.sh"
  [[ -f "$UPSTREAM/MacTahoe-icon-theme/cursors/install.sh" ]] || gg_die "缺少上游主题：$UPSTREAM/MacTahoe-icon-theme/cursors/install.sh"

  # 以上游脚本原样安装（复制文件 + 生成各变体），输出写入日志
  : >"$log"
  (cd "$UPSTREAM/WhiteSur-kde" && bash ./install.sh) >>"$log" 2>&1 || gg_die "WhiteSur-kde 安装失败，见 $log"
  (cd "$UPSTREAM/WhiteSur-icon-theme" && HOME="$TARGET_HOME" bash ./install.sh -d "$TARGET_HOME/.local/share/icons") >>"$log" 2>&1 || gg_die "WhiteSur 图标安装失败，见 $log"
  # 把 WhiteSur 主题里的苹果 Logo（start-here）换成金门橙子，避免出现苹果商标
  local start_icon
  if [[ -f "$SHARE/icons/orange.svg" ]]; then
    while IFS= read -r -d '' start_icon; do
      cp -f "$SHARE/icons/orange.svg" "$start_icon"
    done < <(find "$TARGET_HOME/.local/share/icons" -maxdepth 4 -path '*WhiteSur*/places/*/start-here.svg' -print0 2>/dev/null)
  fi
  # 让 Dock 中保留的 KDE 应用也使用 WhiteSur 的 macOS 风格图形（避免 Kate 蓝羽毛、Haruna 默认图标破坏统一感）
  local icon_root theme_dir
  for theme_dir in "$TARGET_HOME/.local/share/icons"/WhiteSur "$TARGET_HOME/.local/share/icons"/WhiteSur-light "$TARGET_HOME/.local/share/icons"/WhiteSur-dark; do
    [[ -d "$theme_dir/apps/scalable" ]] || continue
    [[ -f "$theme_dir/apps/scalable/text-editor.svg" ]] && cp -f "$theme_dir/apps/scalable/text-editor.svg" "$theme_dir/apps/scalable/kate.svg"
    [[ -f "$theme_dir/apps/scalable/org.kde.haruna.svg" ]] && cp -f "$theme_dir/apps/scalable/org.kde.haruna.svg" "$theme_dir/apps/scalable/haruna.svg"
  done
  (cd "$UPSTREAM/MacTahoe-icon-theme/cursors" && bash ./install.sh) >>"$log" 2>&1 || gg_die "MacTahoe 指针安装失败，见 $log"

  # 上游把 Liquid 的 Kvantum 配置放在 Kvantum/WhiteSur/ 目录下，名字不是目录名，
  # Kvantum 只识别 “目录名 == 主题名”，这里单独整理出 WhiteSurLiquid / WhiteSurLiquidDark 两个主题目录
  local ksrc="$TARGET_HOME/.config/Kvantum/WhiteSur"
  local kv dst
  for kv in WhiteSurLiquid WhiteSurLiquidDark; do
    dst="$TARGET_HOME/.config/Kvantum/$kv"
    if [[ -f "$ksrc/$kv.kvconfig" ]]; then
      mkdir -p "$dst"
      cp -f "$ksrc/$kv.kvconfig" "$dst/$kv.kvconfig"
      [[ -f "$ksrc/$kv.svg" ]] && cp -f "$ksrc/$kv.svg" "$dst/$kv.svg"
    else
      gg_warn "未找到 Kvantum 主题文件 $ksrc/$kv.kvconfig"
    fi
  done

  [[ -d "$TARGET_HOME/.local/share/plasma/look-and-feel/com.github.vinceliuice.WhiteSurLiquid-dark" ]] \
    || gg_die "主题安装后仍未找到 WhiteSurLiquid-dark，请查看 $log"
  gg_ok "主题文件安装完成"
}


# Dock 图标统一按 macOS 1024 画布 / 824 主体（四周约 10% 透明安全区）显示。
# WhiteSur 的 SVG 基本撑满 viewBox，直接与 macOS 原版 Launchpad 并排放会偏大；
# 这里把 Dock 用到的图标统一缩小到 824/1024 并居中（透明边距，不是白色底）。
pad_dock_icons() {
  command -v python3 >/dev/null 2>&1 || { gg_warn "缺少 python3，跳过 Dock 图标安全区处理"; return 0; }
  local icons_root="$TARGET_HOME/.local/share/icons"
  [[ -d "$icons_root" ]] || return 0
  python3 - "$icons_root" <<'PY'
import os, re, sys
root = sys.argv[1]
names = {
    "file-manager.svg", "firefox.svg", "terminal.svg", "kate.svg", "text-editor.svg",
    "gpicview.svg", "org.kde.haruna.svg", "haruna.svg", "calc.svg",
    "accessories-calculator.svg", "accessories-screenshot.svg",
    "utilities-system-monitor.svg", "preferences-system.svg",
}
factor = 1024.0 / 824.0
seen = set()
for theme in ("WhiteSur", "WhiteSur-light", "WhiteSur-dark"):
    appdir = os.path.join(root, theme, "apps", "scalable")
    marker = os.path.join(root, theme, ".goldengate-dockpad")
    if os.path.exists(marker):
        continue
    for n in names:
        path = os.path.join(appdir, n)
        if not os.path.exists(path):
            continue
        real = os.path.realpath(path)
        if real in seen or not os.path.isfile(real):
            continue
        seen.add(real)
        st = os.stat(real)
        s = open(real, encoding="utf-8").read()
        def pad_tag(m):
            tag = m.group(0)
            wm = re.search(r'width="([0-9.]+)', tag)
            hm = re.search(r'height="([0-9.]+)', tag)
            if not wm or not hm:
                return tag
            w, h = float(wm.group(1)), float(hm.group(1))
            vm = re.search(r'viewBox="([^"]+)"', tag)
            if vm:
                vx, vy, vw, vh = [float(x) for x in re.split(r"[ ,]+", vm.group(1).strip())]
            else:
                vx, vy, vw, vh = 0.0, 0.0, w, h
            nw, nh = vw * factor, vh * factor
            nx = vx - (nw - vw) / 2.0
            ny = vy - (nh - vh) / 2.0
            vb = f'{nx:.3f} {ny:.3f} {nw:.3f} {nh:.3f}'
            if vm:
                tag = re.sub(r'viewBox="[^"]+"', f'viewBox="{vb}"', tag, count=1)
            else:
                tag = tag[:-1] + f' viewBox="{vb}">'
            return tag
        new = re.sub(r'<svg\b[^>]*>', pad_tag, s, count=1, flags=re.S)
        if new != s:
            open(real, "w", encoding="utf-8").write(new)
            os.chmod(real, st.st_mode)
    if os.path.isdir(appdir):
        open(marker, "w").write("824/1024 padding applied\n")
PY
  [[ "$(id -u)" -eq 0 ]] && chown -R "$TARGET_USER:$TARGET_USER" "$icons_root" 2>/dev/null || true
  gg_ok "Dock 图标已按 macOS 1024/824 透明安全区统一缩放"
}

write_user_configs() {
  local kw=(gg_kwrite "$TARGET_USER" "$TARGET_HOME")
  local cfg="$TARGET_HOME/.config"
  mkdir -p "$cfg/goldengate" "$cfg/autostart" "$cfg/Kvantum" "$cfg/fontconfig" \
           "$cfg/plasma-workspace/env" "$TARGET_HOME/.local/share/applications" \
           "$TARGET_HOME/.local/share/plasma/plasmoids"

  gg_step "写入 KDE 外观配置（外观: $APPEARANCE）"

  # ---- GoldenGate 自定义 plasmoid（菜单栏 / 状态栏 / 桌面小组件）----
  if [[ -d "$SHARE/plasmoids" ]]; then
    rm -rf "$TARGET_HOME/.local/share/plasma/plasmoids"/org.goldengate.*
    cp -r "$SHARE/plasmoids"/org.goldengate.* "$TARGET_HOME/.local/share/plasma/plasmoids/"
    [[ "$(id -u)" -eq 0 ]] && chown -R "$TARGET_USER:$TARGET_USER" "$TARGET_HOME/.local/share/plasma/plasmoids"
    gg_ok "已安装 GoldenGate 桌面外壳 plasmoid（菜单栏/状态栏/小组件）"
  fi

  # ---- 修复 MacTahoe 指针主题（否则 KWin Wayland 下鼠标指针完全不可见）----
  # 上游 MacTahoe-icon-theme 的 cursors_scalable/ 目录结构是坏的（子项是指向不存在目标的符号链接），
  # KWin 6 会优先读取 cursors_scalable 并反复报 “Failed to render …/default/default.svg”，结果画面里看不到鼠标。
  # 删掉坏的 cursors_scalable，让 KWin 回退到同主题内完好的 XCursor 位图（cursors/，Xcursor data v1.0）。
  local cdir
  for cdir in "$TARGET_HOME"/.local/share/icons/MacTahoe*-cursors; do
    [[ -d "$cdir" ]] || continue
    rm -rf "$cdir/cursors_scalable"
    [[ "$(id -u)" -eq 0 ]] && chown -R "$TARGET_USER:$TARGET_USER" "$cdir"
  done
  gg_ok "鼠标指针主题已修复（回退到 XCursor 位图）"

  # ---- 开机动画 Logo：把上游 WhiteSur look-and-feel 里的苹果 Logo 换成原创橙子 ----
  if [[ -f "$SHARE/icons/orange.svg" ]]; then
    local lf_logo
    for lf_logo in "$TARGET_HOME"/.local/share/plasma/look-and-feel/*/contents/splash/images/logo.svg; do
      [[ -f "$lf_logo" ]] || continue
      cp -f "$SHARE/icons/orange.svg" "$lf_logo"
      [[ "$(id -u)" -eq 0 ]] && chown "$TARGET_USER:$TARGET_USER" "$lf_logo"
    done
    gg_ok "开机动画 Logo 已替换为橙子"
  fi

  # ---- 关闭 KDE 空闲自动锁屏（保持 macOS 桌面观感；Super+L 仍可手动锁屏）----
  "${kw[@]}" --file kscreenlockerrc --group Daemon --key Autolock false
  "${kw[@]}" --file kscreenlockerrc --group Daemon --key LockOnResume false
  "${kw[@]}" --file kscreenlockerrc --group Daemon --key Timeout 0

  # ---- 全局主题（颜色 / 图标 / 指针 /  plasma 主题 / 窗口装饰 / 启动画面）----
  if command -v plasma-apply-lookandfeel >/dev/null 2>&1; then
    plasma-apply-lookandfeel -a "$LNF_ID" >/dev/null 2>&1 || gg_warn "plasma-apply-lookandfeel 未成功，改用逐项写入"
  fi
  # 逐项覆盖，确保结果不依赖全局主题的 defaults 是否完整
  if ! command -v plasma-apply-colorscheme >/dev/null 2>&1 || ! plasma-apply-colorscheme "$COLOR_SCHEME" >/dev/null 2>&1; then
    "${kw[@]}" --file kdeglobals --group General --key ColorScheme "$COLOR_SCHEME"
  fi
  if ! command -v plasma-apply-desktoptheme >/dev/null 2>&1 || ! plasma-apply-desktoptheme "$PLASMA_THEME" >/dev/null 2>&1; then
    "${kw[@]}" --file plasmarc --group Theme --key name "$PLASMA_THEME"
  fi
  if ! command -v plasma-apply-cursortheme >/dev/null 2>&1 || ! plasma-apply-cursortheme "$CURSOR_THEME" >/dev/null 2>&1; then
    "${kw[@]}" --file kcminputrc --group Mouse --key cursorTheme "$CURSOR_THEME"
  fi
  "${kw[@]}" --file kcminputrc --group Mouse --key cursorSize 24

  # ---- kdeglobals ----
  "${kw[@]}" --file kdeglobals --group KDE --key LookAndFeelPackage "$LNF_ID"
  "${kw[@]}" --file kdeglobals --group Icons --key Theme "$ICON_THEME"
  "${kw[@]}" --file kdeglobals --group KDE --key widgetStyle kvantum
  "${kw[@]}" --file kdeglobals --group KDE --key SingleClick true
  "${kw[@]}" --file kdeglobals --group General --key BrowserApplication firefox.desktop
  "${kw[@]}" --file kdeglobals --group General --key ColorScheme "$COLOR_SCHEME"
  "${kw[@]}" --file kdeglobals --group General --key font "Inter Variable,10,-1,5,50,0,0,0,0,0"
  "${kw[@]}" --file kdeglobals --group General --key fixed "JetBrains Mono,10,-1,5,50,0,0,0,0,0"
  "${kw[@]}" --file kdeglobals --group General --key menuFont "Inter Variable,10,-1,5,50,0,0,0,0,0"
  "${kw[@]}" --file kdeglobals --group General --key toolBarFont "Inter Variable,10,-1,5,50,0,0,0,0,0"
  "${kw[@]}" --file kdeglobals --group General --key smallestReadableFont "Inter Variable,8,-1,5,50,0,0,0,0,0"

  # ---- 启动画面 ----
  "${kw[@]}" --file ksplashrc --group KSplash --key Theme "$LNF_ID"

  # ---- Plasma 桌面主题 ----
  "${kw[@]}" --file plasmarc --group Theme --key name "$PLASMA_THEME"

  # ---- 窗口装饰（左侧红黄绿三色按钮 + 圆角液态玻璃）+ KWin 特效 ----
  "${kw[@]}" --file kwinrc --group org.kde.kdecoration2 --key library org.kde.kwin.aurorae
  "${kw[@]}" --file kwinrc --group org.kde.kdecoration2 --key theme "$AURORAE_THEME"
  "${kw[@]}" --file kwinrc --group org.kde.kdecoration2 --key ButtonsOnLeft XAI
  "${kw[@]}" --file kwinrc --group org.kde.kdecoration2 --key ButtonsOnRight ""
  "${kw[@]}" --file kwinrc --group Plugins --key blurEnabled true
  "${kw[@]}" --file kwinrc --group Plugins --key magiclampEnabled true
  "${kw[@]}" --file kwinrc --group Effect-blur --key BlurStrength 16
  "${kw[@]}" --file kwinrc --group Effect-blur --key NoiseStrength 4
  "${kw[@]}" --file kwinrc --group Effect-blur --key Saturation 150
  # 流畅度：合成器低延迟策略（鼠标/滚动/窗口拖动更跟手）
  "${kw[@]}" --file kwinrc --group Compositing --key LatencyPolicy Low

  # ---- 后台减负：关闭 Baloo 文件全文索引（Live 与低配机器上明显减少 CPU/磁盘占用）----
  "${kw[@]}" --file baloofilerc --group Basic --key Indexing-Enabled false

  # ---- fcitx5 交给 KWin 作为 Wayland 输入法启动（原生 Wayland 应用可输入中文，且不再弹“Wayland 诊断”提示）----
  local vk_desktop="" cand
  for cand in /usr/share/applications/org.fcitx.Fcitx5.desktop \
              /usr/share/applications/fcitx5-wayland-launcher.desktop \
              /usr/share/applications/fcitx5.desktop; do
    if [[ -f "$cand" ]] && grep -q 'X-KDE-Wayland-VirtualKeyboard=true' "$cand"; then vk_desktop="$cand"; break; fi
  done
  if [[ -z "$vk_desktop" ]]; then
    while IFS= read -r cand; do [[ -n "$cand" ]] && vk_desktop="$cand" && break; done < <(
      grep -rl 'X-KDE-Wayland-VirtualKeyboard=true' /usr/share/applications /etc/xdg/autostart 2>/dev/null | xargs -r grep -il fcitx 2>/dev/null || true
    )
  fi
  if [[ -n "$vk_desktop" ]]; then
    # 注意：KWin 读取的是 kwinrc [Wayland] 下名为 InputMethod 的键，值为 .desktop 文件路径（KWin 再取其中的 Exec 启动）。
    # 不能写成 InputMethod[$e]：kwriteconfig6 会把方括号转义成字面键名，KWin 读不到，变成不生效。
    "${kw[@]}" --file kwinrc --group Wayland --key InputMethod "$vk_desktop"
    "${kw[@]}" --file kwinrc --group Wayland --key VirtualKeyboardEnabled true
    # 只让 KWin 拉起 fcitx5（KWin 会带上 WAYLAND_SOCKET，原生 Wayland 输入法协议可用，也不再弹诊断提示）；
    # 用 Hidden=true 屏蔽 XDG 自启动项，避免两个 fcitx5 实例互相抢 D-Bus 名称。
    mkdir -p "$cfg/autostart"
    cat >"$cfg/autostart/org.fcitx.Fcitx5.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=Fcitx 5
Hidden=true
EOF
    gg_info "fcitx5 已设为 KWin Wayland 输入法（$vk_desktop），并屏蔽其 XDG 自启动"
  else
    gg_warn "未找到 fcitx5 的 Wayland 虚拟键盘启动项，跳过 KWin 输入法配置"
  fi

  # ---- Kvantum（Qt 应用样式：液态玻璃）----
  cat >"$cfg/Kvantum/kvantum.kvconfig" <<EOF
[General]
theme=${KVANTUM_THEME}
EOF

  # ---- 首次登录杂项：跳过欢迎中心 / 关闭 KWallet 弹窗 ----
  local plasma_ver
  plasma_ver="$(plasmashell --version 2>/dev/null | awk '{print $2}' || true)"
  plasma_ver="${plasma_ver:-6.8.4}"
  "${kw[@]}" --file plasma-welcomerc --group General --key LastSeenVersion "$plasma_ver"
  "${kw[@]}" --file plasma-welcomerc --group General --key LiveEnvironment false
  "${kw[@]}" --file kwalletrc --group Wallet --key Enabled false
  "${kw[@]}" --file kwalletrc --group Wallet --key First Use false

  # ---- 快捷键：Spotlight（KRunner）= Command(Windows/Meta) + Space ----
  # kglobalshortcutsrc 条目格式: <当前快捷键，Tab 分隔>,<默认快捷键，Tab 分隔>,<说明>
  "${kw[@]}" --file kglobalshortcutsrc --group org.kde.krunner.desktop --key _k_friendly_name KRunner
  "${kw[@]}" --file kglobalshortcutsrc --group org.kde.krunner.desktop --key _launch \
    $'Meta+Space\tAlt+Space,Alt+Space\tAlt+F2\tSearch,KRunner'

  # ---- 账户头像 ----
  if [[ -f "$SHARE/icons/avatar.png" ]]; then
    cp -f "$SHARE/icons/avatar.png" "$TARGET_HOME/.face.icon"
  fi

  # ---- 字体替换（SF Pro → Inter，苹方 → 思源黑体）----
  local fonts_conf
  if fonts_conf="$(resolve_asset configs/fonts.conf)"; then
    cp -f "$fonts_conf" "$cfg/fontconfig/fonts.conf"
    command -v fc-cache >/dev/null 2>&1 && fc-cache -f >/dev/null 2>&1 || true
  fi

  # ---- 中文输入法 fcitx5 环境变量 + 拼音配置 ----
  # KDE Wayland 下由 KWin 以 text-input 协议拉起 fcitx5，Qt/GTK 应用无需（也不应）再设置
  # GTK_IM_MODULE/QT_IM_MODULE —— 否则 fcitx5 会在首次登录时弹出“Wayland 诊断”通知遮挡桌面。
  # 仅保留 XMODIFIERS 供 XWayland 旧应用输入中文。
  cat >"$cfg/plasma-workspace/env/fcitx5.sh" <<'EOF'
export XMODIFIERS=@im=fcitx
EOF
  local fcitx_profile
  if fcitx_profile="$(resolve_asset configs/fcitx5-profile)"; then
    mkdir -p "$cfg/fcitx5"
    cp -f "$fcitx_profile" "$cfg/fcitx5/profile"
  fi

  # ---- 记录当前外观与壁纸（布局脚本读取）----
  printf '%s\n' "$APPEARANCE" >"$cfg/goldengate/appearance"
  printf '%s\n' "$WALLPAPER" >"$cfg/goldengate/wallpaper"

  # ---- 首次登录自启动：等 Plasma 就绪后重排顶栏 + Dock ----
  cat >"$cfg/autostart/goldengate-layout.desktop" <<EOF
[Desktop Entry]
Type=Application
Name=GoldenGate 桌面布局
Comment=Apply macOS 12 Monterey style menu bar and dock
Exec=/usr/local/bin/goldengate-layout --first-login
Icon=goldengate-apple
Terminal=false
OnlyShowIn=KDE;
NoDisplay=true
X-KDE-autostart-after=panel
EOF
  gg_ok "KDE 配置已写入（${APPEARANCE}）"
}

run_layout_if_possible() {
  [[ "$APPLY_LAYOUT" == "no" ]] && return 0
  [[ "$(id -u)" -eq 0 ]] && return 0
  if [[ -n "${WAYLAND_DISPLAY:-}${DISPLAY:-}" ]] && command -v qdbus6 >/dev/null 2>&1 \
     && qdbus6 org.kde.plasmashell >/dev/null 2>&1; then
    gg_step "在运行中的 Plasma 会话里重排桌面"
    /usr/local/bin/goldengate-layout --apply || gg_warn "布局重排失败，可稍后在应用菜单点击“重新应用 macOS 12 Monterey 桌面布局”"
  fi
}

# ============================================================================
# 主流程
# ============================================================================
if [[ "$CLEANUP_ONLY" -eq 1 ]]; then
  if [[ "$(id -u)" -eq 0 && "$PHASE" != "user" ]]; then
    cleanup_non_apple_visuals_root
    [[ -f "$SHARE/scripts/apply-theme.sh" ]] || gg_die "找不到 $SHARE/scripts/apply-theme.sh，无法清理用户主题"
    gg_run_as_user "$TARGET_USER" "$TARGET_HOME" env HOME="$TARGET_HOME" \
      bash "$SHARE/scripts/apply-theme.sh" --phase user --cleanup-visuals \
        --user "$TARGET_USER" --home "$TARGET_HOME"
  else
    cleanup_non_apple_visuals_user
  fi
  exit 0
fi

if [[ "$(id -u)" -eq 0 && "$PHASE" != "user" ]]; then
  # ---------- root：先做系统级 ----------
  install_payload_root

  # 准备上游主题源码（必要时下载到缓存目录）
  if [[ -z "$UPSTREAM" ]]; then
    for cand in "/opt/goldengate/upstream" "$SRC/iso/upstream" "$SRC/upstream"; do
      if [[ -f "$cand/WhiteSur-kde/install.sh" ]]; then UPSTREAM="$cand"; break; fi
    done
    UPSTREAM="${UPSTREAM:-/var/cache/goldengate/upstream}"
  fi
  if [[ ! -f "$UPSTREAM/WhiteSur-kde/install.sh" || ! -f "$UPSTREAM/WhiteSur-icon-theme/install.sh" || ! -f "$UPSTREAM/MacTahoe-icon-theme/cursors/install.sh" ]]; then
    gg_step "下载上游主题源码（固定版本）→ $UPSTREAM"
    fetch_script="$(resolve_asset scripts/fetch-upstream.sh)" || gg_die "缺少 scripts/fetch-upstream.sh"
    bash "$fetch_script" "$UPSTREAM" || gg_die "上游主题下载失败，请检查网络后重试"
  fi

  # 壁纸存在性校验
  if [[ ! -f "$SHARE/wallpapers/$WALLPAPER" ]]; then
    gg_warn "壁纸 $WALLPAPER 不存在，改用 $DEFAULT_WALLPAPER"
    WALLPAPER="$DEFAULT_WALLPAPER"
  fi

  install_sddm_root
  cleanup_non_apple_visuals_root
  if [[ "$SKIP_TUNING" -eq 1 ]]; then
    gg_info "跳过旧版 zram/sysctl 调优（由 Goldengate 2.0 性能脚本接管）"
  else
    install_tuning_root
  fi

  # ---------- 切换到目标用户执行用户阶段 ----------
  gg_step "以用户 $TARGET_USER 身份应用桌面主题"
  gg_run_as_user "$TARGET_USER" "$TARGET_HOME" env HOME="$TARGET_HOME" \
    bash "$SHARE/scripts/apply-theme.sh" --phase user \
      --user "$TARGET_USER" --home "$TARGET_HOME" \
      --appearance "$APPEARANCE" --wallpaper "$WALLPAPER" \
      --upstream "$UPSTREAM" --src "$SRC" --share "$SHARE" \
      --apply-layout "$APPLY_LAYOUT"
  exit 0
fi

# ---------- 用户阶段（root 通过 --phase user 进入，或普通用户直接运行）----------
FORCE_THEME="$FORCE_THEME" install_themes_user
pad_dock_icons
cleanup_non_apple_visuals_user

# 壁纸回退（用户阶段再确认一次）
if [[ ! -f "$SHARE/wallpapers/$WALLPAPER" ]]; then
  if [[ -f "/usr/share/wallpapers/GoldenGate/$WALLPAPER" ]]; then
    mkdir -p "$SHARE/wallpapers"
    cp -f "/usr/share/wallpapers/GoldenGate/$WALLPAPER" "$SHARE/wallpapers/$WALLPAPER" 2>/dev/null || true
  fi
fi
if [[ ! -f "$SHARE/wallpapers/$WALLPAPER" ]]; then
  gg_warn "找不到壁纸 $WALLPAPER，改为 $DEFAULT_WALLPAPER"
  WALLPAPER="$DEFAULT_WALLPAPER"
fi

write_user_configs
run_layout_if_possible

printf '\n%sGoldenGate 主题已应用%s  外观: %s | 壁纸: %s | 图标: %s | 指针: %s\n' \
  "$GG_C_GREEN" "$GG_C_RESET" "$APPEARANCE" "$WALLPAPER" "$ICON_THEME" "$CURSOR_THEME"
[[ "$APPLY_LAYOUT" == "no" || "$(id -u)" -eq 0 ]] && \
  echo "提示: 首次登录桌面后会自动生成顶部菜单栏与底部 Dock；也可手动执行 goldengate-layout --apply"