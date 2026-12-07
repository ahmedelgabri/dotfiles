#!/usr/bin/env bash
# SketchyBar sets $NAME to the item that triggered this script.

# shellcheck source=SCRIPTDIR/segments.sh
source "$(dirname "$0")/segments.sh"

IFS=$'\t' read -r color text < <(run_segment "$NAME")

if [[ -n "$text" ]]; then
	sketchybar --set "$NAME" drawing=on label="$text" label.color="0xff$(palette_hex "$color")"
else
	sketchybar --set "$NAME" drawing=off
fi
