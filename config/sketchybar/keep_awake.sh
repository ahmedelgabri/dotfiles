#!/usr/bin/env bash
# The cup: a click turns keep-awake on or off. Hammerspoon holds the
# assertion (config/.hammerspoon/keep_awake.lua); the bar only asks it.

# shellcheck source=SCRIPTDIR/segments.sh
source "$(dirname "${BASH_SOURCE[0]}")/segments.sh"

# Prints "true" or "false", or nothing when Hammerspoon does not answer.
keep_awake() {
	hs -q -t 2 -c "require('keep_awake').$1()" 2>/dev/null
}

if [[ "${SENDER-}" == mouse.clicked ]]; then
	state="$(keep_awake toggle)"
else
	state="$(keep_awake isOn)"
fi
if [[ "$state" == true ]]; then
	sketchybar --set "$NAME" icon.color="$COLOR_YELLOW"
else
	sketchybar --set "$NAME" icon.color="$COLOR_FAINT"
fi
