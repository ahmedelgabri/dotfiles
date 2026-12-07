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
	# No gap under the bar: crossing one would count as leaving the item and
	# its popup, which closes the popup on the way to it.
	popup.y_offset=0
)
# Only an item's icon and label take clicks, not its padding, so icon-only
# items keep their spacing inside the icon.
ICON_ONLY=(padding_left=0 padding_right=0 icon.padding_left=8 icon.padding_right=8)
# Popups are this many characters wide; the font is monospaced, and a
# character is 6.5 points wide. A row's 24-point icon and the wider ⌘-style
# keys take about 5 of them, so text padded to POPUP_ROW_COLUMNS ends where
# a title ends.
POPUP_COLUMNS=40
POPUP_ROW_COLUMNS=$((POPUP_COLUMNS - 5))
# SketchyBar lays out plain spaces unevenly, which breaks padded columns,
# so popup rows use figure spaces, which are as wide as a digit.
FIGURE_SPACE=$'\u2007'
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

# The popup_* builders below add to the array POPUP_ARGS. The plugin starts
# it with popup_clear and sends it with `sketchybar "${POPUP_ARGS[@]}"`.

# Removes every row of the popup of $NAME.
popup_clear() {
	POPUP_ARGS=(--remove "/^${NAME//./\\.}\\.row\\./")
}

# Adds row $1 to the popup of $NAME: icon $2, label $3, and an optional
# click command $4. A click runs the command and closes the popup; a row
# without a command is plain text.
popup_row() {
	local row="$NAME.row.$1"
	# The label fills the popup next to the icon. SketchyBar measures figure
	# spaces too narrow, and a measured width cuts the end of the label off.
	POPUP_ARGS+=(--add item "$row" "popup.$NAME" --set "$row"
		icon="$2" icon.drawing=on icon.width=24 icon.color="$COLOR_DIM"
		label="${3// /$FIGURE_SPACE}" label.color="$COLOR_FG" label.width=$((POPUP_COLUMNS * 13 / 2 - 24))
		padding_left=10 padding_right=10)
	if [[ -n "${4-}" ]]; then
		POPUP_ARGS+=(click_script="$4; sketchybar --set $NAME popup.drawing=off")
	fi
}

# Adds the title row $1 of the popup of $NAME: $2 on the left in bold, $3 on
# the right.
popup_title() {
	local row="$NAME.row.$1"
	POPUP_ARGS+=(--add item "$row" "popup.$NAME" --set "$row"
		label="$(popup_columns "$POPUP_COLUMNS" "$2" "$3" | sed "s/ /$FIGURE_SPACE/g")"
		label.font="$BOLD_FONT" label.color="$COLOR_DIM"
		padding_left=10 padding_right=10)
}

# Adds slider row $1 to the popup of $NAME at $2 percent, with icon $3 and
# label $4. Without a click command $5 the slider only shows a value; with
# one, a click or drag runs it with the new value in $PERCENTAGE.
popup_slider() {
	local row="$NAME.row.$1"
	POPUP_ARGS+=(--add slider "$row" "popup.$NAME" $((POPUP_COLUMNS * 13 / 2 - 80))
		--set "$row" slider.percentage="$2"
		icon="$3" icon.drawing="$([[ -n "$3" ]] && echo on || echo off)" icon.width=40 icon.color="$COLOR_DIM"
		label="$4" label.width=40 label.align=right
		slider.highlight_color="$COLOR_DIM" slider.background.color="$COLOR_LINE"
		slider.background.height=4 slider.background.corner_radius=2
		padding_left=10 padding_right=10)
	if [[ -n "${5-}" ]]; then
		POPUP_ARGS+=(slider.highlight_color="$COLOR_FG" slider.background.height=6 slider.background.corner_radius=3
			slider.knob=● slider.knob.drawing=on slider.knob.color="$COLOR_FG"
			click_script="$5")
	else
		POPUP_ARGS+=(slider.knob.drawing=off)
	fi
}

# Adds a dividing line $1 to the popup of $NAME.
popup_line() {
	local row="$NAME.row.$1"
	POPUP_ARGS+=(--add item "$row" "popup.$NAME" --set "$row"
		label.drawing=off width=$((POPUP_COLUMNS * 13 / 2))
		background.drawing=on background.height=1 background.color="$COLOR_LINE"
		padding_left=10 padding_right=10)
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
