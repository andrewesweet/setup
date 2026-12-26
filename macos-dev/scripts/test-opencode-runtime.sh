#!/usr/bin/env bash
# test-opencode-runtime.sh — what an installed OpenCode does with these files.
#
# Usage: bash scripts/test-opencode-runtime.sh [path/to/opencode]
#
# Intent: OpenAI models are not used through OpenCode on either runtime family
# (1.x from the installers, 2.x on the managed hosts), and the personal
# overrides scaffold is read by the runtime. Runs in a throwaway HOME with a
# fake OpenAI key and an unreachable OpenAI address, so no sign-in or request
# to OpenAI is involved.

set -uo pipefail

DOTFILES="$(cd -P "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
opencode="${1:-$(command -v opencode)}"
if [[ -z "$opencode" || ! -x "$opencode" ]]; then
  echo "ERROR: no opencode binary" >&2
  exit 2
fi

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

home="$(mktemp -d)" || exit 2
trap 'rm -rf "$home"' EXIT
mkdir -p "$home/.config/opencode" "$home/work"
cp "$DOTFILES/opencode/opencode.jsonc" "$home/.config/opencode/"
# shellcheck source=lib/opencode-local-scaffold.sh disable=SC1091
source "$DOTFILES/scripts/lib/opencode-local-scaffold.sh"
HOME="$home" scaffold_context7_key >/dev/null
oc() {
  (cd "$home/work" && env -i HOME="$home" PATH="$(dirname "$opencode"):$PATH" \
    OPENAI_API_KEY=not-a-key OPENAI_BASE_URL=http://127.0.0.1:9 \
    "$@" </dev/null 2>&1)
}

version="$(oc "$opencode" --version | grep -oE '[0-9]+\.[0-9]+\.[0-9]+' | head -1)"
echo "OpenCode $version"
# 2.x would otherwise attach to the user's background service.
private=()
[[ "$version" == 1.* ]] || private=(--standalone)

models="$(oc timeout 120 "$opencode" models "${private[@]}")"
models_status=$?
# Without a real list, no OpenAI model in it would prove nothing.
check "model list command succeeds" test "$models_status" -eq 0
check "model list has a provider/model row" \
  grep -qE '^[a-z0-9][a-z0-9._-]*/[A-Za-z0-9._:/-]+$' <<<"$models"
# shellcheck disable=SC2016  # expanded by the inner shell
check "no OpenAI model is listed" bash -c '! grep -q "^openai/" <<<"$1"' _ "$models"

selection="$(oc timeout 60 "$opencode" run "${private[@]}" --print-logs -m openai/gpt-5.2 hello)"
check "selecting an OpenAI model is rejected" \
  grep -qE '(Model not found|Model unavailable): openai/gpt-5\.2' <<<"$selection"

if [[ "$version" == 1.* ]]; then
  HOME="$home" scaffold_opencode_local >/dev/null
  resolved="$(oc env OPENCODE_CONFIG="$home/.config/opencode-local/opencode.jsonc" \
    OPENCODE_CONFIG_DIR="$home/.config/opencode-local" \
    timeout 60 "$opencode" debug config --pure)"
  check "runtime reads the scaffold's OpenTelemetry flag and MLflow plugin" python3 -c '
import json, sys
c = json.loads(sys.argv[1][sys.argv[1].index("{"):])
sys.exit(0 if c.get("experimental", {}).get("openTelemetry") is True
         and "@mlflow/opencode" in c.get("plugin", []) else 1)' "$resolved"
else
  echo "  skip  scaffold fields: 2.x has no resolved view of them"
fi

exit "$fail"
