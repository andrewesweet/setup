# shellcheck shell=bash
# scripts/lib/opencode-local-scaffold.sh
#
# Scaffold for the OpenCode personal overrides file
# ~/.config/opencode-local/opencode.jsonc (OPENCODE_CONFIG, see bash/.bashrc).
# Single source of truth shared by install-wsl.sh and install-macos.sh.
#
# Scaffold-if-absent: a personal overrides file with real content is never
# overwritten. The empty `{}` placeholder written by earlier installers holds
# no personal settings and is replaced by the current scaffold. OpenCode
# rewrites a loaded `{}` to `{ "$schema": "https://opencode.ai/config.json", }`
# on first launch; that form is the same placeholder and is replaced too.

# User-facing scaffold rules: README.md, Local overrides.
scaffold_opencode_local() {
  local file="$HOME/.config/opencode-local/opencode.jsonc"
  mkdir -p "${file%/*}"
  # Upgrade the placeholder in both forms it takes on previously-installed
  # hosts: the bare `{}` written by earlier installers, and the same file as
  # OpenCode rewrites it on first launch (schema key added, nothing else).
  # Any other content is personal and is never touched.
  if [[ -f "$file" ]]; then
    # shellcheck disable=SC2016  # literal key, expansion not wanted
    local schema_key='"$schema":"https://opencode.ai/config.json",'
    local stripped
    stripped="$(tr -d '[:space:]' <"$file")"
    stripped="${stripped//"$schema_key"/}"
    [[ "$stripped" == "{}" ]] || return 0
  fi
  cat >"$file" <<'JSONC'
{
  // OpenTelemetry spans are exported to the collector named by
  // $OTEL_EXPORTER_OTLP_ENDPOINT.
  "$schema": "https://opencode.ai/config.json",
  // MLflow experiment tracking; host-up supplies MLFLOW_TRACKING_URI and MLFLOW_EXPERIMENT_ID.
  "plugin": ["@mlflow/opencode"],
  "experimental": { "openTelemetry": true }
}
JSONC
  printf "  created  %s\n" "$file"
}

# opencode.jsonc reads the Context7 key from this file, and OpenCode 1.x rejects
# the whole configuration when it is missing. An empty file means "no key".
scaffold_context7_key() {
  local file="$HOME/.config/host-up/context7-api-key"
  [[ -e "$file" ]] && return 0
  mkdir -p "${file%/*}"
  (umask 077 && : >"$file")
  printf "  created  %s (empty: no Context7 key)\n" "$file"
}
