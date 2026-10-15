#!/usr/bin/env bash
set -euo pipefail

for cmd in fzf jq; do
  command -v "$cmd" >/dev/null 2>&1 || { echo "$cmd is required but not found" >&2; exit 1; }
done

HERDR="${HERDR_BIN_PATH:-herdr}"

STATE_BASE="${HERDR_PLUGIN_STATE_DIR:-/tmp/herdr-simple-switcher}"

workspace_json=$("$HERDR" workspace list)
current_ws=$(echo "$workspace_json" | jq -r '.result.workspaces[] | select(.focused == true) | .workspace_id')
current_ws_label=$(echo "$workspace_json" | jq -r '.result.workspaces[] | select(.focused == true) | .label')

state_file="$STATE_BASE/prev-tab/$current_ws"

tabs_json=$("$HERDR" tab list --workspace "$current_ws")
current_tab=$(echo "$tabs_json" | jq -r '.result.tabs[] | select(.focused == true) | .tab_id')

prev_tab=""
if [[ -f "$state_file" ]]; then
  prev_tab=$(cat "$state_file")
fi

selected=$(echo "$tabs_json" | \
  jq -r --arg prev "$prev_tab" '
    .result.tabs as $tabs |
    (($tabs | map(select(.tab_id == $prev))) + ($tabs | map(select(.tab_id != $prev))))[] |
    (if .focused then "* " else "  " end) +
    (.number | tostring) + ": " + .label + "\t" + .tab_id' | \
  fzf --delimiter=$'\t' --with-nth=1 \
      --prompt="Tab > " \
      --header="workspace: ${current_ws_label}" \
      --reverse --no-multi --exit-0 || true)

if [[ -n "$selected" ]]; then
  tab_id=$(echo "$selected" | cut -f2)
  "$HERDR" tab focus "$tab_id" >/dev/null
  if [[ -n "$current_tab" && "$tab_id" != "$current_tab" ]]; then
    mkdir -p "$(dirname "$state_file")"
    printf '%s\n' "$current_tab" > "$state_file"
  fi
fi
