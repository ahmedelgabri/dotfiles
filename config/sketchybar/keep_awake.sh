#!/usr/bin/env bash
# Keeps the Mac awake with a `caffeinate` that the bar owns. A left click
# turns it on until turned off, or off; a right click opens the popup with
# durations and the apps that keep the Mac awake. Hammerspoon's menu
# (config/.hammerspoon/keep_awake.lua) runs this script too, so both show
# the same state.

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

# Prints "<minutes, 0 for until off, -1 when off>\t<status>", like
# "30\ton · 25m".
keep_awake_status() {
	local end minutes status=on
	if read -r _ end minutes < <(keep_awake_state); then
		((end > 0)) && status+=" · $(short_duration $((end - $(date +%s))))"
		printf '%s\t%s\n' "$minutes" "$status"
	else
		printf -- '-1\toff\n'
	fi
}

# Prints "<name>\t<time held>" per app that keeps the Mac awake.
held_rows() {
	local name seconds
	while IFS=$'\t' read -r name seconds; do
		[[ -n "$name" ]] || continue
		printf '%s\t%s\n' "$name" "$(short_duration "$seconds")"
	done < <(pmset -g assertions 2>/dev/null | held_by)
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
	local me="${BASH_SOURCE[0]}" minutes status spec label name held key
	local -i row=0
	IFS=$'\t' read -r minutes status < <(keep_awake_status)
	popup_clear
	popup_title title "KEEP AWAKE" "$status"
	[[ "$status" != off ]] && POPUP_ARGS+=(label.color="$COLOR_YELLOW")
	# A popup is all rows or all columns, so the durations are rows, not
	# the design's buttons.
	key=for
	for spec in "30:30m" "60:1h" "120:2h" "0:until off"; do
		label="${spec#*:}"
		[[ "${spec%%:*}" == "$minutes" ]] && label+=$'\t'"✓"
		popup_key "for.${spec%%:*}" "$key" "$label" "NAME=$NAME '$me' ${spec%%:*}"
		[[ "$label" == *✓ ]] && POPUP_ARGS+=(label.color="$COLOR_YELLOW")
		key=""
	done
	key="held by"
	while IFS=$'\t' read -r name held; do
		row+=1
		popup_info "held.$row" "$key" "$name" "$held"
		key=""
	done < <(held_rows)
	((row > 0)) || popup_info held.none "$key" nothing "" "$COLOR_DIM"
	if [[ "$status" != off ]]; then
		popup_key off "$KEEP_AWAKE_ICON" "Turn off" "NAME=$NAME '$me' off"
	fi
	popup_send
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	case "${1-}" in
	status) keep_awake_status; exit ;;
	held) held_rows; exit ;;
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
