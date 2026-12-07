#!/usr/bin/env bash
# Shows whether Tailscale is connected. Its popup lists this Mac and the
# other devices of the tailnet.

# shellcheck source=SCRIPTDIR/segments.sh
source "$(dirname "${BASH_SOURCE[0]}")/segments.sh"

TAILSCALE_PEER_ROWS=8
TAILSCALE_ADMIN_URL="https://login.tailscale.com/admin/machines"

# Reads `tailscale status --json` and prints one row per device, this Mac
# first, then the peers online first and by name:
# "<self|online|offline>\t<name>\t<IPv4>\t<last seen>"
# where the exit node in use has " · exit node" after its name, and last
# seen is empty for online devices, or like "3d ago" at Unix time $1. The
# name comes from the DNS name, because iOS devices all report
# the host name "localhost".
tailscale_devices() {
	jq -r --argjson now "$1" '
		def name: (.DNSName // "" | split(".")[0] // "") as $d | if $d != "" then $d else .HostName end;
		def ago: if .LastSeen == null then "" else
			($now - (.LastSeen | sub("\\.[0-9]+"; "") | fromdate)) as $s
			| if $s >= 86400 then "\($s / 86400 | floor)d ago"
				elif $s >= 3600 then "\($s / 3600 | floor)h ago"
				else "\([$s / 60 | floor, 1] | max)m ago" end end;
		([.Self | ["self", name, .TailscaleIPs[0], ""]]
		+ ([.Peer[]?] | sort_by((.Online | not), name)
			| map([(if .Online then "online" else "offline" end),
				name + (if .ExitNode then " · exit node" else "" end),
				.TailscaleIPs[0], (if .Online then "" else ago end)])))
		[] | @tsv'
}

update_item() {
	local state color
	state="$(tailscale status --json 2>/dev/null | jq -r '.BackendState // empty')"
	case "$state" in
	Running) color="$COLOR_MUTED" ;;
	NeedsLogin | NeedsMachineAuth) color="$COLOR_RED" ;;
	*) color="$COLOR_FAINT" ;;
	esac
	sketchybar --set "$NAME" icon.color="$color"
}

fill_popup() {
	local POPUP_WIDTH="$POPUP_WIDE" json state auth kind name ip seen
	local -i peers=0 row=0
	json="$(tailscale status --json 2>/dev/null)"
	state="$(jq -r '.BackendState // "NoState"' <<<"$json" 2>/dev/null)"
	auth="$(jq -r '.AuthURL // empty' <<<"$json" 2>/dev/null)"

	popup_clear
	popup_title title TAILSCALE "$(jq -r '.CurrentTailnet.Name // empty' <<<"$json" 2>/dev/null)"
	case "$state" in
	Running) popup_key status status "connected"$'\t'"Disconnect" "tailscale down" ;;
	NeedsLogin | NeedsMachineAuth)
		popup_key status status "needs login"$'\t'"Log in $OPEN_ICON" "open '${auth:-$TAILSCALE_ADMIN_URL}'"
		POPUP_ARGS+=(label.color="$COLOR_RED")
		;;
	*) popup_key status status "stopped"$'\t'"Connect" "tailscale up" ;;
	esac
	if [[ "$state" == Running ]]; then
		while IFS=$'\t' read -r kind name ip seen; do
			[[ -n "$name" ]] || continue
			if [[ "$kind" != self ]]; then
				((peers < TAILSCALE_PEER_ROWS)) || continue
				peers+=1
			fi
			row+=1
			popup_key "device.$row" "$([[ "$kind" == offline ]] && echo ○ || echo ●)" "$name"$'\t'"${seen:-$ip}" \
				"printf %s '$ip' | pbcopy"
			if [[ "$kind" == offline ]]; then
				POPUP_ARGS+=(icon.color="$COLOR_FAINT" label.color="$COLOR_DIM")
			else
				POPUP_ARGS+=(icon.color="$COLOR_GREEN")
			fi
			[[ "$kind" == self ]] && POPUP_ARGS+=(label.font="$BOLD_FONT")
		done < <(tailscale_devices "$(date +%s)" <<<"$json")
	fi
	popup_key admin open "Admin console $OPEN_ICON" "open '$TAILSCALE_ADMIN_URL'"
	popup_send
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	popup_event || update_item
fi
