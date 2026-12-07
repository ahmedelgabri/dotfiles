#!/usr/bin/env bash
# Shows the next prayer. Within $PRAYER_WARNING_MINUTES of it, the item turns
# into a red pill, like the red title of the Hammerspoon prayer menu.

# shellcheck source=SCRIPTDIR/segments.sh
source "$(dirname "${BASH_SOURCE[0]}")/segments.sh"

PRAYER_WARNING_MINUTES=30

declare -A PRAYER_ARABIC=(
	[fajr]=الفجر [dhuhr]=الظهر [asr]=العصر [maghrib]=المغرب [isha]=العشاء
)

# Reads get-prayer's JSON and prints "<key>\t<HH:MM>\t<minutes left>" for the
# next prayer after minute $1 of the day. After Isha that is Fajr, which uses
# today's time for tomorrow, as the Hammerspoon menu does.
next_prayer() {
	jq -r --argjson now "$1" '
		def minutes: split(":") | (.[0] | tonumber) * 60 + (.[1] | tonumber);
		.timings as $t
		| [["fajr", "dhuhr", "asr", "maghrib", "isha"][]
			| select($t[.]) | {key: ., time: $t[.], at: ($t[.] | minutes)}]
		| (map(select(.at > $now)) | first) // (first | .at += 1440)
		| [.key, .time, .at - $now] | @tsv'
}

main() {
	local key time left now
	now=$((10#$(date +%H) * 60 + 10#$(date +%M)))
	IFS=$'\t' read -r key time left < <("$TMUX_SCRIPTS/get-prayer" --json 2>/dev/null | next_prayer "$now" 2>/dev/null)
	if [[ -z "$key" ]]; then
		sketchybar --set "$NAME" drawing=off
		return
	fi

	# The pill only turns transparent, so the item keeps its width.
	local color="$COLOR_MUTED" pill=0x00000000
	if ((left <= PRAYER_WARNING_MINUTES)); then
		color="$COLOR_RED" pill="$COLOR_PILL_ALERT"
	fi
	# Without the isolate around the Arabic name, the whole label is
	# right-to-left and the time comes first.
	sketchybar --set "$NAME" drawing=on label=$'\u2066'"${PRAYER_ARABIC[$key]}"$'\u2069'" $time" \
		icon.color="$color" label.color="$color" background.color="$pill"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	main
fi
