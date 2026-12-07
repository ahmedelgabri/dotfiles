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
# where last seen is empty for online devices, or like "3d ago" at Unix
# time $1. The name comes from the DNS name, because iOS devices all report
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
			| map([(if .Online then "online" else "offline" end), name, .TailscaleIPs[0], (if .Online then "" else ago end)])))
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
	local json state auth kind name ip seen color
	local -i peers=0 row=0
	json="$(tailscale status --json 2>/dev/null)"
	state="$(jq -r '.BackendState // "NoState"' <<<"$json" 2>/dev/null)"
	auth="$(jq -r '.AuthURL // empty' <<<"$json" 2>/dev/null)"

	popup_clear
	popup_title title TAILSCALE "$(jq -r '.CurrentTailnet.Name // empty' <<<"$json" 2>/dev/null)"
	case "$state" in
	Running)
		popup_row status ● "$(popup_columns "$POPUP_ROW_COLUMNS" connected Disconnect)" "tailscale down"
		POPUP_ARGS+=(icon.color="$COLOR_GREEN")
		;;
	NeedsLogin | NeedsMachineAuth)
		popup_row status ● "$(popup_columns "$POPUP_ROW_COLUMNS" "needs login" "Log in $OPEN_ICON")" "open '${auth:-$TAILSCALE_ADMIN_URL}'"
		POPUP_ARGS+=(icon.color="$COLOR_RED" label.color="$COLOR_RED")
		;;
	*)
		popup_row status ○ "$(popup_columns "$POPUP_ROW_COLUMNS" stopped Connect)" "tailscale up"
		;;
	esac
	if [[ "$state" == Running ]]; then
		popup_line line1
		while IFS=$'\t' read -r kind name ip seen; do
			[[ -n "$name" ]] || continue
			if [[ "$kind" != self ]]; then
				((peers < TAILSCALE_PEER_ROWS)) || continue
				peers+=1
			fi
			row+=1
			color="$COLOR_FG"
			[[ "$kind" == offline ]] && color="$COLOR_DIM"
			popup_row "device.$row" "$([[ "$kind" == offline ]] && echo ○ || echo ●)" \
				"$(popup_columns "$POPUP_ROW_COLUMNS" "$name" "${seen:-$ip}")" "printf %s '$ip' | pbcopy"
			POPUP_ARGS+=(icon.color="$([[ "$kind" == offline ]] && echo "$COLOR_FAINT" || echo "$COLOR_GREEN")" label.color="$color")
			[[ "$kind" == self ]] && POPUP_ARGS+=(label.font="$BOLD_FONT")
		done < <(tailscale_devices "$(date +%s)" <<<"$json")
	fi
	popup_line line2
	popup_row admin $'\U000F0493' "Admin console $OPEN_ICON" "open '$TAILSCALE_ADMIN_URL'"
	sketchybar "${POPUP_ARGS[@]}"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	popup_event || update_item
fi
