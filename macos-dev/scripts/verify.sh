#!/usr/bin/env bash
# verify.sh — post-install verification script
#
# Checks:
#   1. Symlink verification (platform-aware: macOS vs WSL/Linux)
#   2. bash -n on all bash config files
#   3. Config parse validation (delegates to check-configs.sh)
#   4. Tool availability spot-checks
#   5. Prints remaining manual steps
#
# Usage: bash scripts/verify.sh
# Exit: 0 if all checks pass, 1 if any fail

set -euo pipefail

REPO_ROOT="$(cd "$(dirname "$0")/.." && pwd)"

pass=0
fail=0

GREEN='\033[0;32m'
RED='\033[0;31m'
YELLOW='\033[0;33m'
RESET='\033[0m'

ok() {
  printf "  ${GREEN}ok${RESET}  %s\n" "$1"
  pass=$((pass + 1))
}

nok() {
  printf "  ${RED}NOK${RESET} %s\n" "$1"
  fail=$((fail + 1))
}

check() {
  local desc="$1"; shift
  if "$@" >/dev/null 2>&1; then
    ok "$desc"
  else
    nok "$desc"
  fi
}

# ── Platform detection ──────────────────────────────────────────────────────
detect_platform() {
  if [[ "$(uname -s)" == "Darwin" ]]; then
    echo "macos"
  elif grep -qi microsoft /proc/version 2>/dev/null; then
    echo "wsl"
  else
    echo "linux"
  fi
}

PLATFORM="$(detect_platform)"
echo "verify.sh — post-install verification"
echo "Platform: $PLATFORM"
echo ""

# ── 1. Symlink verification ────────────────────────────────────────────────
echo "Symlink checks:"

# Common symlinks (all platforms)
common_links=(
  ".bash_profile"
  ".bashrc"
  ".bash_aliases"
  ".inputrc"
  ".gitconfig"
  ".gitignore_global"
  ".tmux.conf"
  ".config/kitty/kitty.conf"
  ".config/starship.toml"
  ".config/lazygit/config.yml"
  ".config/opencode/opencode.jsonc"
  ".config/opencode/tui.jsonc"
  ".config/opencode/instructions/git-conventions.md"
  ".config/opencode/instructions/scratch-dirs.md"
  ".config/nvim"
  ".local/bin/dev"
)

for link in "${common_links[@]}"; do
  check "symlink: ~/$link" test -L "$HOME/$link"
done

# Platform-specific symlinks
if [[ "$PLATFORM" == "macos" ]]; then
  check "symlink: ~/.config/mise/config.toml" test -L "$HOME/.config/mise/config.toml"
  check "symlink: VS Code settings (macOS)" \
    test -L "$HOME/Library/Application Support/Code/User/settings.json"
  check "symlink: VS Code extensions (macOS)" \
    test -L "$HOME/Library/Application Support/Code/User/extensions.json"
elif [[ "$PLATFORM" == "wsl" || "$PLATFORM" == "linux" ]]; then
  # host-up owns the mise config on Linux. This sees only a link into this
  # checkout; one into another copy of setup, or a dangling one, passes.
  check "mise config is not this checkout's file" \
    test ! "$HOME/.config/mise/config.toml" -ef "$REPO_ROOT/mise/config.toml"
  check "symlink: VS Code settings (WSL)" \
    test -L "$HOME/.vscode-server/data/Machine/settings.json"
fi

# ── 2. Bash syntax check ───────────────────────────────────────────────────
echo ""
echo "Bash syntax checks:"
for f in bash/.bash_profile bash/.bashrc bash/.bash_aliases; do
  check "bash -n $f" bash -n "$REPO_ROOT/$f"
done

# ── 3. Config parse validation ──────────────────────────────────────────────
echo ""
echo "Config validation (check-configs.sh):"
if [[ -x "$REPO_ROOT/scripts/check-configs.sh" ]]; then
  if bash "$REPO_ROOT/scripts/check-configs.sh" >/dev/null 2>&1; then
    ok "check-configs.sh passed"
  else
    nok "check-configs.sh failed"
  fi
else
  nok "check-configs.sh not found or not executable"
fi

# ── 4. Tool availability spot-checks ───────────────────────────────────────
echo ""
echo "Tool availability:"
tools=(git delta starship mise uv fzf bat rg fd)
for tool in "${tools[@]}"; do
  check "$tool available" command -v "$tool"
done

# ── Layer 1a tools ────────────────────────────────────────────────────────
echo ""
echo "Layer 1a tools:"
check "atuin on PATH"            command -v atuin
check "tv (television) on PATH"  command -v tv
# Symlink must exist AND its target must resolve (catches dangling symlinks).
# shellcheck disable=SC2016  # $HOME is intentionally expanded by inner bash -c, not outer shell
check "atuin config symlink resolves" \
  bash -c 'test -L "$HOME/.config/atuin/config.toml" && test -e "$HOME/.config/atuin/config.toml"'
# shellcheck disable=SC2016  # $HOME is intentionally expanded by inner bash -c, not outer shell
check "television config symlink resolves" \
  bash -c 'test -L "$HOME/.config/television/config.toml" && test -e "$HOME/.config/television/config.toml"'

# ── Layer 1c tools ────────────────────────────────────────────────────────
echo ""
echo "Layer 1c tools:"
check "ghq on PATH"              command -v ghq
check "ghorg on PATH"            command -v ghorg
if command -v ghq &>/dev/null; then
  ghq_root_actual="$(ghq root 2>/dev/null)"
  if [[ "$ghq_root_actual" == "$HOME/code" ]]; then
    ok "ghq root resolves to \$HOME/code"
  else
    nok "ghq root resolves to \$HOME/code (got: $ghq_root_actual)"
  fi
fi

# ── Layer 1b-i tools ──────────────────────────────────────────────────────
echo ""
echo "Layer 1b-i tools:"
check "sesh on PATH"      command -v sesh
check "yazi on PATH"      command -v yazi
check "xh on PATH"        command -v xh
check "rip2 on PATH"      command -v rip2
check "jqp on PATH"       command -v jqp
check "diffnav on PATH"   command -v diffnav
check "carapace on PATH"  command -v carapace

# yazi configs
# shellcheck disable=SC2016  # $HOME expanded inside inner bash -c intentionally
check "yazi config symlink resolves" \
  bash -c 'test -L "$HOME/.config/yazi/yazi.toml" && test -e "$HOME/.config/yazi/yazi.toml"'
# shellcheck disable=SC2016
check "yazi keymap symlink resolves" \
  bash -c 'test -L "$HOME/.config/yazi/keymap.toml" && test -e "$HOME/.config/yazi/keymap.toml"'
# shellcheck disable=SC2016
check "yazi theme symlink resolves" \
  bash -c 'test -L "$HOME/.config/yazi/theme.toml" && test -e "$HOME/.config/yazi/theme.toml"'

# jqp config (~/.jqp.yaml)
# shellcheck disable=SC2016
check "jqp config symlink resolves" \
  bash -c 'test -L "$HOME/.jqp.yaml" && test -e "$HOME/.jqp.yaml"'

# diffnav config
# shellcheck disable=SC2016
check "diffnav config symlink resolves" \
  bash -c 'test -L "$HOME/.config/diffnav/config.yml" && test -e "$HOME/.config/diffnav/config.yml"'

# sesh.toml is a regular file (generated from template), NOT a symlink
# shellcheck disable=SC2016
check "sesh.toml is a generated regular file" \
  bash -c 'test -f "$HOME/.config/sesh/sesh.toml" && test ! -L "$HOME/.config/sesh/sesh.toml"'

# ── Layer 1b-ii (TPM + theming) ──────────────────────────────────────────
echo ""
echo "Layer 1b-ii:"
# shellcheck disable=SC2016  # $HOME expanded inside inner bash -c intentionally
check "TPM clone at ~/.tmux/plugins/tpm" \
  bash -c 'test -d "$HOME/.tmux/plugins/tpm"'
# shellcheck disable=SC2016
check "kitty dracula-pro.conf symlink resolves" \
  bash -c 'test -L "$HOME/.config/kitty/dracula-pro.conf" && test -e "$HOME/.config/kitty/dracula-pro.conf"'
# BAT_THEME env var check (indirect): .bashrc content.
# Wave C (theming Tier 3) switched BAT_THEME from "Dracula" to "Dracula Pro".
check "BAT_THEME is Dracula Pro in tracked .bashrc" \
  grep -qE 'export BAT_THEME="Dracula Pro"' "$REPO_ROOT/bash/.bashrc"

# ── Layer 1b-iii (cable channels + gh extensions + gh-dash) ──────────────
echo ""
echo "Layer 1b-iii:"
# shellcheck disable=SC2016  # $HOME expanded inside inner bash -c intentionally
check "television/cable symlink resolves as a directory" \
  bash -c 'test -L "$HOME/.config/television/cable" && test -d "$HOME/.config/television/cable"'
# shellcheck disable=SC2016
check "gh-dash config symlink resolves" \
  bash -c 'test -L "$HOME/.config/gh-dash/config.yml" && test -e "$HOME/.config/gh-dash/config.yml"'

# gh extensions (full mode only — requires `gh` authenticated)
if command -v gh &>/dev/null && gh extension list &>/dev/null; then
  ext_list="$(gh extension list 2>/dev/null)"
  for e in gh-dash gh-copilot gh-poi gh-markdown-preview gh-grep gh-aw gh-token; do
    if printf '%s' "$ext_list" | grep -q "$e"; then
      ok "gh extension installed: $e"
    else
      nok "gh extension installed: $e"
    fi
  done
else
  echo "  (gh extensions not checked — gh not on PATH or not authenticated)"
fi

# ── Desktop Layer 1 (macOS only) ─────────────────────────────────────
if [[ "$PLATFORM" == "macos" ]]; then
  echo ""
  echo "Desktop Layer 1:"
  # shellcheck disable=SC2016  # $HOME expansion inside inner bash -c is intentional
  check "aerospace config symlink resolves" \
    bash -c 'test -L "$HOME/.config/aerospace/aerospace.toml" && test -e "$HOME/.config/aerospace/aerospace.toml"'
  # shellcheck disable=SC2016
  check "sketchybarrc symlink resolves" \
    bash -c 'test -L "$HOME/.config/sketchybar/sketchybarrc" && test -e "$HOME/.config/sketchybar/sketchybarrc"'
  # shellcheck disable=SC2016
  check "sketchybar/colors.sh symlink resolves" \
    bash -c 'test -L "$HOME/.config/sketchybar/colors.sh" && test -e "$HOME/.config/sketchybar/colors.sh"'
  # shellcheck disable=SC2016
  check "sketchybar/plugins symlink resolves as a directory" \
    bash -c 'test -L "$HOME/.config/sketchybar/plugins" && test -d "$HOME/.config/sketchybar/plugins"'
  # shellcheck disable=SC2016
  check "bordersrc symlink resolves" \
    bash -c 'test -L "$HOME/.config/borders/bordersrc" && test -e "$HOME/.config/borders/bordersrc"'
  check "sketchybar LaunchAgent loaded" \
    bash -c "launchctl print gui/\$(id -u)/com.felixkratz.sketchybar"
  check "borders LaunchAgent loaded" \
    bash -c "launchctl print gui/\$(id -u)/com.felixkratz.borders"

  echo ""
  echo "Desktop Layer 2:"
  # shellcheck disable=SC2016
  check "hammerspoon init symlink resolves" \
    bash -c 'test -L "$HOME/.hammerspoon/init.lua" && test -e "$HOME/.hammerspoon/init.lua"'
  # shellcheck disable=SC2016
  check "skhdrc symlink resolves" \
    bash -c 'test -L "$HOME/.config/skhd/skhdrc" && test -e "$HOME/.config/skhd/skhdrc"'
  check "skhd LaunchAgent loaded" \
    bash -c "launchctl print gui/\$(id -u)/com.koekeishiya.skhd"
fi

# ── Dracula Pro theming — Waves A, B, C ───────────────────────────────────
if [[ -f "$REPO_ROOT/scripts/test-plan-theming.sh" ]]; then
  echo ""
  echo "─── Dracula Pro theming ─────────────────────────────────────"
  if bash "$REPO_ROOT/scripts/test-plan-theming.sh"; then
    ok "theming verify passed"
  else
    nok "theming verify failed"
  fi
fi

# ── 5. Manual steps reminder ───────────────────────────────────────────────
echo ""
echo "${YELLOW}── Remaining manual steps ──${RESET}"
echo "  1. Neovim: open nvim and let LSP servers install via Mason"
echo "  2. OpenCode: run 'opencode auth login' for GitHub Copilot"
echo "  3. GCP: run 'gcloud auth login' and 'gcloud auth application-default login'"
echo "  4. Switch shell: chsh -s \$(brew --prefix)/bin/bash  (macOS)"
echo ""

# ── Summary ─────────────────────────────────────────────────────────────────
total=$((pass + fail))
echo "─────────────────────────────────────────"
printf "Results: %d/%d passed" "$pass" "$total"
if [[ "$fail" -gt 0 ]]; then
  printf " (${RED}%d failed${RESET})" "$fail"
fi
echo ""

exit "$( (( fail > 0 )) && echo 1 || echo 0 )"
