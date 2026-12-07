#!/usr/bin/env bash
# Shows the next MyCal event, as MyCal's own menu bar item does. Its popup
# is an agenda for today and tomorrow, or a month view.

# shellcheck source=SCRIPTDIR/segments.sh
source "$(dirname "${BASH_SOURCE[0]}")/segments.sh"

CALENDAR_TITLE_LENGTH=24
CALENDAR_TODAY_ROWS=6
CALENDAR_TOMORROW_ROWS=3
CALENDAR_PAST_ROWS=2
CALENDAR_UPCOMING_ROWS=3
CALENDAR_UPCOMING_DAYS=14
# A day of the month grid is six columns of 6.5 points.
CALENDAR_CELL_WIDTH=39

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
# "<state>\t<time>\t<color>\t<title>\t<link>\t<meeting>\t<end time>\t<location>"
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
			(if .allDay or .end[:10] > $day then "" else .end[11:16] end),
			.location // ""]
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

# Adds event row $1 with time $2 and the dot in colour $3, and label $4; a
# click runs $5. The time takes the colour too, because a row has only two.
event_row() {
	local LC_ALL=C.UTF-8 key="$2"
	while ((${#key} < 9)); do key+=" "; done
	popup_key "$1" "${key// /$FIGURE_SPACE}●" "$4" "$5"
	POPUP_ARGS+=(icon.color="$(event_color "$3")")
}

# Adds one agenda row per event of day $1 (today or tomorrow), at most $2.
# Only the last CALENDAR_PAST_ROWS past events get a row; one row counts the
# others.
add_day() {
	local which="$1" max="$2" day now events state time color title link meeting end location detail right
	local -i past skip i=0 shown=0 more=0 detailed=0 width
	day="$(day_shift "$(date +%F)" "$([[ "$which" == today ]] && echo 0 || echo 1)")"
	now="$(date +%FT%H:%M)"
	events="$(mycal events --from "$day" --to "$day" --json 2>/dev/null | agenda "$day" "$now")"
	past=$(grep -c '^past' <<<"$events")
	skip=$((past > CALENDAR_PAST_ROWS ? past - CALENDAR_PAST_ROWS : 0))
	popup_title "$which" "$(tr '[:lower:]' '[:upper:]' <<<"$which")" "$([[ "$which" == today ]] && echo MyCal)"
	if ((skip > 0)); then
		popup_key "$which.done" "" "$skip earlier done"
		POPUP_ARGS+=(label.color="$COLOR_DIM")
	fi
	# The label column holds 35 characters.
	width=35
	while IFS=$'\t' read -r state time color title link meeting end location; do
		[[ -n "$time" ]] || continue
		i+=1
		((i > skip)) || continue
		((shown < max)) || { more+=1; continue; }
		shown+=1
		right=""
		[[ "$state" == past ]] && right="done"
		event_row "$which.$i" "$time" "$color" "$(shorten "$title" $((width - ${#right} - 1)))${right:+$'\t'$right}" "mycal open '$link'"
		if [[ "$state" == past ]]; then
			POPUP_ARGS+=(icon.color="$COLOR_FAINT" label.color="$COLOR_DIM")
		elif [[ "$which" == tomorrow ]]; then
			POPUP_ARGS+=(label.color="$COLOR_DIM")
		fi
		# The first timed event that is on or next today gets its details, and
		# Join when it has a meeting link.
		if [[ "$which" == today && "$state" != past && $detailed -eq 0 && "$time" != "all day" ]]; then
			detailed=1
			if [[ "$state" == now ]]; then detail="now"; else detail="in $(short_duration $(($(minutes_between "${now:11:5}" "$time") * 60)))"; fi
			[[ -n "$end" ]] && detail+=" · until $end"
			[[ -n "$location" ]] && detail+=" · $location"
			right=""
			[[ -n "$meeting" ]] && right="Join $OPEN_ICON"
			# shellcheck disable=SC2016 # in double quotes the single quotes are literal
			popup_key "$which.$i.detail" "" "$(shorten "$detail" $((width - ${#right} - 1)))${right:+$'\t'$right}" \
				"${meeting:+open '$meeting'}"
			POPUP_ARGS+=(label.color="$COLOR_MUTED")
		fi
	done <<<"$events"
	if ((more > 0)); then
		popup_key "$which.more" "" "$more more in MyCal"
		POPUP_ARGS+=(label.color="$COLOR_DIM")
	fi
	((i > 0)) || { popup_key "$which.none" "" "Nothing"; POPUP_ARGS+=(label.color="$COLOR_DIM"); }
}

# Prints the weeks of the month of $1 (YYYY-MM-DD), Monday first: one line
# per week of seven "<day>:<kinds>" cells. Kinds are "o" for a day of the
# month before or after, "t" for today ($3, or the real date) and "e" for a
# day in the list $2 (DD numbers, one per line).
month_grid() {
	local first="${1:0:8}01" today="${3:-$(date +%F)}" lead days prev day kinds row=""
	local -i cells=0
	lead=$(($(weekday "$first") - 1))
	days="$(month_end "$first")"
	days=$((10#${days:8:2}))
	prev="$(day_shift "$first" -1)"
	prev=$((10#${prev:8:2}))
	for ((day = prev - lead + 1; day <= prev; day++)); do row+="$day:o "; done
	cells=lead
	for ((day = 1; day <= days; day++)); do
		kinds=""
		[[ "${1:0:8}$(printf %02d "$day")" == "$today" ]] && kinds+=t
		grep -qx "$(printf %02d "$day")" <<<"$2" && kinds+=e
		row+="$day:$kinds "
		cells+=1
		if ((cells % 7 == 0)); then
			echo "${row% }"
			row=""
		fi
	done
	for ((day = 1; cells % 7 != 0; day++)); do
		row+="$day:o "
		cells+=1
	done
	[[ -z "$row" ]] || echo "${row% }"
}

# Prints days $@ as grid cells, the number right-aligned in the fourth of
# six columns, like a printed calendar. An empty day is a blank cell.
grid_cells() {
	local day
	for day in "$@"; do printf '%4s  ' "$day"; done
}

# Prints days $@ as the text of grid cells, with figure spaces, because the
# bar trims plain spaces.
grid_text() {
	grid_cells "$@" | sed "s/ /$FIGURE_SPACE/g"
}

# Adds week $2, a line of month_grid, as row $1, and under it a row with a
# dot under each day with events. A row has two colours: the icon and the
# label. Days of another month are at the start of the first week or the
# end of the last, so the faint part is the icon or the label. Today's row
# puts today in a slider knob instead, and leaves days of other months out.
add_week() {
	local id="$1" cell day kinds dots="" today="" margin
	local -a before=() after=() month=() other=()
	margin=$((($(popup_inner) - 7 * CALENDAR_CELL_WIDTH) / 2))
	for cell in $2; do
		day="${cell%%:*}" kinds="${cell#*:}"
		if [[ "$kinds" == *e* ]]; then dots+="   ·  "; else dots+="      "; fi
		if [[ "$kinds" == *o* ]]; then other+=("$day") day=""; else month+=("$day"); fi
		if [[ "$kinds" == *t* ]]; then
			today="$day"
		elif [[ -n "$today" ]]; then
			after+=("$day")
		else
			before+=("$day")
		fi
	done
	if [[ -n "$today" ]]; then
		popup_add slider "$id" "$CALENDAR_CELL_WIDTH"
		POPUP_ARGS+=(icon="$(grid_text "${before[@]}")" icon.color="$COLOR_FG"
			padding_left=$((8 + margin)) icon.padding_left=0 icon.width=$((${#before[@]} * CALENDAR_CELL_WIDTH))
			slider.percentage=0 slider.background.drawing=off slider.highlight_color=0x00000000
			slider.knob.font="$BOLD_FONT" slider.knob="$today" slider.knob.drawing=on
			slider.knob.color=0xff161616 slider.knob.width=30 slider.knob.align=center
			slider.knob.background.drawing=on slider.knob.background.color="$COLOR_FG"
			slider.knob.background.height=20 slider.knob.background.corner_radius=4
			label="$(grid_text "${after[@]}")" label.width=$((${#after[@]} * CALENDAR_CELL_WIDTH)))
	else
		local -a first=("${month[@]}") second=() colors=("$COLOR_FG" "$COLOR_FAINT")
		if [[ "${2%%[ ]*}" == *:*o* ]]; then
			first=("${other[@]}") second=("${month[@]}") colors=("$COLOR_FAINT" "$COLOR_FG")
		elif ((${#other[@]} > 0)); then
			second=("${other[@]}")
		fi
		popup_add item "$id"
		POPUP_ARGS+=(icon="$(grid_text "${first[@]}")" icon.color="${colors[0]}"
			padding_left=$((8 + margin)) icon.padding_left=0 icon.width=$((${#first[@]} * CALENDAR_CELL_WIDTH))
			label="$(grid_text "${second[@]}")" label.color="${colors[1]}"
			label.width=$((${#second[@]} * CALENDAR_CELL_WIDTH)))
	fi
	[[ "$dots" == *·* ]] || return 0
	popup_add item "$id.dots"
	POPUP_ARGS+=(icon="" padding_left=$((8 + margin)) icon.padding_left=0 icon.width=0 label="${dots// /$FIGURE_SPACE}"
		label.width=$((7 * CALENDAR_CELL_WIDTH)) label.color="$COLOR_BLUE" background.height=6 label.y_offset=4)
}

# Reads `mycal events --json` and prints the days of month $1 (YYYY-MM)
# with a timed event, as DD numbers. All-day events are left out, because
# long ones would mark every day.
event_days() {
	jq -r --arg m "$1" '[.events[] | select(.allDay | not) | .start | select(startswith($m)) | .[8:10]] | unique[]'
}

# Reads `mycal events --json` and prints the first $2 timed events after day
# $1 (YYYY-MM-DD): "<weekday and day>\t<color>\t<title>\t<start>\t<link>"
upcoming() {
	jq -r --arg day "$1" --argjson n "$2" '
		[.events[] | select((.allDay | not) and .start[:10] > $day)] | sort_by(.start) | .[:$n][]
		| [(.start[:10] + "T12:00:00Z" | fromdate | strftime("%a %e") | gsub(" +"; " ")),
			.color // "", .title // "", .start[11:16], .link // ""]
		| @tsv'
}

fill_popup() {
	local view="${1:-agenda}" me="${BASH_SOURCE[0]}" today first last events week key color title start link
	local -i i=0
	popup_clear
	if [[ "$view" == month ]]; then
		today="$(date +%F)"
		first="${today:0:8}01"
		last="$(month_end "$first")"
		# The list of next events can reach into the next month.
		[[ "$(day_shift "$today" "$CALENDAR_UPCOMING_DAYS")" > "$last" ]] && last="$(day_shift "$today" "$CALENDAR_UPCOMING_DAYS")"
		events="$(mycal events --from "$first" --to "$last" --json 2>/dev/null)"
		popup_title title "$(date '+%B %Y' | tr '[:lower:]' '[:upper:]')" "MyCal"
		popup_add item head
		POPUP_ARGS+=(icon="" padding_left=$((8 + ($(popup_inner) - 7 * CALENDAR_CELL_WIDTH) / 2)) icon.padding_left=0 icon.width=0
			label="$(grid_text Mo Tu We Th Fr Sa Su)"
			label.width=$((7 * CALENDAR_CELL_WIDTH)) label.color="$COLOR_DIM")
		while IFS= read -r week; do
			i=$((i + 1))
			add_week "week.$i" "$week"
		done < <(month_grid "$today" "$(event_days "${today:0:7}" <<<"$events")")
		popup_line line1
		i=0
		while IFS=$'\t' read -r key color title start link; do
			[[ -n "$key" ]] || continue
			i=$((i + 1))
			event_row "next.$i" "$key" "$color" "$(shorten "$title" 28) $start" "mycal open '$link'"
		done < <(upcoming "$today" "$CALENDAR_UPCOMING_ROWS" <<<"$events")
		((i > 0)) && popup_line line2
		popup_key agenda view "Agenda" :
		POPUP_ARGS+=(click_script="NAME=$NAME '$me' agenda")
	else
		add_day today "$CALENDAR_TODAY_ROWS"
		popup_line line1
		add_day tomorrow "$CALENDAR_TOMORROW_ROWS"
		popup_line line2
		popup_key month view "Month" :
		POPUP_ARGS+=(click_script="NAME=$NAME '$me' month")
	fi
	popup_key open open "MyCal $OPEN_ICON" "open -a MyCal"
	popup_send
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
