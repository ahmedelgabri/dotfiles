#!/usr/bin/env bash
# The Apple menu: the parts of macOS's Apple menu that the hidden menu bar
# takes away, plus a reload of this bar.

# shellcheck source=SCRIPTDIR/segments.sh
source "$(dirname "${BASH_SOURCE[0]}")/segments.sh"

# Prints how long the Mac has been up, such as "3d 4h" or "52m".
uptime_text() {
	local boot now minutes
	boot="$(sysctl -n kern.boottime | sed -E 's/^\{ sec = ([0-9]+),.*/\1/')"
	now="$(date +%s)"
	minutes=$(((now - boot) / 60))
	if ((minutes >= 1440)); then
		printf '%dd %dh' $((minutes / 1440)) $((minutes % 1440 / 60))
	elif ((minutes >= 60)); then
		printf '%dh %dm' $((minutes / 60)) $((minutes % 60))
	else
		printf '%dm' "$minutes"
	fi
}

# Restart, Shut Down and Log Out ask loginwindow, which shows macOS's own
# confirmation dialog first.
fill_popup() {
	local system_events='tell application "System Events" to'
	popup_clear
	popup_title title "MAC" "up $(uptime_text)"
	popup_row about $'\uF8FF' "About This Mac" "open -a 'About This Mac'"
	popup_row settings $'\U000F0493' "$(popup_columns "$POPUP_ROW_COLUMNS" "System Settings…" "⌘,")" "open -a 'System Settings'"
	popup_row activity $'\U000F0430' "Activity Monitor" "open -a 'Activity Monitor'"
	popup_line line1
	popup_row force_quit $'\U000F073A' "$(popup_columns "$POPUP_ROW_COLUMNS" "Force Quit…" "⌥⌘Esc")" \
		"osascript -e '$system_events key code 53 using {command down, option down}'"
	popup_row reload $'\U000F0453' "Reload the bar" "sketchybar --reload"
	popup_line line2
	popup_row lock $'\U000F033E' "$(popup_columns "$POPUP_ROW_COLUMNS" "Lock Screen" "⌃⌘Q")" \
		"osascript -e '$system_events keystroke \"q\" using {control down, command down}'"
	popup_row sleep $'\U000F04B2' "Sleep" "pmset sleepnow"
	popup_row restart $'\U000F0709' "Restart…" "osascript -e 'tell application \"loginwindow\" to «event aevtrrst»'"
	popup_row shutdown $'\U000F0425' "Shut Down…" "osascript -e 'tell application \"loginwindow\" to «event aevtrsdn»'"
	popup_row logout $'\U000F0343' "$(popup_columns "$POPUP_ROW_COLUMNS" "Log Out…" "⇧⌘Q")" \
		"osascript -e 'tell application \"loginwindow\" to «event aevtrlgo»'"
	# The Apple logo exists only in Apple's fonts.
	POPUP_ARGS+=(--set "$NAME.row.about" icon.font="SF Pro:Regular:14.0")
	sketchybar "${POPUP_ARGS[@]}"
}

popup_event
