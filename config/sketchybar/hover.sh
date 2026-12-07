#!/usr/bin/env bash
# Shows a background under the popup row under the pointer, like a menu.

# shellcheck source=SCRIPTDIR/segments.sh
source "$(dirname "$0")/segments.sh"

case "$SENDER" in
mouse.entered) sketchybar --set "$NAME" background.color="$COLOR_HOVER" ;;
mouse.exited) sketchybar --set "$NAME" background.color=0x00000000 ;;
esac
