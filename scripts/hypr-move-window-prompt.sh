#!/usr/bin/env bash
# Ask for a workspace number with wofi, then move the active window there.
# This copies the tmux "prefix ." prompt (move-window).
set -euo pipefail

# Read the address before wofi opens, so the target window cannot change.
address=$(hyprctl activewindow -j | jq -r '.address // empty')

if [[ -z "$address" ]]; then
  exit 0
fi

# The wofi --prompt text does not show with the wofi style in this repo. Show the
# instructions as a list line instead. Typed text that matches no line is returned as typed.
instructions="Move to workspace: type a number, then Enter. Esc cancels."

# wofi exits with a non-zero code when the user cancels. Treat that as "no answer".
answer=$(wofi --dmenu --lines 2 --width 800 <<<"$instructions" || true)

# Enter with no typed text selects the instruction line. Treat that as "no answer".
if [[ -z "$answer" || "$answer" == "$instructions" ]]; then
  exit 0
fi

if [[ ! "$answer" =~ ^[1-9][0-9]*$ ]]; then
  notify-send "Move window" "Not a workspace number: ${answer}"
  exit 1
fi

# follow = true keeps focus on the moved window, like tmux move-window.
hyprctl dispatch "hl.dsp.window.move({ window = \"address:${address}\", workspace = ${answer}, follow = true })"
