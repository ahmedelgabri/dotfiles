#!/usr/bin/env bash
# The date is the icon and the time is the label, so each has its own colour.
# The popup adds the Hijri date and the other clocks.

# shellcheck source=SCRIPTDIR/segments.sh
source "$(dirname "${BASH_SOURCE[0]}")/segments.sh"

# Each entry is "<name>:<zone>"; the zone names come from /usr/share/zoneinfo.
CLOCKS=(Cairo:Africa/Cairo UTC:UTC)

ARABIC_WEEKDAYS=(الأحد الاثنين الثلاثاء الأربعاء الخميس الجمعة السبت)

# Prints how far zone $1 is ahead of local time, such as "+1h" or "−1h".
zone_offset() {
	local there here diff
	there="$(TZ=":$1" date +%z)" here="$(date +%z)"
	# +0530 becomes 330 minutes.
	diff=$(((${there:0:1}1 * (10#${there:1:2} * 60 + 10#${there:3:2})) - (${here:0:1}1 * (10#${here:1:2} * 60 + 10#${here:3:2}))))
	if ((diff == 0)); then
		printf 'same'
	elif ((diff % 60 == 0)); then
		printf '%s%dh' "$( ((diff > 0)) && echo + || echo −)" $((${diff#-} / 60))
	else
		printf '%s%dh%02d' "$( ((diff > 0)) && echo + || echo −)" $((${diff#-} / 60)) $((${diff#-} % 60))
	fi
}

fill_popup() {
	local day month year spec
	popup_clear
	popup_title title DATE "week $(date +%V)"
	popup_row time "" "$(date +%H:%M)"
	POPUP_ARGS+=(label.font="PragmataPro VF Liga:Regular:22.0")
	popup_row date "" "$(date '+%A, %-d %B %Y')"
	IFS=$'\t' read -r day month year < <(hijri_date)
	if [[ -n "$day" ]]; then
		popup_line line1
		popup_row hijri $'\U000F0F65' "$(isolate "${ARABIC_WEEKDAYS[$(date +%w)]} $day ${HIJRI_MONTHS_AR[month]} ${year}هـ")"
		popup_row hijri_en "" "$day ${HIJRI_MONTHS_EN[month]} $year AH"
		POPUP_ARGS+=(label.color="$COLOR_DIM")
	fi
	popup_line line2
	for spec in "${CLOCKS[@]}"; do
		popup_row "zone_${spec%%:*}" "" "$(popup_columns "$POPUP_ROW_COLUMNS" \
			"$(printf '%-9s%s' "${spec%%:*}" "$(TZ=":${spec#*:}" date +%H:%M)")" "$(zone_offset "${spec#*:}")")"
	done
	sketchybar "${POPUP_ARGS[@]}"
}

update_item() {
	sketchybar --set "$NAME" icon="$(date '+%a %d %b')" label="$(date '+%H:%M')"
}

if [[ "${BASH_SOURCE[0]}" == "$0" ]]; then
	popup_event || update_item
fi
