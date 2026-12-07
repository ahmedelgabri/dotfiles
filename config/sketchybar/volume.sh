#!/usr/bin/env bash
# Shows the output volume as an icon and a five-step meter. Scrolling on it
# changes the volume; its popup has sliders for output and mic, and Mute.

# shellcheck source=SCRIPTDIR/segments.sh
source "$(dirname "${BASH_SOURCE[0]}")/segments.sh"

VOLUME_STEP=5

# Prints "<output volume>\t<input volume>\t<muted>" from AppleScript, where
# muted is "true" or "false".
volume_settings() {
	osascript -e 'set s to get volume settings' \
		-e 'return (output volume of s as text) & tab & (input volume of s as text) & tab & (output muted of s as text)' 2>/dev/null
}

# Prints the icon and the meter for volume $1, muted when $2 is "true".
volume_glyphs() {
	local icon meter="" step
	if [[ "$2" == true || "$1" -eq 0 ]]; then
		icon=$'\U000F075F'
	elif (($1 < 34)); then
		icon=$'\U000F057F'
	elif (($1 < 67)); then
		icon=$'\U000F0580'
	else
		icon=$'\U000F057E'
	fi
	for step in 1 2 3 4 5; do
		if [[ "$2" != true ]] && (($1 >= step * 20 - 10)); then meter+="▰"; else meter+="▱"; fi
	done
	printf '%s\t%s\n' "$icon" "$meter"
}

# Prints the name of the default output device.
output_device() {
	system_profiler -json SPAudioDataType 2>/dev/null |
		jq -r 'first(.SPAudioDataType[]._items[]? | select(.coreaudio_default_audio_output_device == "spaudio_yes") | ._name) // empty'
}

fill_popup() {
	local output input muted me="${BASH_SOURCE[0]}"
	IFS=$'\t' read -r output input muted < <(volume_settings)
	popup_clear
	popup_title title VOLUME "scroll to change"
	popup_slider out "$output" out "$output%" \
		"osascript -e \"set volume output volume \$PERCENTAGE\"; NAME=$NAME '$me'; sketchybar --set $NAME.row.out label=\$PERCENTAGE%"
	popup_slider mic "$input" mic "$input%" \
		"osascript -e \"set volume input volume \$PERCENTAGE\"; sketchybar --set $NAME.row.mic label=\$PERCENTAGE%"
	popup_row mute $'\U000F075F' "$([[ "$muted" == true ]] && echo Unmute || echo Mute)" \
		"osascript -e 'set volume output muted not (output muted of (get volume settings))'; NAME=$NAME '$me'"
	popup_line line1
	popup_row device $'\U000F02CB' "$(output_device)"
	POPUP_ARGS+=(label.color="$COLOR_DIM")
	popup_row settings $'\U000F04C3' "Sound Settings $OPEN_ICON" "open 'x-apple.systempreferences:com.apple.Sound-Settings.extension'"
	sketchybar "${POPUP_ARGS[@]}"
}

update_item() {
	local output muted icon meter
	if [[ "${SENDER-}" == volume_change && -n "${INFO-}" ]]; then
		output="$INFO"
		muted="$(osascript -e 'output muted of (get volume settings)' 2>/dev/null)"
	else
		IFS=$'\t' read -r output _ muted < <(volume_settings)
	fi
	[[ -n "$output" ]] || output=0
	IFS=$'\t' read -r icon meter < <(volume_glyphs "$output" "$muted")
	sketchybar --set "$NAME" icon="$icon" label="$meter"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	if [[ "${SENDER-}" == mouse.scrolled ]]; then
		osascript -e "set volume output volume (output volume of (get volume settings)) + ${SCROLL_DELTA:-0} * $VOLUME_STEP"
		update_item
	else
		popup_event || update_item
	fi
fi
