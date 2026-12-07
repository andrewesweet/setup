#!/usr/bin/env bash
# test-linux-installer.sh — what install-wsl.sh does to a Linux home that
# already has files other tools own.
#
# Intent: host-up owns ~/.config/mise/config.toml on Linux, so the installer
# and verify.sh leave it alone whether it is absent, a file or someone's link;
# the WSL GUI variables are installed on WSL only and a machine can override
# them.
#
# Downloads and package managers are stand-ins, so only the installer's own
# file handling runs. The full installs are CI's *-install jobs.
#
# Usage: bash scripts/test-linux-installer.sh   (Linux only)

set -uo pipefail

DOTFILES="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT

mkdir "$work/stand-ins"
for cmd in sudo curl gh bun uv starship mise bat; do
  printf '#!/bin/sh\nexit 0\n' > "$work/stand-ins/$cmd"
  chmod +x "$work/stand-ins/$cmd"
done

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

new_home() {
  home="$work/$1"
  # Present already, so the installer does not clone or download them.
  mkdir -p "$home/.tmux/plugins/tpm" "$home/.local/opt/nvim/bin" "$home/.config/mise"
  printf '#!/bin/sh\n' > "$home/.local/opt/nvim/bin/nvim"
  chmod +x "$home/.local/opt/nvim/bin/nvim"
}

# install <wsl|native>
# shellcheck disable=SC2317,SC2329  # invoked through check
install() {
  local wsl=()
  [[ "$1" == wsl ]] && wsl=(WSL_DISTRO_NAME=Ubuntu-24.04)
  env -i HOME="$home" PATH="$work/stand-ins:/usr/bin:/bin" SKIP_DRACULA_PRO=1 "${wsl[@]}" \
    bash "$DOTFILES/install-wsl.sh" </dev/null >"$home.log" 2>&1
}

# Type, link target and content of the mise config, so any change shows.
mise_state() {
  local f="$home/.config/mise/config.toml"
  if [[ -L "$f" ]]; then
    printf 'link %s %s' "$(readlink "$f")" "$(cat "$f")"
  elif [[ -f "$f" ]]; then
    printf 'file %s %s' "$(stat -c '%i %a' "$f")" "$(cat "$f")"
  else
    printf 'absent'
  fi
}

# verifier_says <ok|NOK> — the verdict verify.sh prints for the mise rule. Its
# other checks fail in this home, so its exit status says nothing here.
# shellcheck disable=SC2317,SC2329  # invoked through check
verifier_says() {
  local out
  out="$(env -i HOME="$home" PATH="/usr/bin:/bin" bash "$DOTFILES/scripts/verify.sh" 2>/dev/null)"
  grep -qE "$1.*mise config not linked by setup" <<<"$out"
}

for case in absent file foreign-link; do
  new_home "$case"
  case "$case" in
    file) printf '[tools]\nnode = "22"\n' > "$home/.config/mise/config.toml" ;;
    foreign-link)
      printf '[tools]\nnode = "22"\n' > "$work/host-up-mise.toml"
      ln -s "$work/host-up-mise.toml" "$home/.config/mise/config.toml" ;;
  esac
  before="$(mise_state)"
  check "mise $case: installer succeeds" install native
  check "mise $case: left exactly as it was" test "$(mise_state)" = "$before"
  check "mise $case: verify.sh accepts it" verifier_says ok
  check "native Linux: no WSL GUI variables ($case)" \
    test ! -e "$home/.config/environment.d/wsl-gui.conf"
done

new_home linked-by-setup
ln -s "$DOTFILES/mise/config.toml" "$home/.config/mise/config.toml"
check "verify.sh rejects a mise config linked into setup" verifier_says NOK

# What systemd's user manager hands to its services.
generator=/usr/lib/systemd/user-environment-generators/30-systemd-environment-d-generator
gui_env() { env -i HOME="$home" XDG_CONFIG_HOME="$home/.config" "$generator"; }
new_home wsl
check "WSL: installer succeeds" install wsl
check "WSL: user services get the D3D12 driver" grep -qx 'GALLIUM_DRIVER=d3d12' <<<"$(gui_env)"
printf 'GALLIUM_DRIVER=llvmpipe\n' > "$home/.config/environment.d/zz-local.conf"
check "WSL: a local file overrides it" grep -qx 'GALLIUM_DRIVER=llvmpipe' <<<"$(gui_env)"

exit "$fail"
