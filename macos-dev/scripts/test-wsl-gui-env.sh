#!/usr/bin/env bash
# test-wsl-gui-env.sh — does the environment on stdin carry the WSL GUI variables?
#
# Intent: on WSL2, systemd user services get every variable that makes GUI
# programs work under WSLg.
#
# Usage: <command that prints an environment> | bash scripts/test-wsl-gui-env.sh

set -uo pipefail

environment="$(cat)"
fail=0
for want in GALLIUM_DRIVER=d3d12 XDG_CURRENT_DESKTOP=GNOME LIBGL_DRI3_DISABLE=1 \
  EGL_LOG_LEVEL=fatal MESA_LOG_LEVEL=error; do
  if grep -qx "$want" <<<"$environment"; then
    printf '  ok    user services get %s\n' "$want"
  else
    printf '  FAIL  user services get %s\n' "$want"
    fail=1
  fi
done
exit "$fail"
