#!/usr/bin/env bash
# List all Hyprland keybinds in wofi, like tmux list-keys. Type to filter.
set -euo pipefail

binds_json=$(hyprctl binds -j)

lines=$(jq -r '
  def pad($width): . + " " * ([$width - length, 1] | max);
  # Hyprland reports the modifiers as a bit mask.
  def modifiers:
    . as $mask
    | [[64, "SUPER"], [4, "CTRL"], [8, "ALT"], [1, "SHIFT"]]
    | map(select(($mask / .[0] | floor) % 2 == 1) | .[1]);

  sort_by(.submap == "")
  | .[]
  | (if .submap == "" then "main" else .submap end) as $table
  | ((.modmask | modifiers) + [if .catch_all then "any key" else .key end] | join(" + ")) as $keys
  | (if .description == "" then "(no description)" else .description end) as $description
  | ($table | pad(8)) + ($keys | pad(28)) + $description
' <<<"$binds_json")

# The list is read-only, so ignore the selection. wofi exits with a non-zero code on Esc.
wofi --dmenu --insensitive --prompt "Keybinds" --width 900 --lines 20 <<<"$lines" >/dev/null || true
