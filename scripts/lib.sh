#!/usr/bin/env bash
# shellcheck disable=SC2034,SC1111
# GoldenGate OS — 公共函数库
# shellcheck shell=bash

# ---------- 颜色与日志 ----------
if [[ -t 1 ]]; then
  GG_C_RESET=$'\033[0m'; GG_C_BLUE=$'\033[1;34m'; GG_C_GREEN=$'\033[1;32m'
  GG_C_YELLOW=$'\033[1;33m'; GG_C_RED=$'\033[1;31m'; GG_C_BOLD=$'\033[1m'
else
  GG_C_RESET=''; GG_C_BLUE=''; GG_C_GREEN=''
  GG_C_YELLOW=''; GG_C_RED=''; GG_C_BOLD=''
fi

gg_info() { printf '%s[GoldenGate]%s %s\n' "$GG_C_BLUE" "$GG_C_RESET" "$*"; }
gg_ok()   { printf '%s[  OK  ]%s %s\n' "$GG_C_GREEN" "$GG_C_RESET" "$*"; }
gg_warn() { printf '%s[ WARN ]%s %s\n' "$GG_C_YELLOW" "$GG_C_RESET" "$*" >&2; }
gg_err()  { printf '%s[ FAIL ]%s %s\n' "$GG_C_RED" "$GG_C_RESET" "$*" >&2; }
gg_die()  { gg_err "$*"; exit 1; }
gg_step() { printf '\n%s==> %s%s\n' "$GG_C_BOLD" "$*" "$GG_C_RESET"; }

# 是否开启演示/预演模式（只打印不执行破坏性命令）
GG_DRY_RUN="${GG_DRY_RUN:-0}"

# 以目标用户身份执行命令。
# 用法: gg_run_as_user <user> <home> <cmd> [args...]
gg_run_as_user() {
  local user="$1" home="$2"; shift 2
  local cmd=("$@")
  if [[ "$(id -u)" -eq 0 ]]; then
    local envs=(HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_DATA_HOME="$home/.local/share"
                XDG_CACHE_HOME="$home/.cache")
    if [[ "$user" == "root" ]]; then
      env "${envs[@]}" "${cmd[@]}"
    elif command -v runuser >/dev/null 2>&1; then
      # note: runuser 会重置 HOME，因此 env 放在 runuser 之后
      runuser -u "$user" -- env "${envs[@]}" "${cmd[@]}"
    elif command -v sudo >/dev/null 2>&1; then
      sudo -u "$user" -- env "${envs[@]}" "${cmd[@]}"
    else
      gg_die "无法以用户 $user 身份执行命令（缺少 runuser/sudo）"
    fi
  else
    # 非 root：只能操作当前用户
    if [[ "$user" != "$(id -un)" ]]; then
      gg_die "非 root 用户只能为当前用户 ($(id -un)) 应用主题，无法操作 $user"
    fi
    HOME="$home" XDG_CONFIG_HOME="$home/.config" XDG_DATA_HOME="$home/.local/share" \
    XDG_CACHE_HOME="$home/.cache" "${cmd[@]}"
  fi
}

# 给目标用户写 KDE 配置（kwriteconfig6），以目标用户身份执行
# 用法: gg_kwrite <user> <home> --file F --group G --key K [--delete] VALUE
gg_kwrite() {
  local user="$1" home="$2"; shift 2
  if command -v kwriteconfig6 >/dev/null 2>&1; then
    gg_run_as_user "$user" "$home" kwriteconfig6 "$@"
  elif [[ -n "${GG_FAKE_KWRITE:-}" ]]; then
    # 测试模式：把调用记录到文件，便于离线验证脚本流程
    printf 'kwriteconfig6' >>"$GG_FAKE_KWRITE"
    printf ' %q' "$@" >>"$GG_FAKE_KWRITE"
    printf '\n' >>"$GG_FAKE_KWRITE"
  else
    gg_die "未找到 kwriteconfig6（请先安装 plasma-workspace / kf6-kconfig）"
  fi
}

# 简单询问 yes/no；非交互环境下返回默认值
gg_confirm() {
  local prompt="$1" default="${2:-n}" ans
  if [[ ! -t 0 ]]; then
    [[ "$default" == "y" ]]
    return
  fi
  read -r -p "$prompt [y/N] " ans || true
  [[ "${ans,,}" == "y" || "${ans,,}" == "yes" ]]
}

gg_have() { command -v "$1" >/dev/null 2>&1; }

# 判断是否为 Arch 系环境
gg_is_arch() {
  [[ -f /etc/arch-release ]] || gg_have pacman
}