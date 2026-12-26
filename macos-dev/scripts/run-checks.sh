#!/usr/bin/env bash
# run-checks.sh — every check that is safe to run on a developer's machine.
#
# Usage: bash macos-dev/scripts/run-checks.sh
#
# GitHub Actions is disabled for this repository, so this is the gate before a
# push (AGENTS.md). It never runs an installer against the real HOME: the
# workflow's install jobs do that, and need a disposable machine.

set -uo pipefail

cd "$(dirname "${BASH_SOURCE[0]}")/../.." || exit 2
logs="$(mktemp -d)" || exit 2
trap 'rm -rf "$logs"' EXIT

# Ubuntu's own python3 has PyYAML; a version manager's usually does not.
export PATH="/usr/bin:$PATH"

syntax() { find macos-dev -type f -name '*.sh' -print0 | xargs -0 -n1 bash -n; }
# SC2329 and SC2337 are newer than the ShellCheck these scripts were written against.
lint() { find macos-dev -type f -name '*.sh' -print0 | xargs -0 shellcheck -e SC2329,SC2337; }

failed=0
report() {
  local name="$1" status="$2"
  if [[ "$status" -eq 0 ]]; then
    echo "ok    $name"
  else
    echo "FAIL  $name"
    tail -n 30 "$logs/$name" | sed 's/^/      /'
    failed=1
  fi
}

lint >"$logs/shellcheck" 2>&1 &
lint_pid=$!

syntax >"$logs/syntax" 2>&1
report syntax $?
# One at a time: a busy machine turns some of these into random failures. They
# pipe into grep -q under pipefail, and OpenCode 2.x can list models before it
# has applied its policies.
for name in check-tool-manifest test-linux-installer test-plan{2,3,4,5,6-8,9,10,11,12,13,14-16} \
  test-plan-desktop-layer{1,2,3}; do
  bash "macos-dev/scripts/$name.sh" >"$logs/$name" 2>&1 </dev/null
  report "$name" $?
done
wait "$lint_pid"
report shellcheck $?
# host-up's opencode launcher only works in the real HOME, so test what it runs.
opencode="$HOME/.bun/install/global/node_modules/@opencode/cli/bin/opencode.exe"
[[ -x "$opencode" ]] || opencode="$(command -v opencode)"
if [[ -n "$opencode" ]]; then
  bash macos-dev/scripts/test-opencode-runtime.sh "$opencode" >"$logs/test-opencode-runtime" 2>&1 </dev/null
  report test-opencode-runtime $?
else
  echo "SKIP  test-opencode-runtime (no opencode found)"
fi
exit "$failed"
