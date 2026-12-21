#!/usr/bin/env bash
# Ask for a name with wofi, then rename the active workspace.
# This copies the tmux "prefix $" prompt (rename-session).
set -euo pipefail

# Read the workspace before wofi opens, so the target cannot change.
workspace_json=$(hyprctl activeworkspace -j)
id=$(jq -r '.id' <<<"$workspace_json")
current_name=$(jq -r '.name' <<<"$workspace_json")

# The wofi --prompt text does not show with the wofi style in this repo. Show the
# instructions as a list line instead. Typed text that matches no line is returned as typed.
instructions="Rename workspace \"${current_name}\": type a name, then Enter. Esc cancels."

# wofi exits with a non-zero code when the user cancels. Treat that as "no answer".
answer=$(wofi --dmenu --lines 2 --width 800 <<<"$instructions" || true)

# Enter with no typed text selects the instruction line. Treat that as "no answer".
if [[ -z "$answer" || "$answer" == "$instructions" ]]; then
  exit 0
fi

# The name goes into a Lua string. Escape backslashes first, then quotes.
name=${answer//\\/\\\\}
name=${name//\"/\\\"}

hyprctl dispatch "hl.dsp.workspace.rename({ workspace = ${id}, name = \"${name}\" })"
