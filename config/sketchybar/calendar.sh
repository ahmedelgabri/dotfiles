#!/usr/bin/env bash
# Shows the next MyCal event, as MyCal's own menu bar item does. Its popup
# is an agenda for today and tomorrow, or a month view.

# shellcheck source=SCRIPTDIR/segments.sh
source "$(dirname "${BASH_SOURCE[0]}")/segments.sh"

CALENDAR_TITLE_LENGTH=24
CALENDAR_TODAY_ROWS=8
CALENDAR_TOMORROW_ROWS=5

# Prints $1 cut to $2 characters, with an ellipsis when it was longer.
shorten() {
	local LC_ALL=C.UTF-8
	if ((${#1} > $2)); then printf '%s…' "${1:0:$(($2 - 1))}"; else printf '%s' "$1"; fi
}

# Turns MyCal's "#rrggbb" into a SketchyBar colour.
event_color() {
	local hex="${1#\#}"
	[[ "$hex" =~ ^[0-9a-fA-F]{6}$ ]] && printf '0xff%s' "$hex" || printf '%s' "$COLOR_DIM"
}

# Reads `mycal events --json` and prints one row per event on day $1
# (YYYY-MM-DD), at time $2 (YYYY-MM-DDTHH:MM):
# "<state>\t<time>\t<color>\t<title>\t<link>\t<meeting>\t<end time>"
# where state is past, now or later, and time is "all day", the start, or
# "…" for an event that began on an earlier day. MyCal writes local times,
# so plain string comparison orders them.
agenda() {
	jq -r --arg day "$1" --arg now "$2" '
		.events[]
		| select(if .allDay then .start <= $day and .end > $day
			else .start[:10] <= $day and .end[:16] > ($day + "T00:00") end)
		| [(if .allDay then "later"
				elif .end[:16] <= $now then "past"
				elif .start[:16] <= $now then "now"
				else "later" end),
			(if .allDay then "all day" elif .start[:10] < $day then "…" else .start[11:16] end),
			.color // "", .title // "", .link // "", .meeting // "",
			(if .allDay or .end[:10] > $day then "" else .end[11:16] end)]
		| @tsv'
}

# The date arithmetic is in jq, because the bar's PATH has GNU date, and
# tests run it on Linux; noon UTC keeps summer time out of it.

# Prints date $1 (YYYY-MM-DD) moved by $2 days.
day_shift() {
	jq -nr --arg d "$1" --argjson n "$2" '"\($d)T12:00:00Z" | fromdate + $n * 86400 | strftime("%F")'
}

# Prints the ISO weekday of date $1, 1 for Monday to 7 for Sunday.
weekday() {
	jq -nr --arg d "$1" '"\($d)T12:00:00Z" | fromdate | strftime("%u")'
}

# Prints the last date of the month of date $1.
month_end() {
	local year=$((10#${1:0:4})) month=$((10#${1:5:2} + 1))
	((month <= 12)) || { year=$((year + 1)) month=1; }
	day_shift "$(printf '%04d-%02d-01' "$year" "$month")" -1
}

# Prints the minutes from HH:MM $1 to HH:MM $2.
minutes_between() {
	echo $(((10#${2:0:2} * 60 + 10#${2:3:2}) - (10#${1:0:2} * 60 + 10#${1:3:2})))
}

# Adds one agenda row per event of day $1 (today or tomorrow), at most $2.
add_day() {
	local which="$1" max="$2" day now events state time color title link meeting end
	local -i shown=0 done=0 total=0 detailed=0
	day="$(day_shift "$(date +%F)" "$([[ "$which" == today ]] && echo 0 || echo 1)")"
	now="$(date +%FT%H:%M)"
	events="$(mycal events --from "$day" --to "$day" --json 2>/dev/null | agenda "$day" "$now")"
	popup_title "$which" "$(tr '[:lower:]' '[:upper:]' <<<"$which")" ""
	while IFS=$'\t' read -r state time color title link meeting end; do
		[[ -n "$time" ]] || continue
		total+=1
		if [[ "$state" == past ]]; then
			done+=1
			continue
		fi
		((shown < max)) || continue
		shown+=1
		popup_row "$which.$total" "●" "$(printf '%-8s%s' "$time" "$(shorten "$title" $((POPUP_ROW_COLUMNS - 8)))")" "mycal open '$link'"
		POPUP_ARGS+=(icon.color="$(event_color "$color")")
		[[ "$which" == tomorrow ]] && POPUP_ARGS+=(label.color="$COLOR_DIM")
		# The first event that is on or next today gets its details and Join.
		if [[ "$which" == today && $detailed -eq 0 && "$time" != "all day" ]]; then
			detailed=1
			local detail
			if [[ "$state" == now ]]; then detail="now"; else detail="in $(minutes_between "${now:11:5}" "$time")m"; fi
			[[ -n "$end" ]] && detail+=" · until $end"
			popup_row "$which.$total.detail" "" "$(printf '%-8s%s' "" "$detail")"
			POPUP_ARGS+=(label.color="$COLOR_DIM")
			if [[ -n "$meeting" ]]; then
				popup_row "$which.$total.join" "" "$(printf '%-8s%s' "" "Join $OPEN_ICON")" "open '$meeting'"
			fi
		fi
	done <<<"$events"
	if ((done > 0)); then
		popup_row "$which.done" "" "$(printf '%-8s%s' "" "$done done")"
		POPUP_ARGS+=(label.color="$COLOR_DIM")
	fi
	if ((total - done - shown > 0)); then
		popup_row "$which.more" "" "$(printf '%-8s%s' "" "$((total - done - shown)) more in MyCal")"
		POPUP_ARGS+=(label.color="$COLOR_DIM")
	fi
	((total > 0)) || { popup_row "$which.none" "" "Nothing"; POPUP_ARGS+=(label.color="$COLOR_DIM"); }
}

# Prints the month grid of the month of $1 (YYYY-MM-DD) as text rows that
# start on Monday. Today ($3, or the real date), if it is in that month, is
# in brackets, and days in the list $2 (DD numbers, one per line) get a dot.
month_grid() {
	local first="${1:0:8}01" today="${3:-$(date +%F)}" lead days day cell row="" marks="$2"
	lead=$(($(weekday "$first") - 1))
	days="$(month_end "$first")"
	days="${days:8:2}"
	# Each day is four characters, with the number in the middle two, so the
	# brackets and the dot do not move it.
	echo " Mo  Tu  We  Th  Fr  Sa  Su"
	for ((day = 0; day < lead; day++)); do row+="    "; done
	for ((day = 1; day <= 10#$days; day++)); do
		if [[ "${1:0:8}$(printf %02d "$day")" == "$today" ]]; then
			cell="$(printf '[%2d]' "$day")"
		elif grep -qx "$(printf %02d "$day")" <<<"$marks"; then
			cell="$(printf ' %2d·' "$day")"
		else
			cell="$(printf ' %2d ' "$day")"
		fi
		row+="$cell"
		if (((lead + day) % 7 == 0)); then
			echo "${row%"${row##*[! ]}"}"
			row=""
		fi
	done
	[[ -z "$row" ]] || echo "${row%"${row##*[! ]}"}"
}

# Days of month $1 (YYYY-MM-DD) with a timed event, as DD numbers. All-day
# events are left out, because long ones would mark every day.
event_days() {
	local first="${1:0:8}01"
	mycal events --from "$first" --to "$(month_end "$first")" --json 2>/dev/null |
		jq -r --arg m "${1:0:7}" '.events[] | select(.allDay | not) | .start | select(startswith($m)) | .[8:10]' | sort -u
}

fill_popup() {
	local view="${1:-agenda}" me="${BASH_SOURCE[0]}" line i=0
	popup_clear
	if [[ "$view" == month ]]; then
		popup_title title "$(date '+%B %Y' | tr '[:lower:]' '[:upper:]')" "MyCal"
		while IFS= read -r line; do
			i=$((i + 1))
			popup_row "grid.$i" "" "$line"
			((i == 1)) && POPUP_ARGS+=(label.color="$COLOR_DIM")
		done < <(month_grid "$(date +%F)" "$(event_days "$(date +%F)")")
		popup_line line1
		popup_row agenda $'\U000F0EA3' "Agenda"
		POPUP_ARGS+=(click_script="NAME=$NAME '$me' agenda")
	else
		add_day today "$CALENDAR_TODAY_ROWS"
		popup_line line1
		add_day tomorrow "$CALENDAR_TOMORROW_ROWS"
		popup_line line2
		popup_row month $'\U000F00F0' "Month"
		POPUP_ARGS+=(click_script="NAME=$NAME '$me' month")
	fi
	popup_row open $'\U000F00ED' "MyCal $OPEN_ICON" "open -a MyCal"
	sketchybar "${POPUP_ARGS[@]}"
}

update_item() {
	local next title start color
	next="$(mycal next --json 2>/dev/null | jq -r '.next // empty | [.title, (if .allDay then "" else .start[11:16] end), .color // ""] | @tsv')"
	# Without a next event a calendar icon stays, so the popup can still open.
	if [[ -z "$next" ]]; then
		sketchybar --set "$NAME" icon=$'\U000F00ED' icon.font="$ICON_FONT" icon.color="$COLOR_DIM" icon.padding_right=8 label.drawing=off
		return
	fi
	IFS=$'\t' read -r title start color <<<"$next"
	sketchybar --set "$NAME" icon=● icon.font="$TEXT_FONT" icon.color="$(event_color "$color")" icon.padding_right=5 \
		label.drawing=on label="${start:+$start }$(shorten "$title" "$CALENDAR_TITLE_LENGTH")"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	# The month and agenda rows switch the view of the open popup.
	if [[ -n "${1-}" ]]; then
		fill_popup "$1"
	else
		popup_event || update_item
	fi
fi
