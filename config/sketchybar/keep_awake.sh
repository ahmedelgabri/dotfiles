#!/usr/bin/env bash
# Keeps the Mac awake with a `caffeinate` that the bar owns. A left click
# turns it on until turned off, or off; a right click opens the popup with
# durations and the apps that keep the Mac awake.

# shellcheck source=SCRIPTDIR/segments.sh
source "$(dirname "${BASH_SOURCE[0]}")/segments.sh"

# Holds "<pid> <end as Unix time, or 0> <minutes, or 0>" while the bar's
# caffeinate runs.
KEEP_AWAKE_STATE="${TMPDIR:-/tmp}/sketchybar-keep-awake"
KEEP_AWAKE_ICON=$'\U000F0176'

# Prints the state line if the bar's caffeinate still runs. The process
# name check keeps a reused pid from counting.
keep_awake_state() {
	local pid end minutes
	read -r pid end minutes 2>/dev/null <"$KEEP_AWAKE_STATE" || return 1
	[[ "$(ps -p "$pid" -o comm= 2>/dev/null)" == *caffeinate ]] || return 1
	echo "$pid $end $minutes"
}

keep_awake_stop() {
	local pid
	read -r pid _ < <(keep_awake_state) && kill "$pid" 2>/dev/null
	rm -f "$KEEP_AWAKE_STATE"
}

# Keeps the display and the system awake for $1 minutes, or until turned
# off for 0.
keep_awake_start() {
	local args=(-di) end=0
	keep_awake_stop
	if (($1 > 0)); then
		args+=(-t $(($1 * 60)))
		end=$(($(date +%s) + $1 * 60))
	fi
	caffeinate "${args[@]}" >/dev/null 2>&1 &
	echo "$! $end $1" >"$KEEP_AWAKE_STATE"
	disown
}

# Reads `pmset -g assertions` and prints the processes that keep the Mac
# or its display awake as "<name>\t<seconds held>", longest first. powerd
# always holds one while the display is on, so it is left out.
held_by() {
	awk '/^ *pid [0-9]+\(/ && / Prevent[A-Za-z]*Sleep / {
		match($0, /\([^)]*\)/)
		name = substr($0, RSTART + 1, RLENGTH - 2)
		if (name == "powerd") next
		for (i = 1; i <= NF; i++) if ($i ~ /^[0-9]+:[0-9][0-9]:[0-9][0-9]$/) {
			split($i, t, ":")
			s = t[1] * 3600 + t[2] * 60 + t[3]
		}
		if (!(name in held) || s > held[name]) held[name] = s
	}
	END { for (n in held) printf "%s\t%d\n", n, held[n] }' | sort -t $'\t' -k2,2nr
}

update_item() {
	local end
	if read -r _ end _ < <(keep_awake_state); then
		if ((end > 0)); then
			sketchybar --set "$NAME" icon.color="$COLOR_YELLOW" label.drawing=on \
				label="$(short_duration $((end - $(date +%s))))"
		else
			sketchybar --set "$NAME" icon.color="$COLOR_YELLOW" label.drawing=off
		fi
	else
		sketchybar --set "$NAME" icon.color="$COLOR_FAINT" label.drawing=off
	fi
}

fill_popup() {
	local me="${BASH_SOURCE[0]}" end=0 minutes=-1 status=off spec name seconds
	local -i row=0
	if read -r _ end minutes < <(keep_awake_state); then
		status=on
		((end > 0)) && status+=" · $(short_duration $((end - $(date +%s))))"
	fi
	popup_clear
	popup_title title "KEEP AWAKE" "$status"
	for spec in "30:30 minutes" "60:1 hour" "120:2 hours" "0:Until turned off"; do
		popup_row "for.${spec%%:*}" "$([[ "${spec%%:*}" == "$minutes" ]] && echo ✓)" "${spec#*:}" \
			"NAME=$NAME '$me' ${spec%%:*}"
	done
	if [[ "$status" != off ]]; then
		popup_row off "$KEEP_AWAKE_ICON" "Turn off" "NAME=$NAME '$me' off"
	fi
	popup_line line1
	popup_title held "HELD BY" ""
	while IFS=$'\t' read -r name seconds; do
		[[ -n "$name" ]] || continue
		row+=1
		popup_row "held.$row" "" "$(popup_columns "$POPUP_ROW_COLUMNS" "$name" "$(short_duration "$seconds")")"
		POPUP_ARGS+=(label.color="$COLOR_DIM")
	done < <(pmset -g assertions 2>/dev/null | held_by)
	((row > 0)) || { popup_row held.none "" "Nothing"; POPUP_ARGS+=(label.color="$COLOR_DIM"); }
	sketchybar "${POPUP_ARGS[@]}"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	case "${1-}" in
	off) keep_awake_stop ;;
	[0-9]*) keep_awake_start "$1" ;;
	*)
		if [[ "${SENDER-}" == mouse.clicked && "${BUTTON-}" != right ]]; then
			if keep_awake_state >/dev/null; then keep_awake_stop; else keep_awake_start 0; fi
		else
			popup_event && exit
		fi
		;;
	esac
	update_item
fi
