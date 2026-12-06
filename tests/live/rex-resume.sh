#!/usr/bin/env bash
# Resumes a pi session in a real Rex server on a private socket, restarts that
# server, and checks that Rex resumes the same pi session through pi's own
# Program Resume report. Needs the Rex app, which is not in nixpkgs, so this
# is a live test outside nix checks.

# `rex do` is a subcommand, not a loop keyword.
# shellcheck disable=SC1010

set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
REX_APP="/Applications/Rex.app/Contents/Helpers/Rex Server.rex/Contents/MacOS/rex"

if [[ ! -x "$REX_APP" ]]; then
	printf 'FAIL: Rex is not installed at %s\n' "$REX_APP" >&2
	exit 1
fi
for tool in pi jq zsh uuidgen; do
	command -v "$tool" >/dev/null || {
		printf 'FAIL: %s is not on PATH\n' "$tool" >&2
		exit 1
	}
done

# Unix socket paths are limited to ~104 bytes, so the socket cannot live in a
# deep scratch directory. Rex reports resolved paths (/private/var on macOS).
WORK=$(mktemp -d)
WORK=$(cd "$WORK" && pwd -P)
SOCKET="$WORK/r.sock"
SERVER_PID=""

cleanup() {
	if [[ -n "$SERVER_PID" ]]; then
		kill "$SERVER_PID" 2>/dev/null || true
		wait "$SERVER_PID" 2>/dev/null || true
	fi
	rm -rf "$WORK"
}
trap cleanup EXIT

fail() {
	printf 'FAIL: %s\n' "$*" >&2
	exit 1
}

assert_eq() {
	local what=$1 expected=$2 actual=$3
	[[ "$expected" == "$actual" ]] && return 0
	printf 'FAIL: %s\n' "$what" >&2
	diff <(printf '%s\n' "$expected") <(printf '%s\n' "$actual") >&2 || true
	exit 1
}

wait_for() {
	local what=$1 i
	shift
	for ((i = 0; i < ${WAIT_STEPS:-300}; i++)); do
		"$@" && return 0
		sleep 0.05
	done
	fail "timed out waiting for $what"
}

# Pane shells run bare zsh, and pi keeps its state in the work directory. The
# `pi` rule in init.lua builds the agent folder from HOME, so the server gets a
# HOME inside the work directory, and the panes use the same folder. The server
# must not get PI_CODING_AGENT_DIR, because the real Rex server has none. The
# pane's token comes from the private server, never from the terminal running
# this suite.
AGENT_DIR="$WORK/home/.config/pi/agent"
mkdir -p "$WORK/zdot" "$WORK/proj" "$AGENT_DIR"
printf 'setopt no_global_rcs\n' >"$WORK/zdot/.zshenv"
cat >"$WORK/zdot/.zshrc" <<EOF
PS1='%% '
export PI_CODING_AGENT_DIR=${AGENT_DIR@Q} PI_OFFLINE=1 PI_SKIP_VERSION_CHECK=1
EOF
unset REX_SESSION REX_BLOCK REX_SERVER OSC7577_TOKEN TMUX TMUX_PANE PI_CODING_AGENT_DIR

# Pi reports nothing for a session without messages, so the suite resumes a
# session that already has one. Pi names the session folder after the
# directory, with `/` turned into `-`.
id=$(uuidgen | tr '[:upper:]' '[:lower:]')
sessions="$AGENT_DIR/sessions/--$(sed 's|^/||; s|/|-|g' <<<"$WORK/proj")--"
mkdir -p "$sessions"
cat >"$sessions/2026-01-01T00-00-00-000Z_$id.jsonl" <<EOF
{"type":"session","version":3,"id":"$id","timestamp":"2026-01-01T00:00:00.000Z","cwd":"$WORK/proj"}
{"type":"message","id":"a0b1c2d3","parentId":null,"timestamp":"2026-01-01T00:00:01.000Z","message":{"role":"user","content":"Hello","timestamp":1767225601000}}
EOF

# The server Rex starts at login has only the launchd environment, so pane
# shells run all of nix-darwin's /etc/zshenv. A terminal has already run it and
# set this guard, which would hide an /etc/zshenv that replaces Rex's ZDOTDIR.
start_server() {
	env -u __NIX_DARWIN_SET_ENVIRONMENT_DONE \
		HOME="$WORK/home" ZDOTDIR="$WORK/zdot" "$REX_APP" server run --listen "unix://$SOCKET" \
		--state-dir "$WORK/state" --config "$ROOT/config/rex/init.lua" \
		>>"$WORK/server.log" 2>&1 &
	SERVER_PID=$!
	wait_for "private server" server_up
}
stop_server() {
	zrex server stop >/dev/null
	wait "$SERVER_PID" 2>/dev/null || true
	SERVER_PID=""
}
server_up() {
	zrex whoami >"$WORK/whoami" 2>&1
}
# The rex CLI uses the live server unless told otherwise, so every call pins
# -S. It finds the server's runtime files under HOME, so it gets the server's.
zrex() {
	HOME="$WORK/home" "$REX_APP" -S "unix://$SOCKET" --autostart=false "$@"
}
records() {
	zrex block call -b "$block" program_resume_records
}
reported() {
	[[ $(records | jq '.records | length') -gt 0 ]]
}
foreground_pid() {
	zrex block call -b "$block" process | jq -r '.foreground.pid // empty'
}
runs_pi() {
	[[ $(zrex block call -b "$block" process | jq -r .foreground.name) == pi ]]
}

start_server
grep -qxF "endpoint: unix://$SOCKET" "$WORK/whoami" ||
	fail "rex does not use the private server: $(cat "$WORK/whoami")"

zrex new -c "$WORK/proj" resume >/dev/null
block=$(zrex do -s resume -e 'return rex.session.view({}).windows[1].layers[1].layout.block_id')
block=${block//\"/}
# Restriction flags would be repeated in the report, and the rule names none.
zrex send -b "$block" "pi --session $id"$'\n'
wait_for "a resume report" reported

command="pi --agent-dir $AGENT_DIR --session $id"
record=$(records | jq -c '.records[0]')
assert_eq "record is trusted by the pi rule" '"pi" true true' \
	"$(jq -r '"\"\(.rule)\" \(.trusted) \(.chosen)"' <<<"$record")"
assert_eq "record directory" "$WORK/proj" "$(jq -r .cwd <<<"$record")"
assert_eq "record command" "$command" "$(jq -r '.command | join(" ")' <<<"$record")"

stop_server
start_server
wait_for "pi resumed in the restored block" runs_pi
assert_eq "resumed command" "$command" \
	"$(ps -o args= -p "$(foreground_pid)" | sed 's/^[^ ]*\/pi /pi /')"
stop_server

echo "rex-resume: all tests passed"
