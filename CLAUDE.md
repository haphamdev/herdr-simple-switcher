# CLAUDE.md

This file provides guidance to Claude Code (claude.ai/code) when working with code in this repository.

The full repository guide (architecture, conventions, commands, QA) lives in AGENTS.md and is imported here:

@AGENTS.md

## Additions / corrections to AGENTS.md

### "Previous item" pinning (scripts are not stateless)

`switch-workspace.sh`, `switch-tab.sh`, and `open-project.sh` remember the item you were on *before* your last switch and pin it to the **top** of the fzf list, so `<key>` + `Enter` toggles back to it (like `cd -`). Each follows the same pattern:

1. Before fzf, capture the current item (focused workspace ID / focused tab ID / focused workspace **label** for projects) and read the previous one from a state file.
2. In the formatter, reorder so the previous item comes first: jq `(map(select(.id == $prev))) + (map(select(.id != $prev)))` for workspaces/tabs; an `awk` pass on the bare project name for `open-project.sh`.
3. After a successful focus, and only if the selection differs from the current item, write the *current* item to the state file.

State layout under `STATE_BASE="${HERDR_PLUGIN_STATE_DIR:-/tmp/herdr-simple-switcher}"`:

- `prev-workspace` — a workspace ID
- `prev-tab/<workspace_id>` — a tab ID, one file per workspace
- `prev-project` — a project name (matched against workspace labels / repo dir names)

`switch-agent.sh` has no such state. When adding a new switcher, copy this pattern so it stays consistent.

### Manual testing tips

- `herdr` must be reachable; scripts read focus state from `herdr workspace list` / `herdr tab list`, so run them inside a live Herdr session.
- Set `HERDR_PLUGIN_STATE_DIR` to a scratch dir when smoke-testing to avoid clobbering the real "previous" state.
