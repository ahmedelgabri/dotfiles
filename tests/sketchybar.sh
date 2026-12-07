#!/usr/bin/env bash
# Checks the logic of the SketchyBar plugins that turns command output into
# what the bar shows. The plugins only update their item when executed, so
# sourcing them gives the functions alone.
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)
BAR="$ROOT/config/sketchybar"

# segments.sh puts the per-user profile of $USER on PATH, and the Nix
# sandbox sets no $USER.
export USER="${USER:-$(id -un)}"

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
expect "countdown" "$(countdown 65)" "(-01:05)"
expect "day before Fajr" "$(day_progress 300 <<<"$prayers")" 0
expect "day halfway" "$(day_progress 747 <<<"$prayers")" 50
expect "day after Isha" "$(day_progress 1200 <<<"$prayers")" 100

# shellcheck source=SCRIPTDIR/../config/sketchybar/clock.sh
source "$BAR/clock.sh"

# Zones without summer time, so the offsets do not depend on the date.
expect "zone ahead" "$(TZ=:UTC zone_offset Asia/Kolkata)" "+5h30"
expect "zone behind" "$(TZ=:Asia/Tokyo zone_offset UTC)" "−9h"
expect "same zone" "$(TZ=:UTC zone_offset UTC)" "same"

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

# shellcheck source=SCRIPTDIR/../config/sketchybar/volume.sh
source "$BAR/volume.sh"

expect "volume meter" "$(volume_glyphs 60 false | cut -f2)" "▰▰▰▱▱"
expect "full volume" "$(volume_glyphs 100 false | cut -f2)" "▰▰▰▰▰"
expect "muted meter" "$(volume_glyphs 60 true | cut -f2)" "▱▱▱▱▱"
[[ "$(volume_glyphs 60 true | cut -f1)" == "$(volume_glyphs 0 false | cut -f1)" ]] || fail "muted and zero volume have different icons"

echo "sketchybar: ok"
