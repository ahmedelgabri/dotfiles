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

forecast='{
	"nearest_area": [{"areaName": [{"value": "Almere"}]}],
	"current_condition": [{"weatherCode": "143", "temp_C": "7", "FeelsLikeC": "5", "weatherDesc": [{"value": "Mist"}],
		"winddir16Point": "WSW", "windspeedKmph": "10", "humidity": "95"}],
	"weather": [
		{"date": "2026-12-07", "astronomy": [{"sunrise": "08:34 AM", "sunset": "12:26 PM", "moon_phase": "Waning Crescent"}]},
		{"date": "2026-12-08", "maxtempC": "9", "mintempC": "4",
			"hourly": [{"time": "900", "weatherCode": "143"}, {"time": "1200", "weatherCode": "116"}]}
	]
}'
expect "weather details" "$(weather_details <<<"$forecast")" $'Almere\t7\t5\tmist\tWSW\t10\t95\t08:34\t12:26\twaning crescent'
expect "forecast" "$(weather_forecast <<<"$forecast")" $'Tue\t116\t9\t4'

# shellcheck source=SCRIPTDIR/../config/sketchybar/volume.sh
source "$BAR/volume.sh"

[[ "$(volume_icon 60 true)" == "$(volume_icon 0 false)" ]] || fail "muted and zero volume have different icons"

# A click_script starts with launchd's PATH; the command brings its own.
# shellcheck disable=SC2016 # $PATH expands in the inner shell
expect "click PATH" "$(env -i "$BASH" -c "$(PATH='/opt/a b:/usr/bin' click_command 'echo "$PATH"')")" "/opt/a b:/usr/bin"

# shellcheck source=SCRIPTDIR/../config/sketchybar/calendar.sh
source "$BAR/calendar.sh"

events='{"events": [
	{"title": "Quarter", "start": "2026-11-01", "end": "2027-02-01", "allDay": true, "color": "#bcbcbc"},
	{"title": "On-call", "start": "2026-11-30T11:00:00+01:00", "end": "2026-12-08T11:00:00+01:00", "allDay": false},
	{"title": "Standup", "start": "2026-12-07T09:00:00+01:00", "end": "2026-12-07T09:15:00+01:00", "allDay": false},
	{"title": "Review", "start": "2026-12-07T10:00:00+01:00", "end": "2026-12-07T11:00:00+01:00", "allDay": false},
	{"title": "Sync", "start": "2026-12-07T14:00:00+01:00", "end": "2026-12-07T14:30:00+01:00", "allDay": false,
		"color": "#99cc99", "link": "mycal://sync", "meeting": "https://meet/sync", "location": "Room 3"},
	{"title": "Tomorrow", "start": "2026-12-08T09:00:00+01:00", "end": "2026-12-08T10:00:00+01:00", "allDay": false}
]}'
expect "agenda" "$(agenda 2026-12-07 2026-12-07T10:30 <<<"$events")" "$(printf '%s\n' \
	$'later\tall day\t#bcbcbc\tQuarter\t\t\t\t' \
	$'now\t…\t\tOn-call\t\t\t\t' \
	$'past\t09:00\t\tStandup\t\t\t09:15\t' \
	$'now\t10:00\t\tReview\t\t\t11:00\t' \
	$'later\t14:00\t#99cc99\tSync\tmycal://sync\thttps://meet/sync\t14:30\tRoom 3')"
expect "upcoming" "$(upcoming 2026-12-07 1 <<<"$events")" $'Tue 8\t\tTomorrow\t09:00\t'
expect "event days" "$(event_days 2026-12 <<<"$events" | paste -sd ' ')" "07 08"
expect "month end" "$(month_end 2028-02-10)" 2028-02-29
expect "year end" "$(day_shift 2026-12-31 1)" 2027-01-01
expect "shorten" "$(shorten "Café meeting" 5)" "Café…"
expect "month grid" "$(month_grid 2026-12-20 $'03\n07\n15' 2026-12-07 | sed -n '1,2p;$p')" "$(printf '%s\n' \
	'30:o 1: 2: 3:e 4: 5: 6:' \
	'7:te 8: 9: 10: 11: 12: 13:' \
	'28: 29: 30: 31: 1:o 2:o 3:o')"

# shellcheck source=SCRIPTDIR/../config/sketchybar/tailscale.sh
source "$BAR/tailscale.sh"

tailnet='{
	"Self": {"HostName": "mac", "DNSName": "mac.tail.ts.net.", "TailscaleIPs": ["100.64.0.1", "fd7a::1"]},
	"Peer": {
		"k1": {"HostName": "old", "DNSName": "old.tail.ts.net.", "TailscaleIPs": ["100.64.0.4"], "Online": false, "LastSeen": "2026-12-04T12:00:00.5Z"},
		"k2": {"HostName": "localhost", "DNSName": "ipad.tail.ts.net.", "TailscaleIPs": ["100.64.0.3"], "Online": true},
		"k3": {"HostName": "box", "DNSName": "", "TailscaleIPs": ["100.64.0.2"], "Online": true, "ExitNode": true},
		"k4": {"HostName": "phone", "DNSName": "phone.tail.ts.net.", "TailscaleIPs": ["100.64.0.5"], "Online": false, "LastSeen": "2026-12-07T11:20:00Z"}
	}
}'
# 2026-12-07T12:00:00Z
expect "tailnet devices" "$(tailscale_devices 1796644800 <<<"$tailnet")" "$(printf '%s\n' \
	$'self\tmac\t100.64.0.1\t' \
	$'online\tbox · exit node\t100.64.0.2\t' \
	$'online\tipad\t100.64.0.3\t' \
	$'offline\told\t100.64.0.4\t3d ago' \
	$'offline\tphone\t100.64.0.5\t40m ago')"

# shellcheck source=SCRIPTDIR/../config/sketchybar/keep_awake.sh
source "$BAR/keep_awake.sh"

assertions='Assertion status system-wide:
   PreventUserIdleSystemSleep     1
Listed by owning process:
   pid 396(powerd): [0x0000149100018990] 11:12:25 PreventUserIdleSystemSleep named: "Powerd - Prevent sleep while display is on"
   pid 453(WindowServer): [0x0000821d00098a92] 00:00:23 UserIsActive named: "tickle"
	Timeout will fire in 577 secs Action=TimeoutActionRelease
   pid 50608(caffeinate): [0x0000b1c90001824d] 00:01:38 PreventUserIdleSystemSleep named: "caffeinate command-line tool"
   pid 50700(caffeinate): [0x0000b1c90001824e] 01:39:00 PreventUserIdleDisplaySleep named: "caffeinate command-line tool"
   pid 1408(Hammerspoon): [0x0000149900058999] 11:12:18 PreventUserIdleDisplaySleep named: "hs.caffeinate"
Kernel Assertions: 0x104=USB,MAGICWAKE
   id=579  level=255 0x4=USB creat=07/12/2026, 11:03 description=com.apple.usb.externaldevice.00100000 owner=USB2.0 Hub'
expect "held by" "$(held_by <<<"$assertions")" $'Hammerspoon\t40338\ncaffeinate\t5940'
expect "hours" "$(short_duration 5940)" "1h 39m"
expect "minutes" "$(short_duration 59)" "0m"
# The Hammerspoon menu parses these lines.
expect "status off" "$(KEEP_AWAKE_STATE=/nonexistent keep_awake_status)" $'-1\toff'
expect "status timed" "$(keep_awake_state() { echo "1 $(($(date +%s) + 1530)) 30"; } && keep_awake_status)" $'30\ton · 25m'
expect "status until off" "$(keep_awake_state() { echo "1 0 0"; } && keep_awake_status)" $'0\ton'

# shellcheck source=SCRIPTDIR/../config/sketchybar/agents_menu.sh
source "$BAR/agents_menu.sh"

claude_usage='{"limits": [
	{"kind": "session", "group": "session", "percent": 4, "resets_at": "2026-12-07T13:30:00.269468+00:00", "scope": null},
	{"kind": "weekly_all", "group": "weekly", "percent": 24, "resets_at": "2026-12-10T01:00:00.269490+00:00", "scope": null},
	{"kind": "weekly_scoped", "group": "weekly", "percent": 10, "resets_at": "2026-12-10T01:00:00+00:00",
		"scope": {"model": {"id": null, "display_name": "Fable"}}}
], "extra_usage": {"used_credits": 0.0}}'
expect "claude windows" "$(claude_windows <<<"$claude_usage")" \
	'[{"name":"5h","used":4,"resets":1796650200,"long":false},{"name":"week","used":24,"resets":1796864400,"long":true},{"name":"fable","used":10,"resets":1796864400,"long":true}]'
codex_answer='{"id": 2, "result": {"rateLimits": {
	"primary": {"usedPercent": 75, "windowDurationMins": 300, "resetsAt": 1796650200},
	"secondary": {"usedPercent": 92, "windowDurationMins": 10080, "resetsAt": 1796864400}, "planType": "plus"}}}'
codex="$(codex_windows <<<"$codex_answer")"
expect "codex windows" "$codex" \
	'[{"name":"5h","used":75,"resets":1796650200,"long":false},{"name":"week","used":92,"resets":1796864400,"long":true}]'
expect "codex error" "$(codex_windows <<<'{"id": 2, "error": {"message": "not logged in"}}')" '[]'
agy_usage='{"status": "SUCCESS", "command": {"name": "usage", "data": {"groups": [
	{"name": "Gemini Models", "buckets": [
		{"id": "gemini-weekly", "window": "weekly", "remaining_fraction": 0.75, "reset_time": "2026-12-11T12:00:00Z"},
		{"id": "gemini-5h", "window": "5h", "remaining_fraction": 0.0087, "reset_time": "2026-12-07T13:30:00.5Z"}]},
	{"name": "Claude and GPT models", "buckets": [
		{"id": "3p-weekly", "window": "weekly", "remaining_fraction": 1},
		{"id": "3p-5h", "window": "5h", "remaining_fraction": 1}]}]}}}'
gemini="$(antigravity_windows gemini <<<"$agy_usage")"
expect "antigravity windows" "$(jq -c 'map(.used |= round)' <<<"$gemini")" \
	'[{"name":"5h","used":99,"resets":1796650200,"long":false},{"name":"week","used":25,"resets":1796990400,"long":true}]'
expect "antigravity error" "$(antigravity_windows gemini <<<'{"status": "ERROR"}')" ''

cache="$(limits_merge '{}' codex "$codex" 1796644800 0)"
failed="$(limits_merge "$cache" codex null 1796648400 1)"
expect "failed check keeps the windows" "$(jq -c '.codex | [.windows == '"$codex"', .checked, .error]' <<<"$failed")" '[true,1796644800,"check failed"]'
expect "rejected token" "$(limits_merge '{}' claude null 1796644800 2 | jq -r .claude.error)" "paused until Claude Code runs"
# At 12:00 UTC the 5-hour window resets in 1h 30m; after 13:30 it is reset.
expect "limit rows" "$(TZ=:UTC limit_rows 1796644800 <<<"$cache")" \
	"$(printf '%s\n' $'codex\t5h\t75\t5400\tMon\tfalse' $'codex\tweek\t92\t219600\tThu\ttrue')"
expect "reset window" "$(TZ=:UTC limit_rows 1796650200 <<<"$cache" | head -1 | cut -f3,4)" $'0\t-'
expect "unused window" "$(limit_rows 1796644800 <<<"{\"agy\": {\"windows\": $(antigravity_windows 3p <<<"$agy_usage")}}")" \
	"$(printf '%s\n' $'agy\t5h\t0\t-\t-\tfalse' $'agy\tweek\t0\t-\t-\ttrue')"
expect "limit colours" "$(limit_color 69) $(limit_color 70) $(limit_color 90)" "$COLOR_MUTED $COLOR_YELLOW $COLOR_RED"

echo "sketchybar: ok"
