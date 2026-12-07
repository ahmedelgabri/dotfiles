#!/usr/bin/env bash
# Shows the condition, temperature and wind speed from wttr.in. One JSON
# answer, cached for an hour, feeds the bar and the weather popup.

# shellcheck source=SCRIPTDIR/segments.sh
source "$(dirname "${BASH_SOURCE[0]}")/segments.sh"

WEATHER_CACHE="${TMPDIR:-/tmp}/sketchybar-weather.json"
WEATHER_MAX_AGE=3600

# Keeps the old answer when wttr.in is down or answers with an error page.
refresh_weather() {
	local age=$WEATHER_MAX_AGE tmp="$WEATHER_CACHE.$$"
	# The bar's PATH has GNU stat first, where -f means something else.
	[[ -f "$WEATHER_CACHE" ]] && age=$(($(date +%s) - $(/usr/bin/stat -f %m "$WEATHER_CACHE")))
	((age >= WEATHER_MAX_AGE)) || return 0
	if weather "" "format=j1" >"$tmp" 2>/dev/null && jq -e '.current_condition[0]' "$tmp" >/dev/null 2>&1; then
		mv "$tmp" "$WEATHER_CACHE"
	else
		rm -f "$tmp"
	fi
}

# Nerd Font glyph for the WorldWeatherOnline condition code $1, which
# wttr.in passes on. $2 is "night" between sunset and sunrise.
weather_icon() {
	case "$1" in
	113) [[ "$2" == night ]] && printf '\U000F0594' || printf '\U000F0599' ;;
	116) [[ "$2" == night ]] && printf '\U000F0F31' || printf '\U000F0595' ;;
	119 | 122) printf '\U000F0590' ;;
	143 | 248 | 260) printf '\U000F0591' ;;
	200 | 386 | 389 | 392 | 395) printf '\U000F067E' ;;
	179 | 182 | 185 | 281 | 284 | 311 | 314 | 317 | 350 | 362 | 365 | 374 | 377) printf '\U000F067F' ;;
	227 | 230 | 323 | 326 | 329 | 332 | 335 | 338 | 368 | 371) printf '\U000F0598' ;;
	299 | 302 | 305 | 308 | 356 | 359) printf '\U000F0596' ;;
	*) printf '\U000F0597' ;;
	esac
}

# jq functions for wttr.in's 12-hour times, such as "04:26 PM": minutes
# turns one into the minute of the day, and clock into "16:26".
WEATHER_JQ_TIME='
	def minutes: capture("(?<h>[0-9]+):(?<m>[0-9]+) (?<p>AM|PM)")
		| (.h | tonumber) % 12 * 60 + (if .p == "PM" then 720 else 0 end) + (.m | tonumber);
	def pad: tostring | if length < 2 then "0" + . else . end;
	def clock: minutes | "\(. / 60 | floor | pad):\(. % 60 | pad)";'

# Reads the wttr.in JSON and prints "<code>\t<day|night>\t<°C>\t<km/h>" for
# minute $1 of the day.
weather_now() {
	jq -r --argjson now "$1" "$WEATHER_JQ_TIME"'
		.weather[0].astronomy[0] as $sun
		| .current_condition[0]
		| [.weatherCode,
			(if $now < ($sun.sunrise | minutes) or $now >= ($sun.sunset | minutes) then "night" else "day" end),
			.temp_C, .windspeedKmph]
		| @tsv'
}

# Reads the wttr.in JSON and prints the details for the popup:
# "<place>\t<°C>\t<feels like °C>\t<condition>\t<wind direction>\t<km/h>\t<humidity %>\t<sunrise>\t<sunset>\t<moon phase>"
weather_details() {
	jq -r "$WEATHER_JQ_TIME"'
		. as $root
		| .weather[0].astronomy[0] as $sun
		| .current_condition[0]
		| [($root.nearest_area[0].areaName[0].value // ""), .temp_C, .FeelsLikeC,
			(.weatherDesc[0].value // "" | ascii_downcase), .winddir16Point, .windspeedKmph, .humidity,
			($sun.sunrise | clock), ($sun.sunset | clock), ($sun.moon_phase | ascii_downcase)]
		| @tsv'
}

# Reads the wttr.in JSON and prints "<weekday>\t<code at noon>\t<max °C>\t<min °C>"
# for the days after today.
weather_forecast() {
	jq -r '.weather[1:][] | [(.date | strptime("%Y-%m-%d") | mktime | strftime("%a")),
		(.hourly[] | select(.time == "1200") | .weatherCode), .maxtempC, .mintempC] | @tsv'
}

minute_of_day() {
	echo $((10#$(date +%H) * 60 + 10#$(date +%M)))
}

fill_popup() {
	local place temp feels condition direction wind humidity sunrise sunset moon code daytime day max min
	IFS=$'\t' read -r place temp feels condition direction wind humidity sunrise sunset moon < <(weather_details <"$WEATHER_CACHE" 2>/dev/null)
	IFS=$'\t' read -r code daytime _ < <(weather_now "$(minute_of_day)" <"$WEATHER_CACHE" 2>/dev/null)
	popup_clear
	popup_title title WEATHER "$place"
	popup_row now "$(weather_icon "$code" "$daytime")" "$temp° feels $feels° · $condition"
	popup_row wind $'\U000F059D' "$direction $wind km/h"
	popup_row humidity $'\U000F058E' "$humidity%"
	popup_row sun $'\U000F059C' "$sunrise  "$'\U000F059B'" $sunset"
	popup_row moon $'\U000F0F65' "$moon"
	POPUP_ARGS+=(label.color="$COLOR_DIM")
	popup_line line1
	while IFS=$'\t' read -r day code max min; do
		popup_row "day.$day" "$(weather_icon "$code" day)" "$(printf '%-5s%s' "$day" "$max° / $min°")"
	done < <(weather_forecast <"$WEATHER_CACHE" 2>/dev/null | head -2)
	popup_line line2
	popup_row open $'\U000F0599' "wttr.in $OPEN_ICON" "open https://wttr.in"
	sketchybar "${POPUP_ARGS[@]}"
}

update_item() {
	local code daytime temp wind now
	refresh_weather
	now="$(minute_of_day)"
	IFS=$'\t' read -r code daytime temp wind < <(weather_now "$now" <"$WEATHER_CACHE" 2>/dev/null)
	if [[ -z "$code" ]]; then
		sketchybar --set "$NAME" drawing=off
		return
	fi
	sketchybar --set "$NAME" drawing=on icon="$(weather_icon "$code" "$daytime")" \
		label="$temp° "$'\U000F059D'" $wind"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	popup_event || update_item
fi
