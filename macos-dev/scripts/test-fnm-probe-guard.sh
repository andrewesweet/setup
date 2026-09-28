#!/usr/bin/env bash
# test-fnm-probe-guard.sh — regression test for the no-mistakes daemon
# login-shell PATH probe guard in bash/.bashrc.
#
# Background: the daemon re-resolves its agent PATH at every startup from
# `bash -l -i -c`, and a bare `eval "$(fnm env --shell bash)"` mints a fresh
# /run/user/.../fnm_multishells/<pid>_<ts> dir that dies with the probe
# shell. The guard in bash/.bashrc must make command-string shells resolve
# node through fnm's stable default alias instead, while ordinary
# interactive terminals keep the per-shell multishell behaviour.
#
# Usage: bash test-fnm-probe-guard.sh
# Exit 0 when both seams hold, 1 otherwise.

set -uo pipefail

SCRIPT_DIR="$(cd -P "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
DOTFILES="$(cd -P "$SCRIPT_DIR/.." && pwd)"

pass=0; fail=0
ok() { printf '  ok   %s\n' "$1"; pass=$((pass+1)); }
bad() { printf '  FAIL %s\n' "$1"; fail=$((fail+1)); }

# ── Sandbox HOME ─────────────────────────────────────────────────────────────
# .bashrc/.bash_profile are symlinks to the tracked files under test;
# .local/share/fnm is the real fnm install so `fnm env` and the default
# alias bin behave exactly as on a live machine.
SANDBOX="$(mktemp -d)"
trap 'rm -rf "$SANDBOX"' EXIT
mkdir -p "$SANDBOX/.local/share"
ln -s "$DOTFILES/bash/.bashrc" "$SANDBOX/.bashrc"
ln -s "$DOTFILES/bash/.bash_profile" "$SANDBOX/.bash_profile"
ln -s "$HOME/.local/share/fnm" "$SANDBOX/.local/share/fnm"

# Minimal probe environment: no inherited multishell entries, no agent PATH.
# NOTE: /usr/bin:/bin ships a system node, so resolvability alone cannot prove
# the guard works — assertions below pin node to fnm's stable default alias.
probe_env() { env -i HOME="$SANDBOX" PATH=/usr/bin:/bin TERM=dumb "$@"; }
ALIAS_NODE="$SANDBOX/.local/share/fnm/aliases/default/bin/node"

echo "== seam 1: probe shell (bash -l -i -c) =="
PROBE_PATH="$(probe_env bash -l -i -c 'echo $PATH')"
if [[ "$PROBE_PATH" == *fnm_multishells* ]]; then
  printf '  FAIL probe PATH mints a multishell dir\n'; fail=$((fail+1))
else
  printf '  ok   probe PATH has no multishell entry\n'; pass=$((pass+1))
fi
if [[ "$PROBE_PATH" == *aliases/default/bin* ]]; then ok "probe PATH carries the stable default alias bin"; else bad "probe PATH carries the stable default alias bin"; fi
NODE_BIN="$(probe_env bash -l -i -c 'command -v node' 2>/dev/null | tail -1)"
NPM_BIN="$(probe_env bash -l -i -c 'command -v npm' 2>/dev/null | tail -1)"
[[ "$NODE_BIN" == "$ALIAS_NODE" ]] && ok "probe node resolves via stable alias ($NODE_BIN)" || bad "probe node resolves via stable alias (got: ${NODE_BIN:-<unresolved>})"
[[ "$NPM_BIN" == "$SANDBOX/.local/share/fnm/aliases/default/bin/npm" ]] && ok "probe npm resolves via stable alias" || bad "probe npm resolves via stable alias (got: ${NPM_BIN:-<unresolved>})"

echo "== seam 2: interactive terminal (bash -l -i, stdin) =="
TTY_PATH="$(printf 'echo $PATH\n' | probe_env bash -l -i 2>/dev/null | grep -E '^/' | tail -1)"
if [[ "${TTY_PATH:-}" == *fnm_multishells* ]]; then
  printf '  ok   interactive shell keeps a multishell entry\n'; pass=$((pass+1))
else
  printf '  FAIL interactive shell lost its multishell entry\n'; fail=$((fail+1))
fi

echo "== result: $pass passed, $fail failed =="
[[ $fail -eq 0 ]]
