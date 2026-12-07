# shellcheck shell=bash
# shellcheck disable=SC2034 # the scripts that source this file use its variables
# Sourced by the SketchyBar plugins and helpers. Each segment reuses a tmux
# status script and turns its tmux markup into a colour name plus plain text.

# launchd starts SketchyBar, and so its plugins, without the login shell's PATH.
# Homebrew is for `mycal`, which comes from a cask.
PATH="$HOME/.config/zsh/bin:/etc/profiles/per-user/$USER/bin:/run/current-system/sw/bin:/nix/var/nix/profiles/default/bin:$HOME/Library/Application Support/com.superlogical.rex/RexServer/Versions/Current/Rex Server.app/Contents/MacOS:/opt/homebrew/bin:$PATH"
export PATH

# The bar must never start a Rex server by itself.
export REX_AUTOSTART=0

TMUX_SCRIPTS="$HOME/.config/tmux/scripts"

# plain-dark, see config/kitty/themes/plain-dark.conf. palette_hex below maps
# the tmux colour names of the segments to the same values.
COLOR_FG=0xffc5c8c6
# Bar text is muted (plain.lua's norm_subtle); only the time uses COLOR_FG.
COLOR_MUTED=0xff969896
COLOR_DIM=0xff666666
COLOR_FAINT=0xff4a4a4a
COLOR_RED=0xfff2777a
COLOR_GREEN=0xffb5bd68
COLOR_YELLOW=0xfff0c674
COLOR_BLUE=0xff81a2be
# Background of the prayer pill, shown when the prayer is close.
COLOR_PILL_ALERT=0xff2a1d1d

COLOR_LINE=0xff303030

TEXT_FONT="PragmataPro VF Liga:Regular:13.0"
BOLD_FONT="PragmataPro VF Liga:Bold:13.0"
ICON_FONT="PragmataPro VF Liga:Regular:15.0"

# Every popup looks the same. sketchybarrc sets these on each item that owns
# a popup.
POPUP_STYLE=(
	popup.background.color=0xf0161616
	popup.background.border_color=0xff2c2c2c
	popup.background.border_width=1
	popup.background.corner_radius=9
	popup.background.shadow.drawing=on
	popup.blur_radius=20
	# Dividers take this height; rows set their own with background.height.
	popup.height=13
	# No gap under the bar: crossing one would count as leaving the item and
	# its popup, which closes the popup on the way to it.
	popup.y_offset=0
)
# Only an item's icon and label take clicks, not its padding, so icon-only
# items keep their spacing inside the icon.
ICON_ONLY=(padding_left=0 padding_right=0 icon.padding_left=8 icon.padding_right=8)
# Popup sizes follow the mockup: 340 points wide (420 for the wide ones,
# set by the plugin before it adds rows), 26-point rows, a 22-point icon or a
# 70-point key column, and 14 points from the edge to the text. Text is
# monospaced, 6.5 points per character at 13 points.
POPUP_WIDTH=340
POPUP_WIDE=420
POPUP_ROW_HEIGHT=26
POPUP_ICON_COLUMN=30
POPUP_KEY_COLUMN=78
COLOR_HOVER=0xff232323
COLOR_SELECTED=0xff2b2020
COLOR_DIVIDER=0xff262626
TITLE_FONT="PragmataPro VF Liga:Bold:12.0"
# SketchyBar lays out plain spaces unevenly, which breaks padded columns,
# so popup rows use figure spaces, which are as wide as a digit. SketchyBar
# also measures them too narrow and cuts labels off, so every popup label
# gets a fixed width.
FIGURE_SPACE=$'\u2007'
SKETCHYBAR_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
# Rows that open something end with this icon (open in new).
OPEN_ICON=$'\U000F03CC'

# agents.sh lists the items of working agents here for spinner.sh to animate.
AGENTS_WORKING_FILE="${TMPDIR:-/tmp}/sketchybar-agents-working"
SPINNER_FRAMES=(⠋ ⠙ ⠹ ⠸ ⠼ ⠴ ⠦ ⠧ ⠇ ⠏)

# The helpers run in the background from sketchybarrc, which a reload runs
# again. Returns 1 when a copy of helper $1 is already running.
single_instance() {
	local pidfile="${TMPDIR:-/tmp}/sketchybar-$1.pid" pid
	if pid="$(cat "$pidfile" 2>/dev/null)" && ps -p "$pid" -o command= 2>/dev/null | grep -q "$1"; then
		return 1
	fi
	echo $$ >"$pidfile"
}

# plain-dark ANSI slots, see config/kitty/themes/plain-dark.conf
palette_hex() {
	case "$1" in
	black | themedarkgrey) echo 303030 ;;
	red) echo cc6666 ;;
	green) echo b5bd68 ;;
	yellow) echo f0c674 ;;
	blue) echo 81a2be ;;
	magenta) echo b294bb ;;
	cyan) echo 8abeb7 ;;
	brightblack) echo 666666 ;;
	brightred) echo f2777a ;;
	*) echo c5c8c6 ;;
	esac
}

# Prints "<colour>\t<text>". The colour is the first #[fg=...] the script
# printed, so status-driven colours (red incident, low battery) survive.
# The fallback must be non-empty: `read` with a tab IFS skips an empty field.
parse_tmux() {
	local fallback="$1" raw color text
	raw="$(cat)"
	color="$(sed -nE 's/^[^#]*#\[fg=([a-z]+)\].*/\1/p' <<<"$raw" | head -n 1)"
	text="$(sed -E 's/#\[[^]]*\]//g; s/[[:space:]]*⦁[[:space:]]*$//; s/^[[:space:]]+//; s/[[:space:]]+$//' <<<"$raw")"
	printf '%s\t%s\n' "${color:-$fallback}" "$text"
}

# Fallback colours match the #[fg=...] wrappers in tmux.conf's status-right.
run_segment() {
	local fallback=default
	local -a cmd
	case "$1" in
	npm) cmd=("$TMUX_SCRIPTS/tmux-statuspage" npm wyvgptkd90hm '\uE616') ;;
	github) cmd=("$TMUX_SCRIPTS/tmux-statuspage" github kctbh9vrtdwd '\uE709') ;;
	battery) cmd=("$TMUX_SCRIPTS/tmux-battery") ;;
	wifi) cmd=(wifi) fallback=themedarkgrey ;;
	*) return 1 ;;
	esac
	"${cmd[@]}" 2>/dev/null | parse_tmux "$fallback"
}

# Handles the popup events of the item $NAME: a click toggles its popup, and
# leaving the item and its popup closes it. Before the popup opens, the
# plugin's fill_popup, if it has one, rebuilds the rows. Returns 1 for any
# other event, which the plugin then handles itself.
popup_event() {
	case "${SENDER-}" in
	mouse.clicked)
		if [[ "$(sketchybar --query "$NAME" | jq -r .popup.drawing)" == on ]]; then
			sketchybar --set "$NAME" popup.drawing=off
		else
			if declare -F fill_popup >/dev/null; then
				fill_popup
			fi
			# One popup at a time: the others close as this one opens.
			sketchybar --set '/.*/' popup.drawing=off --set "$NAME" popup.drawing=on
		fi
		;;
	mouse.exited.global) sketchybar --set "$NAME" popup.drawing=off ;;
	*) return 1 ;;
	esac
}

# Prints $2 and $3 padded apart to $1 characters, for a right-aligned column.
popup_columns() {
	# launchd sets no locale, and in the C locale Bash counts bytes. C.UTF-8
	# is also built into glibc, so the Linux test sandbox has it too.
	local LC_ALL=C.UTF-8
	local gap=$(($1 - ${#2} - ${#3}))
	((gap > 0)) || gap=1
	printf '%s%*s%s' "$2" "$gap" '' "$3"
}

# Prints the width in points of the text between a popup's edges.
popup_inner() {
	echo $((POPUP_WIDTH - 28))
}

# Prints the width in points of $1 in the 13-point text font.
text_width() {
	local LC_ALL=C.UTF-8
	echo $(((${#1} * 13 + 1) / 2))
}

# Prints label $2 for $1 points with figure spaces, and with the part after
# a tab aligned right, one column in from the edge so rounding never cuts it.
# ⌘ and ⌥ come from a fallback font and take two columns; the marks of
# isolate take none.
popup_fit() {
	local LC_ALL=C.UTF-8
	local text="$2" right wide marks
	if [[ "$text" == *$'\t'* ]]; then
		right="${text#*$'\t'}"
		wide="${right//[^⌘⌥]/}"
		marks="${text//[^⁦⁩]/}"
		text="$(popup_columns $(($1 * 2 / 13 - 1 - ${#wide} + ${#marks})) "${text%%$'\t'*}" "$right")"
	fi
	printf '%s' "${text// /$FIGURE_SPACE}"
}

# The popup_* builders below add to the array POPUP_ARGS. The plugin starts
# with popup_clear and ends with popup_send.

# Removes every row of the popup of $NAME.
popup_clear() {
	POPUP_ARGS=(--remove "/^${NAME//./\\.}\\.row\\./")
	POPUP_SUBSCRIPTIONS=()
}

popup_send() {
	sketchybar "${POPUP_ARGS[@]}" "${POPUP_SUBSCRIPTIONS[@]}"
}

# Adds row $2 of type $1 (item or slider, with width $3) with the parts every
# row shares: the insets, and a background that sets the row's height and
# shows under the pointer.
popup_add() {
	local row="$NAME.row.$2"
	POPUP_ARGS+=(--add "$1" "$row" "popup.$NAME" ${3:+"$3"} --set "$row"
		padding_left=8 padding_right=8
		background.drawing=on background.height="$POPUP_ROW_HEIGHT" background.corner_radius=5 background.color=0x00000000
		icon.drawing=on icon.font="$TEXT_FONT" icon.color="$COLOR_DIM" icon.padding_left=6 icon.padding_right=0
		label.drawing=on label.font="$TEXT_FONT" label.color="$COLOR_FG" label.padding_left=0 label.padding_right=6)
}

# Prints command $1 with this PATH. SketchyBar runs a click_script with the
# PATH from launchd, which has no `rex` or `mycal`. Single quotes, because
# `sketchybar --query` prints a backslash unescaped, which breaks its JSON.
click_command() {
	printf "export PATH='%s'; %s" "$PATH" "$1"
}

# Makes row $1 clickable: a click runs $2 and closes the popup, and the row
# shows a background under the pointer, like a menu. The subscriptions go
# last, in popup_send, so the caller can still add properties to the row.
popup_click() {
	local row="$NAME.row.$1"
	POPUP_ARGS+=(click_script="$(click_command "$2"); sketchybar --set $NAME popup.drawing=off" script="$SKETCHYBAR_DIR/hover.sh")
	POPUP_SUBSCRIPTIONS+=(--subscribe "$row" mouse.entered mouse.exited)
}

# Adds a text row $2 after a first column $3 that is $1 points wide, with
# label $4 (a tab aligns the rest right) and an optional click command $5.
popup_text_row() {
	local width=$(($(popup_inner) - $1))
	popup_add item "$2"
	POPUP_ARGS+=(icon="$3" icon.width="$1" label="$(popup_fit "$width" "$4")" label.width="$width")
	[[ -z "${5-}" ]] || popup_click "$2" "$5"
}

# Adds row $1 with icon $2 and label $3, and an optional click command $4.
popup_row() {
	popup_text_row "$POPUP_ICON_COLUMN" "$@"
}

# Adds row $1 with the dim key $2 and label $3, and an optional click
# command $4.
popup_key() {
	popup_text_row "$POPUP_KEY_COLUMN" "$@"
}

# Adds row $1 with three columns in their own colours: key $2, $3 in colour
# $5, and $4 aligned right in colour $6. A row has only an icon and a label
# for text, so the middle column is the knob of a slider that shows nothing
# else. A slider takes clicks only on its bar, so with command $7 the bar is
# drawn invisible under the middle column, and only that column runs it.
popup_info() {
	local right_width middle_width
	right_width=$(text_width "$4")
	middle_width=$(($(popup_inner) - POPUP_KEY_COLUMN - right_width))
	popup_add slider "$1" "$middle_width"
	POPUP_ARGS+=(icon="$2" icon.width="$POPUP_KEY_COLUMN"
		slider.percentage=0 slider.background.drawing=off slider.highlight_color=0x00000000
		slider.knob.font="$TEXT_FONT" slider.knob="${3// /$FIGURE_SPACE}" slider.knob.drawing=on slider.knob.color="${5:-$COLOR_FG}"
		label="${4// /$FIGURE_SPACE}" label.width="$right_width" label.align=right label.color="${6:-$COLOR_DIM}")
	if [[ -n "${7-}" ]]; then
		POPUP_ARGS+=(slider.background.drawing=on slider.background.color=0x00000000
			slider.background.height="$POPUP_ROW_HEIGHT")
		popup_click "$1" "$7"
	fi
}

# Adds the title row $1: $2 in bold on the left and $3, faint, on the right.
popup_title() {
	local left_width
	left_width=$(((${#2} * 12 + 1) / 2))
	popup_add item "$1"
	POPUP_ARGS+=(icon="${2// /$FIGURE_SPACE}" icon.font="$TITLE_FONT" icon.width="$left_width"
		label="${3// /$FIGURE_SPACE}" label.width=$(($(popup_inner) - left_width)) label.align=right label.color="$COLOR_FAINT")
}

# Adds slider row $1 at $2 percent, after key $3, with $4 aligned right in
# colour $6 and the bar in colour $6. Without a click command $5 the slider
# only shows a value; with one, a click on the bar runs it with the new value
# in $PERCENTAGE. A clickable bar is taller, because only the bar takes
# clicks.
popup_slider() {
	local right_width height=6
	right_width=$(text_width "$4")
	[[ -z "${5-}" ]] || height=8
	popup_add slider "$1" $(($(popup_inner) - POPUP_KEY_COLUMN - right_width - 8))
	POPUP_ARGS+=(slider.percentage="$2" icon="$3" icon.width="$POPUP_KEY_COLUMN"
		slider.background.drawing=on slider.background.color="$COLOR_LINE"
		slider.background.height="$height" slider.background.corner_radius=$((height / 2))
		slider.highlight_color="${6:-$COLOR_FG}" slider.knob.drawing=off
		# SketchyBar measures figure spaces too narrow, so right alignment
		# shifts a value with fewer spaces; a fixed width aligns it instead.
		label="${4// /$FIGURE_SPACE}" label.padding_left=8 label.width=$((right_width + 8)) label.color="${6:-$COLOR_FG}")
	[[ -z "${5-}" ]] || POPUP_ARGS+=(click_script="$(click_command "$5")")
}

# Adds a dividing line $1.
popup_line() {
	local row="$NAME.row.$1"
	POPUP_ARGS+=(--add item "$row" "popup.$NAME" --set "$row"
		icon.drawing=off label.drawing=off width="$(popup_inner)"
		background.drawing=on background.height=1 background.color="$COLOR_DIVIDER"
		padding_left=14 padding_right=14)
}

# Prints $1 seconds as "1h 39m" or "12m".
short_duration() {
	local h=$(($1 / 3600)) m=$(($1 % 3600 / 60))
	if ((h > 0)); then printf '%dh %dm' "$h" "$m"; else printf '%dm' "$m"; fi
}

# Wraps $1 in a directional isolate, so Arabic text does not turn the rest of
# a label right-to-left.
isolate() {
	printf '⁦%s⁩' "$1"
}

HIJRI_MONTHS_AR=('' محرم صفر 'ربيع الأول' 'ربيع الآخر' 'جمادى الأولى' 'جمادى الآخرة' رجب شعبان رمضان شوال 'ذو القعدة' 'ذو الحجة')
HIJRI_MONTHS_EN=('' Muharram Safar "Rabi al-Awwal" "Rabi al-Akhir" "Jumada al-Ula" "Jumada al-Akhirah" Rajab "Sha'ban" Ramadan Shawwal "Dhu al-Qa'dah" "Dhu al-Hijjah")

# Prints today's Hijri date as "<day>\t<month number>\t<year>", from the Umm
# al-Qura calendar of macOS, like the Hammerspoon prayer menu.
hijri_date() {
	osascript -l JavaScript -e '
		ObjC.import("Foundation");
		const cal = $.NSCalendar.calendarWithIdentifier($.NSCalendarIdentifierIslamicUmmAlQura);
		const c = cal.componentsFromDate($.NSCalendarUnitDay | $.NSCalendarUnitMonth | $.NSCalendarUnitYear, $.NSDate.date);
		[c.day, c.month, c.year].join("\t")' 2>/dev/null
}
