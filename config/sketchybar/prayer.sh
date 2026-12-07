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

PRAYER_LABELS=(fajr:Fajr dhuhr:Dhuhr asr:Asr maghrib:Maghrib isha:Isha)

# Prints minutes $1 as the Hammerspoon menu's countdown, such as "(-01:05)".
countdown() {
	printf '(-%02d:%02d)' $(($1 / 60)) $(($1 % 60))
}

# Prints how far minute $1 is between Fajr and Isha, as a percentage, from
# get-prayer's JSON.
day_progress() {
	jq -r --argjson now "$1" '
		def minutes: split(":") | (.[0] | tonumber) * 60 + (.[1] | tonumber);
		(.timings.fajr | minutes) as $from | (.timings.isha | minutes) as $to
		| (($now - $from) * 100 / ($to - $from)) | floor | [., 0] | max | [., 100] | min'
}

now_minutes() {
	echo $((10#$(date +%H) * 60 + 10#$(date +%M)))
}

# The Hammerspoon prayer menu's rows: location and mosque, the Hijri date,
# the five prayers with the next one marked, and the source.
fill_popup() {
	local json now next_key left place mosque day month year spec key label time
	json="$("$TMUX_SCRIPTS/get-prayer" --json 2>/dev/null)"
	now="$(now_minutes)"
	IFS=$'\t' read -r next_key _ left < <(next_prayer "$now" <<<"$json" 2>/dev/null)
	place="$(jq -r '[.locality, .countryCode] | map(select(. != null and . != "")) | join(", ")' "${TMPDIR:-/tmp}/.location.json" 2>/dev/null)"
	mosque="$(jq -r '.mosque.label // .mosque.name // empty' <<<"$json" 2>/dev/null)"

	popup_clear
	popup_title title PRAYER "${place}${place:+${mosque:+ · }}$(isolate "$mosque")"
	IFS=$'\t' read -r day month year < <(hijri_date)
	[[ -z "$day" ]] || popup_key hijri Hijri $'\t'"$(isolate "$day ${HIJRI_MONTHS_AR[month]} ${year}هـ")"
	# The day from Fajr to Isha, with a red mark at the current time.
	popup_add slider day "$(popup_inner)"
	POPUP_ARGS+=(icon.drawing=off label.drawing=off slider.percentage="$(day_progress "$now" <<<"$json" 2>/dev/null || echo 0)"
		slider.background.drawing=on slider.background.color="$COLOR_LINE" slider.background.height=4 slider.background.corner_radius=2
		slider.highlight_color="$COLOR_DIM" slider.knob.drawing=on slider.knob="┃" slider.knob.font="$TEXT_FONT" slider.knob.color="$COLOR_RED")
	for spec in "${PRAYER_LABELS[@]}"; do
		key="${spec%%:*}" label="${spec#*:}"
		time="$(jq -r --arg k "$key" '.timings[$k] // empty' <<<"$json" 2>/dev/null)"
		[[ -n "$time" ]] || continue
		if [[ "$key" == "$next_key" ]]; then
			if ((left <= PRAYER_WARNING_MINUTES)); then
				popup_info "$key" "✓ $label" "$time $(countdown "$left")" "$(isolate "${PRAYER_ARABIC[$key]}")" "$COLOR_RED" "$COLOR_RED"
				POPUP_ARGS+=(icon.color="$COLOR_RED" background.color="$COLOR_SELECTED")
			else
				popup_info "$key" "✓ $label" "$time $(countdown "$left")" "$(isolate "${PRAYER_ARABIC[$key]}")" "$COLOR_FG" "$COLOR_FG"
				POPUP_ARGS+=(icon.color="$COLOR_FG")
			fi
		else
			popup_info "$key" "$label" "$time" "$(isolate "${PRAYER_ARABIC[$key]}")" "$COLOR_MUTED"
		fi
	done
	popup_line line1
	popup_key source Source "$(jq -r '.source // empty' <<<"$json" 2>/dev/null)"
	POPUP_ARGS+=(label.color="$COLOR_MUTED")
	popup_row refresh $'\U000F0453' "Refresh" "NAME=$NAME '${BASH_SOURCE[0]}'"
	popup_send
}

update_item() {
	local key time left now
	now="$(now_minutes)"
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
	sketchybar --set "$NAME" drawing=on label="$(isolate "${PRAYER_ARABIC[$key]}") $time" \
		icon.color="$color" label.color="$color" background.color="$pill"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	popup_event || update_item
fi
