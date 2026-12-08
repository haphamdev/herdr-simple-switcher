#!/usr/bin/env bash
set -euo pipefail

for cmd in fd fzf jq; do
  command -v "$cmd" >/dev/null 2>&1 || {
    echo "$cmd is required but not found" >&2
    exit 1
  }
done

HERDR="${HERDR_BIN_PATH:-herdr}"

STATE_BASE="${HERDR_PLUGIN_STATE_DIR:-/tmp/herdr-simple-switcher}"
state_file="$STATE_BASE/prev-project"

# Popups close when the command exits, so pause on error to keep the message
# readable before the popup vanishes.
die() {
  printf '%s\n\nPress Enter to close…' "$1" >&2
  read -r _ || true
  exit 1
}

# Resolve the projects root from the plugin config file (no env override, no default).
projects_root=""
if [[ -n "${HERDR_PLUGIN_CONFIG_DIR:-}" ]]; then
  config_file="$HERDR_PLUGIN_CONFIG_DIR/config.env"
  if [[ -f "$config_file" ]]; then
    # shellcheck source=/dev/null
    . "$config_file"
    projects_root="${PROJECTS_ROOT:-}"
  fi
fi

if [[ -z "$projects_root" ]]; then
  die "Open Project is not configured.

Set a projects root, then try again:
  echo 'PROJECTS_ROOT=\"\$HOME/projects\"' > \"${HERDR_PLUGIN_CONFIG_DIR:-<plugin config dir>}/config.env\""
fi

projects_root="${projects_root/#\~/$HOME}"

if [[ ! -d "$projects_root" ]]; then
  die "Projects root not found: $projects_root"
fi

# Identify the currently open project (focused workspace label) and the last one.
workspace_json=$("$HERDR" workspace list)
current_project=$(echo "$workspace_json" | jq -r '.result.workspaces[] | select(.focused == true) | .label')

prev_project=""
if [[ -f "$state_file" ]]; then
  prev_project=$(cat "$state_file")
fi

# List every git project as "<workspace>/<project>\t<abs-path>", pinning the last-opened project on top.
# Only <root>/<group>/<repo>/.git (depth 3) counts; fd never descends deeper.
selected=$(fd -H -t d --min-depth 3 --max-depth 3 '^\.git$' "$projects_root" \
  --exec sh -c 'p="$1"; ws="$(basename "$(dirname "$p")")"; printf "%s/%s\t%s\n" "$ws" "$(basename "$p")" "$p"' _ {//} |
  sort |
  awk -F'\t' -v prev="$prev_project" '{ name = $1; sub(/.*\//, "", name); if (prev != "" && name == prev) first = first $0 "\n"; else rest = rest $0 "\n" } END { printf "%s%s", first, rest }' |
  fzf --delimiter=$'\t' --with-nth=1 \
    --prompt="Project > " \
    --reverse --no-multi --exit-0 || true)

[[ -n "$selected" ]] || exit 0

project_path=$(printf '%s' "$selected" | cut -f2)
project_name=$(basename "$project_path")

# Reuse the workspace whose label matches the project, otherwise create one.
workspace_id=$(echo "$workspace_json" |
  jq -r --arg label "$project_name" \
    'first(.result.workspaces[] | select(.label == $label) | .workspace_id) // empty')

if [[ -n "$workspace_id" ]]; then
  "$HERDR" workspace focus "$workspace_id" >/dev/null
else
  created=$("$HERDR" workspace create --cwd "$project_path" \
    --label "$project_name" --no-focus)
  workspace_id=$(printf '%s' "$created" | jq -r '.result.workspace.workspace_id')
  tab_id=$(printf '%s' "$created" | jq -r '.result.tab.tab_id')
  "$HERDR" workspace focus "$workspace_id" >/dev/null
  "$HERDR" tab focus "$tab_id" >/dev/null
fi

if [[ -n "$current_project" && "$project_name" != "$current_project" ]]; then
  mkdir -p "$(dirname "$state_file")"
  printf '%s\n' "$current_project" > "$state_file"
fi
