#!/usr/bin/env bash
set -euo pipefail

for cmd in fzf jq; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "$cmd is required but not found" >&2; exit 1; }
done

HERDR="${HERDR_BIN_PATH:-herdr}"

STATE_BASE="${HERDR_PLUGIN_STATE_DIR:-/tmp/herdr-simple-switcher}"
state_file="$STATE_BASE/prev-workspace"

workspace_json=$("$HERDR" workspace list)
current_ws=$(echo "$workspace_json" | jq -r '.result.workspaces[] | select(.focused == true) | .workspace_id')

prev_ws=""
if [[ -f "$state_file" ]]; then
  prev_ws=$(cat "$state_file")
fi

selected=$(echo "$workspace_json" | \
  jq -r --arg prev "$prev_ws" '
    .result.workspaces as $ws |
    (($ws | map(select(.workspace_id == $prev))) + ($ws | map(select(.workspace_id != $prev))))[] |
    (if .focused then "* " else "  " end) +
    (.number | tostring) + ": " + .label +
    " (" + (.tab_count | tostring) + " " + (if .tab_count == 1 then "tab" else "tabs" end) + ")" +
    "\t" + .workspace_id' | \
  fzf --delimiter=$'\t' --with-nth=1 \
      --prompt="Workspace > " \
      --reverse --no-multi --exit-0 || true)

if [[ -n "$selected" ]]; then
  workspace_id=$(echo "$selected" | cut -f2)
  "$HERDR" workspace focus "$workspace_id" >/dev/null
  if [[ -n "$current_ws" && "$workspace_id" != "$current_ws" ]]; then
    mkdir -p "$(dirname "$state_file")"
    printf '%s\n' "$current_ws" > "$state_file"
  fi
fi
