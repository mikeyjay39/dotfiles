#!/usr/bin/env bash
# Fuzzy-find an open window with wofi, then focus it.
# Focus also switches to the workspace and monitor of the window.
set -euo pipefail

clients_json=$(hyprctl clients -j)

# A window with no workspace (workspace id -1) is not mapped yet. Skip it.
lines=$(jq -r '
  .[]
  | select(.workspace.id != -1)
  | "\(.workspace.name)  \(.class)  \(.title)"
' <<<"$clients_json")

if [[ -z "$lines" ]]; then
  exit 0
fi

# wofi exits with a non-zero code when the user cancels. Treat that as "no selection".
selection=$(wofi --dmenu --insensitive --prompt "Window" <<<"$lines" || true)

if [[ -z "$selection" ]]; then
  exit 0
fi

# Windows with the same workspace, class, and title are the same to the user. Take the first.
address=$(jq -r --arg selection "$selection" '
  [.[] | select("\(.workspace.name)  \(.class)  \(.title)" == $selection) | .address][0] // empty
' <<<"$clients_json")

if [[ -z "$address" ]]; then
  echo "No window matches the selection: $selection" >&2
  exit 1
fi

hyprctl dispatch "hl.dsp.focus({ window = \"address:${address}\" })"
