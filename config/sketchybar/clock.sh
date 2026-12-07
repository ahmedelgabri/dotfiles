#!/usr/bin/env bash
# The date is the icon and the time is the label, so each has its own colour.

sketchybar --set "$NAME" icon="$(date '+%a %d %b')" label="$(date '+%H:%M')"
