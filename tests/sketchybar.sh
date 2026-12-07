#!/usr/bin/env bash
# Checks the logic of the SketchyBar plugins that turns command output into
# what the bar shows. The plugins only run main() when executed, so sourcing
# them gives the functions alone.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
BAR="$ROOT/config/sketchybar"

fail() {
	printf 'FAIL: %s\n' "$*" >&2
	exit 1
}

expect() {
	[[ "$2" == "$3" ]] || fail "$1: expected $(printf '%q' "$3"), got $(printf '%q' "$2")"
}

# shellcheck source=SCRIPTDIR/../config/sketchybar/prayer.sh
source "$BAR/prayer.sh"

prayers='{"timings":{"fajr":"06:24","dhuhr":"12:38","asr":"14:15","maghrib":"16:33","isha":"18:30"}}'
expect "before Asr" "$(next_prayer 780 <<<"$prayers")" $'asr\t14:15\t75'
expect "at Asr" "$(next_prayer 855 <<<"$prayers")" $'maghrib\t16:33\t138'
expect "after Isha" "$(next_prayer 1200 <<<"$prayers")" $'fajr\t06:24\t624'
expect "missing prayer" "$(next_prayer 780 <<<'{"timings":{"fajr":"06:24","maghrib":"16:33"}}')" $'maghrib\t16:33\t213'

# shellcheck source=SCRIPTDIR/../config/sketchybar/weather.sh
source "$BAR/weather.sh"

weather='{
	"current_condition": [{"weatherCode": "113", "temp_C": "7", "windspeedKmph": "10"}],
	"weather": [{"astronomy": [{"sunrise": "08:34 AM", "sunset": "04:26 PM"}]}]
}'
expect "before sunrise" "$(weather_now 513 <<<"$weather")" $'113\tnight\t7\t10'
expect "at sunrise" "$(weather_now 514 <<<"$weather")" $'113\tday\t7\t10'
expect "at sunset" "$(weather_now 986 <<<"$weather")" $'113\tnight\t7\t10'
[[ "$(weather_icon 113 day)" != "$(weather_icon 113 night)" ]] || fail "clear sky has one icon for day and night"

echo "sketchybar: ok"
