#!/usr/bin/env bash
# An empty item before the agent items, which holds their popup: the agents,
# which a click focuses in Rex, and how much of the Claude, Codex and
# Antigravity plan limits is used. A click on any agent item opens it.
# The limits are checked every 5 minutes, and when the popup opens on older
# data than LIMITS_MAX_AGE.

# shellcheck source=SCRIPTDIR/segments.sh
source "$(dirname "${BASH_SOURCE[0]}")/segments.sh"

LIMITS_CACHE="$HOME/.cache/sketchybar/limits.json"
LIMITS_MAX_AGE=60
LIMITS_WARN_USED=70
LIMITS_ALERT_USED=90

# Prints the Claude windows as JSON, from the usage endpoint with Claude
# Code's OAuth token. Returns 2 when the token is rejected: the bar never
# refreshes the token; Claude Code does when it runs.
claude_limits() {
	local token response
	token="$(security find-generic-password -s 'Claude Code-credentials' -w 2>/dev/null |
		jq -r '.claudeAiOauth.accessToken // empty' 2>/dev/null)"
	[[ -n "$token" ]] || return 1
	# The header goes through stdin, so the token never shows in a process list.
	response="$(printf 'Authorization: Bearer %s\n' "$token" |
		curl -sS --max-time 15 -H @- -H 'anthropic-beta: oauth-2025-04-20' \
			-w '\n%{http_code}' https://api.anthropic.com/api/oauth/usage 2>/dev/null)"
	case "${response##*$'\n'}" in
	200) claude_windows <<<"${response%$'\n'*}" ;;
	401) return 2 ;;
	*) return 1 ;;
	esac
}

# Turns the usage endpoint's `limits` into windows:
# [{name, used (percent), resets (Unix time), long (more than a day)}].
claude_windows() {
	jq -c '[.limits[]? | {
		name: (if .kind == "session" then "5h" elif .kind == "weekly_all" then "week"
			else (.scope.model.display_name // .kind | ascii_downcase) end),
		used: .percent,
		resets: (.resets_at | sub("\\.[0-9]+"; "") | sub("\\+00:00$"; "Z") | fromdate),
		long: (.group == "weekly")}]'
}

# Prints the Codex windows as JSON, from `account/rateLimits/read` of the
# Codex app server.
codex_limits() {
	local line
	coproc CODEX { CODEX_HOME="${CODEX_HOME:-$HOME/.config/codex}" codex app-server 2>/dev/null; }
	printf '%s\n' \
		'{"jsonrpc":"2.0","id":1,"method":"initialize","params":{"clientInfo":{"name":"sketchybar","version":"0"}}}' \
		'{"jsonrpc":"2.0","method":"initialized"}' \
		'{"jsonrpc":"2.0","id":2,"method":"account/rateLimits/read"}' >&"${CODEX[1]}"
	while IFS= read -r -t 20 line <&"${CODEX[0]}"; do
		[[ "$line" == *'"id":2'* ]] || continue
		kill "$CODEX_PID" 2>/dev/null
		codex_windows <<<"$line"
		return
	done
	kill "$CODEX_PID" 2>/dev/null
	return 1
}

# Turns an `account/rateLimits/read` answer into windows, like
# claude_windows.
codex_windows() {
	jq -c '[.result.rateLimits | .primary, .secondary | select(. != null) | {
		name: (if .windowDurationMins == 300 then "5h" elif .windowDurationMins == 10080 then "week"
			else "\(.windowDurationMins / 60 | floor)h" end),
		used: .usedPercent,
		resets: .resetsAt,
		long: (.windowDurationMins > 1440)}]'
}

# Prints the windows of Antigravity's model group $1 as JSON, from `agy usage`.
antigravity_limits() {
	timeout 20 agy usage --json 2>/dev/null | antigravity_windows "$1"
}

# Turns `agy usage --json` into windows, like claude_windows, for the group
# whose bucket IDs start with "$1-". A bucket that is not used has no reset
# time.
antigravity_windows() {
	jq -ce --arg group "$1" 'select(.status == "SUCCESS") | [.command.data.groups[]?.buckets[]?
		| select(.id | startswith($group + "-")) | {
			name: (if .window == "weekly" then "week" else .window end),
			used: ((1 - .remaining_fraction) * 100),
			resets: (.reset_time // null | if . then sub("\\.[0-9]+"; "") | fromdate else null end),
			long: (.window == "weekly")}] | sort_by(.long)'
}

# Antigravity's Gemini models.
gemini_limits() {
	antigravity_limits gemini
}

# Antigravity's Claude and GPT models, which have their own quota.
agy_limits() {
	antigravity_limits 3p
}

# Prints cache JSON $1 with agent $2's windows $3 checked at Unix time $4.
# When the check failed, with status $5, the last windows stay with their
# time, and the error says why.
limits_merge() {
	jq -c --arg agent "$2" --argjson windows "${3:-null}" --argjson now "$4" --argjson status "$5" '
		.[$agent] = if $status == 0 and ($windows | length) > 0
			then {windows: $windows, checked: $now, error: ""}
			else (.[$agent] // {windows: [], checked: 0})
				+ {error: (if $status == 2 then "paused until Claude Code runs" else "check failed" end)} end' <<<"$1"
}

refresh_limits() {
	local cache agent windows status
	mkdir -p "$(dirname "$LIMITS_CACHE")"
	cache="$(cat "$LIMITS_CACHE" 2>/dev/null)"
	[[ -n "$cache" ]] || cache='{}'
	for agent in claude codex gemini agy; do
		status=0
		windows="$("${agent}_limits")" || status=$?
		((status == 0)) || windows=null
		cache="$(limits_merge "$cache" "$agent" "$windows" "$(date +%s)" "$status")"
	done
	printf '%s\n' "$cache" >"$LIMITS_CACHE.tmp" && mv "$LIMITS_CACHE.tmp" "$LIMITS_CACHE"
}

# Prints one row per window of the cache on stdin at Unix time $1:
# "<agent>\t<window>\t<percent used>\t<seconds to reset>\t<weekday of reset>\t<long>"
# A window whose reset time has passed, or that has none, has none of it used
# and "-" for its reset, because `read` merges empty tab-separated fields.
limit_rows() {
	jq -r --argjson now "$1" 'to_entries[] | .key as $agent | .value.windows[] |
		[$agent, .name,
			(if (.resets // 0) <= $now then 0, "-", "-" else
				(.used | round), .resets - $now, (.resets | strflocaltime("%a")) end),
			.long] | @tsv'
}

# Prints the colour for $1 percent used.
limit_color() {
	if (($1 >= LIMITS_ALERT_USED)); then
		echo "$COLOR_RED"
	elif (($1 >= LIMITS_WARN_USED)); then
		echo "$COLOR_YELLOW"
	else
		echo "$COLOR_MUTED"
	fi
}

# Prints "<item>\t<label>\t<state text>" per agent item in the bar.
agent_rows() {
	local item block status app state updated age text
	for item in $(sketchybar --query bar | jq -r '.items[] | select(startswith("agent."))'); do
		block="block:${item#agent.}"
		# A block ID also names its session, and agents can be in any session.
		status="$(rex -s "$block" block call -b "$block" program_status 2>/dev/null |
			jq -c '(first(.records[] | select(.id == null)) // .records[0]) // {}')"
		app="$(jq -r '.effective_app // .app // "" | sub("-code$"; "")' <<<"$status")"
		state="$(jq -r '.state // ""' <<<"$status")"
		updated="$(jq -r '.updated_at // ""' <<<"$status")"
		case "$state" in
		working) text="working" ;;
		done) text="waiting" ;;
		blocked) text="blocked" ;;
		error) text="failed" ;;
		*) text="idle" ;;
		esac
		# A working agent updates its status all the time, so only the other
		# states get the time since.
		if [[ "$state" != working && -n "$updated" ]]; then
			age=$(($(date +%s) - $(date -d "$updated" +%s 2>/dev/null || date +%s)))
			text+=" $(short_duration "$age")"
		fi
		printf '%s\t%s\t%s\n' "$item" "$(sketchybar --query "$item" | jq -r .label.value)${app:+ · $app}" "$text"
	done
}

# Shows agent block $1 in the Rex app. `rex focus` moves only the server's
# focus, and the app keeps its tab, so the app's own session.select switches
# it to the agent's session and window first.
focus_agent() {
	local block="$1" session window="" app
	for session in $(rex ls --json | jq -r '.sessions[].session_id'); do
		window="$(rex block ls -s "$session" --json | jq -r --arg b "$block" '.blocks[] | select(.block_id == $b) | .window_id')"
		[[ -z "$window" ]] || break
	done
	[[ -n "$window" ]] || return 1
	app="$(rex client ls --json | jq -r 'first(.clients[] | select(.info.kind == "app")) | .client_id')"
	[[ -z "$app" ]] || rex -C "$app" "do" session.select session_id="$session" window_id="$window" >/dev/null
	rex -s "$block" focus "$block" >/dev/null
	open -a Rex
}

fill_popup() {
	local POPUP_WIDTH="$POPUP_WIDE" now item label text icon icon_color agent window used seconds weekday long shown="" reset color error checked oldest=""
	local -i row=0
	now="$(date +%s)"
	popup_clear
	popup_title title AGENTS Rex
	while IFS=$'\t' read -r item label text; do
		[[ -n "$item" ]] || continue
		row+=1
		read -r icon icon_color < <(sketchybar --query "$item" | jq -r '[(if .icon.drawing == "on" then .icon.value else "·" end), .icon.color] | join(" ")')
		case "$text" in
		waiting*) color="$COLOR_YELLOW" ;;
		blocked* | failed*) color="$COLOR_RED" ;;
		*) color="$COLOR_DIM" ;;
		esac
		popup_info "agent.$row" "$icon" "$label" "$text" "$([[ "$text" == idle* ]] && echo "$COLOR_DIM" || echo "$COLOR_FG")" "$color" \
			"'${BASH_SOURCE[0]}' focus 'block:${item#agent.}'"
		POPUP_ARGS+=(icon.color="$icon_color")
	done < <(agent_rows)
	((row > 0)) || { popup_key none "" "No agents"; POPUP_ARGS+=(label.color="$COLOR_DIM"); }

	popup_line line1
	checked="$(jq -r '[.[].checked | select(. > 0)] | min // empty' "$LIMITS_CACHE" 2>/dev/null)"
	if [[ -n "$checked" ]]; then
		if ((now - checked < 60)); then oldest="checked just now"; else oldest="checked $(short_duration $((now - checked))) ago"; fi
	fi
	popup_title limits "LIMITS USED" "$oldest"
	row=0
	while IFS=$'\t' read -r agent window used seconds weekday long; do
		row+=1
		if [[ "$seconds" == - ]]; then
			reset=""
		elif [[ "$long" == true ]]; then
			reset="$weekday"
		else
			reset="$(short_duration "$seconds")"
		fi
		color="$(limit_color "$used")"
		[[ "$color" == "$COLOR_MUTED" ]] && color="$COLOR_FG"
		# Only the first window of an agent names it.
		# Fixed-width parts give every right column the same width, so the bars
		# line up.
		popup_slider "limit.$row" "$used" "$([[ "$agent" != "$shown" ]] && echo "$agent")" \
			"$(printf '%4s  %-5s %6s' "$used%" "$window" "$reset")" "" "$color"
		shown="$agent"
	done < <(limit_rows "$now" <"$LIMITS_CACHE" 2>/dev/null)
	while IFS=$'\t' read -r agent error; do
		popup_key "error.$agent" "" "$agent: $error"
		POPUP_ARGS+=(label.color="$COLOR_DIM")
	done < <(jq -r 'to_entries[] | select(.value.error != "") | [.key, .value.error] | @tsv' "$LIMITS_CACHE" 2>/dev/null)
	((row > 0)) || [[ -s "$LIMITS_CACHE" ]] || { popup_key limit.none "" "Not checked yet"; POPUP_ARGS+=(label.color="$COLOR_DIM"); }
	popup_send
}

# Runs a refresh in the background, at most one at a time, and then updates
# the open popup.
refresh_in_background() {
	(
		/usr/bin/lockf -t 0 "${TMPDIR:-/tmp}/sketchybar-limits.lock" "${BASH_SOURCE[0]}" refresh || exit
		[[ "$(sketchybar --query "$NAME" | jq -r .popup.drawing)" == on ]] && fill_popup
	) >/dev/null 2>&1 &
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	if [[ "${1-}" == refresh ]]; then
		refresh_limits
	elif [[ "${1-}" == focus ]]; then
		focus_agent "$2"
	elif popup_event; then
		checked="$(jq -r '[.[].checked] | min // 0' "$LIMITS_CACHE" 2>/dev/null)"
		if [[ "$SENDER" == mouse.clicked ]] && (($(date +%s) - ${checked:-0} > LIMITS_MAX_AGE)); then
			refresh_in_background
		fi
	else
		refresh_in_background
	fi
fi
