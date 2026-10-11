#!/usr/bin/env bash
set -euo pipefail

root=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
export HOME="$work" ATUIN_HOME="$work/atuin" ATUIN_CONFIG_DIR="$root/config/atuin"
export ATUIN_DAEMON__ENABLED=false ATUIN_AUTO_SYNC=false ATUIN_SESSION=test
cd "$work"

# The Linux Nix sandbox has no /usr/bin/env for the helper's shebang.
atuin-agent() {
  python3 "$root/config/zsh.d/zsh/bin/atuin-agent" "$@"
}

# An exact forget must leave both a similar agent command and the user's copy.
command=$'echo [a].* / test\nsecond\tline\n'
id=$(atuin history start --author-kind user -- "$command")
atuin history end --exit 0 "$id"
for cmd in "$command" "${command}more" 'TOKEN=secret'; do
  jq -n --arg cmd "$cmd" '{tool_input:{command:$cmd}, session_id:"test-codex"}' | atuin-agent record codex
done
printf '%s' '{"tool_input":{"command":"echo skip","description":"TOKEN=secret"}}' |
  atuin-agent record claude-code
ids=$(atuin search --author "\$all-agent" --format '{uuid}')
[[ $(wc -l <<<"$ids") -eq 2 ]]
for id in $ids; do
  if cmp -s <(printf %s "$command") <(atuin-agent get "$id"); then
    atuin-agent forget "$id"
  fi
done
[[ $(atuin search --author codex --format '{session}') == test-codex ]]
[[ $(atuin search --author codex --format '{command}') == "${command}more" ]]
[[ $(atuin search --author "\$all-user" --format '{command}') == "${command%$'\n'}" ]]
