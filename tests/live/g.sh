#!/usr/bin/env bash
set -euo pipefail

ROOT=$(cd "$(dirname "${BASH_SOURCE[0]}")/../.." && pwd)
g="$ROOT/config/zsh.d/zsh/bin/g"
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

export GH_CONFIG_DIR="${GH_CONFIG_DIR:-${XDG_CONFIG_HOME:-$HOME/.config}/gh}"
export GH_BROWSER=echo GIT_CONFIG_GLOBAL=/dev/null GIT_CONFIG_NOSYSTEM=1
export XDG_CONFIG_HOME="$work/config" XDG_DATA_HOME="$work/data" JJ_CONFIG="$work/user.toml"
export JJ_USER=Test JJ_EMAIL=test@example.invalid
unset GH_REPO GIT_DIR GIT_WORK_TREE
touch "$JJ_CONFIG"

url=https://github.com/ahmedelgabri/jj-ws
cd "$work"
jj --quiet git init --no-colocate project
cd "$work/project"
jj --quiet git remote add origin "$url.git"
jj --quiet workspace rename jj-ws-root
jj --quiet sparse set --clear
jj --quiet workspace add --colocate --sparse-patterns full -r 'root()' trunk 2>"$work/add.log"
[[ ! -s $work/add.log || $(<"$work/add.log") == 'Warning: Workspace created inside current directory.'* ]]
jj --quiet -R trunk workspace forget jj-ws-root
jj config set --repo jj-ws.enabled true

[[ $("$g" browse) == "$url" ]]
# --help keeps the test read-only even if the root guard regresses.
if "$g" pull-request --help >"$work/out" 2>"$work/err"; then
	exit 1
fi
[[ ! -s $work/out && $(<"$work/err") == *'run g pull-request from a workspace'* ]]

cd trunk
[[ $("$g" browse) == "$url" ]]
"$g" pull-request --help >/dev/null
printf 'g: ok\n'
