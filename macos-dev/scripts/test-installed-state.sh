#!/usr/bin/env bash
# test-installed-state.sh — assert what install-wsl.sh left in $HOME.
#
# Usage: bash scripts/test-installed-state.sh wsl|native
#
# The platform is passed in, not detected, so the installer's own WSL detection
# is what is under test. Intent: one set of dotfiles for a WSL2 host and a
# native Ubuntu host; host-up owns the WSL mise config; WSL GUI variables must
# not reach native Linux.

set -uo pipefail

platform="${1:-}"
if [[ "$platform" != wsl && "$platform" != native ]]; then
  echo "usage: $0 wsl|native" >&2
  exit 2
fi

DOTFILES="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
fail=0
check() {
  local name="$1"
  shift
  if "$@" >/dev/null 2>&1; then
    printf '  ok    %s\n' "$name"
  else
    printf '  FAIL  %s\n' "$name"
    fail=1
  fi
}
# shellcheck disable=SC2329  # invoked through check
linked() { [[ "$(readlink "$HOME/$2")" == "$DOTFILES/$1" ]]; }
# shellcheck disable=SC2329  # invoked through check
absent() { [[ ! -e "$HOME/$1" && ! -L "$HOME/$1" ]]; }

check "bash_profile linked"   linked bash/.bash_profile   .bash_profile
check "bashrc linked"         linked bash/.bashrc         .bashrc
check "gitconfig linked"      linked git/.gitconfig       .gitconfig
check "gitignore linked"      linked git/.gitignore_global .gitignore_global
check "kitty linked"          linked kitty/kitty.conf     .config/kitty/kitty.conf
check "opencode linked"       linked opencode/opencode.jsonc .config/opencode/opencode.jsonc
check "opencode tui linked"   linked opencode/tui.jsonc   .config/opencode/tui.jsonc
check "nvim linked"           linked nvim                 .config/nvim
check "mise config not set by setup" absent .config/mise/config.toml

if [[ "$platform" == wsl ]]; then
  check "WSL GUI variables linked" linked environment.d/wsl-gui.conf .config/environment.d/wsl-gui.conf
else
  check "no WSL GUI variables on native Linux" absent .config/environment.d/wsl-gui.conf
fi

# A non-interactive login shell, as `ssh host command` style tooling starts it.
mkdir -p "$HOME/.local/bin"
# shellcheck disable=SC2016  # expanded by the inner shell
login_path="$(env -i HOME="$HOME" PATH=/usr/bin:/bin bash -lc 'printf %s ":$PATH:"')"
check "non-interactive shell finds ~/.local/bin" grep -qF ":$HOME/.local/bin:" <<<"$login_path"

check "git rerere enabled" test "$(git config --global --includes --get rerere.enabled)" = true
repo="$(mktemp -d)"
git init -q "$repo"
check "git ignores Claude local settings" git -C "$repo" check-ignore -q .claude/settings.local.json
rm -rf "$repo"

exit "$fail"
