# mx

`mx` opens a named session in tmux or Rex. If the session does not exist, `mx` creates it first. A session comes from a project directory under `$PROJECTS` or from a session definition. One definition works in both tmux and Rex.

```sh
mx                  # session for $PWD (name = basename of $PWD)
mx <name>           # definition <name>.lua, else a project matching <name>, else $PWD
mx --dir <path>     # plain session rooted exactly at <path>
mx --list           # session and project candidates as TSV
mx --pick [query]   # fuzzy-pick a candidate and open it (Ctrl-G in zsh, prefix-g in tmux and in Rex, where it shows the list in the command palette)
mx --export [name]  # print a definition based on a running session
mx --migrate        # convert old tmux and rx definitions to Lua
mx --help           # print usage
```

## Backends

`mx` selects the backend from where it runs:

| Where `mx` runs                                | Backend |
| ---------------------------------------------- | ------- |
| In a Rex terminal (`REX_BLOCK` is set)         | Rex     |
| In tmux, also tmux that runs in a Rex terminal | tmux    |
| Anywhere else                                  | tmux    |

To select a backend yourself, set `MX_BACKEND=tmux` or `MX_BACKEND=rex`.

Outside Rex, `mx` uses tmux because `rex attach` only shows a session. It does not send keys, so Rex cannot take over a terminal as `tmux attach` does.

|                           | tmux                                                 | Rex                                                                              |
| ------------------------- | ---------------------------------------------------- | -------------------------------------------------------------------------------- |
| Session name              | `.` and `:` become `_`                               | the same as tmux, used as the label                                              |
| An existing session       | `switch-client` (inside tmux) or `attach`            | `session.select` in the Rex app, which needs Remote Control turned on            |
| Shared windows            | built once in `_shared` and linked into each session | copied into each session, because Rex cannot show one window in several sessions |
| A session with no windows | not possible: tmux removes a session with no windows | Rex keeps it, so `mx` builds its windows again                                   |
| `--pick`                  | an fzf popup                                         | fzf inline, at 40% height                                                        |
| Floating panes and layers | floating panes (tmux 3.8) are not exported           | not exported; `--export` writes a comment about them                             |

Rex allows two sessions with the same label. `mx` opens the first session with a matching label. Thus, use names that no other session uses.

### Package contents

| Path                   | Purpose                               |
| ---------------------- | ------------------------------------- |
| `bin/mx`               | The launcher.                         |
| `bin/mx-init`          | Builds the `_shared` tmux session.    |
| `share/mx/lib.lua`     | Code that both backends use.          |
| `share/mx/tmux.lua`    | The tmux backend. LuaJIT runs it.     |
| `share/mx/rex.lua`     | The Rex backend. It runs in `rex do`. |
| `share/mx/migrate.lua` | Converts old `rx` definitions.        |

The package includes `luajit`. `tmux` and `rex` come from your `PATH`, so the client version is always the same as the server version.

## Projects

`mx` lists the project directories of each root under `$PROJECTS`. `mx <name>` matches a label exactly, or by a unique `/<name>` suffix. Thus `mx git-wt` and `mx c/master` work from any directory.

| Root                                         | Rule                                                                                                                            |
| -------------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------- |
| `personal`, `trunk`, `forks`, `ahmedelgabri` | each direct subdirectory                                                                                                        |
| `work`                                       | `work/<org>/<project>`. A `.bare` project also lists its child worktrees (subdirectories with a `.git` entry).                  |
| `archive`                                    | A child with `.git`, `.bare`, or `.jj` is a project. Each other child is a group, and the directories in it are the candidates. |

`mx` makes the session name from the directory (`.` and `:` become `_`):

| Directory                                 | Session name                 |
| ----------------------------------------- | ---------------------------- |
| `trunk/X`, `personal/X`, `ahmedelgabri/X` | `X`                          |
| `work/<org>/<p>`                          | `<p>`                        |
| `work/<org>/<p>/<wt>`                     | `<p>/<wt>` (e.g. `c/master`) |
| `forks/X`                                 | `forks/X`                    |
| `archive/...`                             | `archive/...`, in full       |

Inside tmux, `mx` finishes with `switch-client`. When a `run-shell` key binding starts `mx`, tmux selects the "current client" by best match. This is correct when only one client is attached.

## Session definitions

`mx <name>` looks for the definition in these places, in this order:

1. `$HOST_CONFIGS/mx/sessions/<name>.lua` (local to the host, not in the repository)
2. `${XDG_CONFIG_HOME:-~/.config}/mx/sessions/<name>.lua`

The file name without `.lua` is the session name, with `.` and `:` changed to `_`.

A definition is a Lua 5.1 file that returns plain data:

```lua
return {
	root = os.getenv 'PROJECTS' .. '/work/acme/app',
	windows = {
		{
			label = 'app',
			layout = {
				split = 'horizontal',
				ratio = 0.7,
				{ command = 'nvim', focus = true },
				{},
			},
		},
		{ label = 'api', layout = { cwd = '../api' } },
	},
}
```

| Field or node | Meaning                                                                                                                                                               |
| ------------- | --------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `root`        | The directory of the session. The default is `$PWD`.                                                                                                                  |
| `windows`     | A list of `{ label = <string>, layout = <node> }`. A window without a `label` gets the automatic tmux name. A session without windows gets one shell in `root`.       |
| Pane node     | `{ cwd = <dir>, command = <string>, focus = true }`. All fields are optional. A pane without `cwd` starts in `root`. A relative `cwd` is relative to `root`.          |
| `command`     | `mx` types it into the shell of the pane and presses Enter. Thus aliases work, and the pane goes back to a shell when the program stops.                              |
| `focus`       | `true` makes the pane the active pane of its window.                                                                                                                  |
| Split node    | `{ split = 'horizontal' \| 'vertical', ratio = <0..1>, <first>, <second> }`. `horizontal` puts the two sides next to each other. `vertical` puts one above the other. |
| `ratio`       | The part of the space that the first side gets. The default is 0.5. To put three panes next to each other, put a split in a split.                                    |

For conditions, the global `mx` has two helpers:

- `mx.has(cmd)` is true when the program is on `PATH`.
- `mx.isdir(path)` is true when the directory exists.

`mx` reads all of the definition before it creates anything. If a definition does not load or has a bad shape, `mx` creates no session. The error message names the file and the bad field.

## Shared windows

`${XDG_CONFIG_HOME:-~/.config}/mx/shared.lua` ([`config/mx/shared.lua`](../../../config/mx/shared.lua)) has the same format, without `root`. It lists the windows that each new session gets after its own windows: mail, HN, dotfiles, and notes. Each window is added only when its program or directory exists.

- In tmux, `mx-init` builds these windows one time in a `_shared` session. `mx` then links them into each new session, in the same order.
- In Rex, each session gets its own copies.

## Export

`mx --export [name]` prints a definition for the current session or for the named session. Write the output to a file in one of the session directories.

The export keeps:

- the window labels
- the split tree, with ratios
- the pane directories, relative to the directory of the first pane, which becomes `root`
- the active pane
- the recorded commands

The export does not include shared windows. A definition from an export, opened at the same window size, gives the same pane geometry. The output already has the `stylua` format.

### Recorded commands

tmux and Rex only report the name of a process. To keep the full command, a zsh hook in [`extras.zsh`](../../../config/zsh.d/zsh/config/extras.zsh) does these steps:

1. Before a command runs, the hook writes it to `${XDG_STATE_HOME:-~/.local/state}/mx/commands/<pane>`.
2. At the next prompt, the hook deletes the file.

`<pane>` is `tmux-<server pid>-<pane id>` in tmux, and the block id in Rex. A command that does not start in an integrated zsh, or that starts with a space, becomes a `-- running <process>` comment.

Before you save the file, look at the exported commands for secrets.

### After a Rex server restart

Rex itself starts again the programs that support its [Program Resume Protocol](https://www.superlogical.com/rex/docs/build/program-resume):

- Claude Code, through Rex's own hook.
- Codex, through [`codex-resume.sh`](../../../config/claude/hooks/README.md#codex-resumesh).
- pi, [on its own](https://github.com/earendil-works/pi/blob/main/packages/coding-agent/docs/terminal-setup.md#program-resume). The `pi` rule in [`init.lua`](../../../config/rex/init.lua) makes Rex trust it.

Each other pane gets a plain shell. `mx` has no part in this.

## Migrating old definitions

`mx --migrate` converts the old definitions in these directories:

- `$HOST_CONFIGS/{tmux,rex}/sessions/`
- `~/.config/{tmux,rex}/sessions/`

It writes each one to `<same place>/mx/sessions/<name>.lua`. It does not need Rex or your tmux server.

For old `rx` definitions (`<name>.lua` files that use `rex.layout`), `mx --migrate` loads them with a substitute `rex.layout` that returns `mx` nodes. `initial_input` becomes `command`.

For old tmux definitions (bash files with `mx_start()`), `mx --migrate` does these steps:

1. It runs the `mx_start` of the definition against a private, temporary tmux server, with `/bin/sh` in each pane.
2. It records each `send-keys` as the command of that pane, and does not type it.
3. It exports the result.

Nothing in the definition runs in your own tmux server or shell.

Other rules:

- The old files stay where they are.
- If a name already has a `.lua` file, `mx --migrate` skips it and tells you.
- If a tmux definition and an rx definition have the same name, the tmux definition is converted first.
- Values from the environment, such as `$EDITOR` or `$DOTFILES`, get the value that they had when the migration ran.
- If a definition started a program as the command of the pane (`new-window ... 'htop'`), not with `send-keys`, the program becomes a `-- running` comment.

## Tests

`nix build .#checks.<system>.mx` runs [`tests/mx.sh`](tests/mx.sh) against the built package. To run it from a checkout:

```sh
nix build .#mx && MX_BIN=$PWD/result/bin bash nix/pkgs/mx/tests/mx.sh
```

The suite starts a real tmux server on a private socket in a temporary directory, so it never touches your tmux server. It makes a `$PROJECTS` tree and session directories, and then checks:

- usage errors, `--list` output, and which definition wins
- name resolution and ambiguity, and session names
- building `_shared` from the real `shared.lua` and linking its windows
- loading definitions, including a broken one, and the pane geometry, directories, and focus they give
- byte-exact `--export` output, including commands with newlines and non-ASCII text, and that the pane that runs the export is not included
- a round trip that opens an exported definition, compares its geometry with the original, and checks that recorded commands run again in the correct panes
- `--migrate` output, skipping definitions that are already converted, and that it starts no extra session and runs none of the commands of the definition
- which backend runs: `MX_BACKEND` validation, and that tmux in a Rex terminal still uses tmux

`PATH` has only the tools that the scripts need, so `shared.lua` never starts the mail or HN clients of the host. No client is attached, so each launch ends with the expected tmux error `no current client`, and the suite checks for it. The suite does not test `--pick`, because it needs an interactive fzf.

The Rex backend needs the Rex app, which is not in nixpkgs. Thus it has a live test and no Nix check:

```sh
nix build .#mx && MX_BIN=$PWD/result/bin bash nix/pkgs/mx/tests/live-rex.sh
```

The live test starts a real Rex server on a private socket. Each `rex` call goes through a wrapper that sets `-S` to that socket. It checks:

- plain sessions and opening them again
- definition layouts: split directions, ratios, directories, typed commands, and focus, with the first window active
- the priority of `$HOST_CONFIGS`, shared windows, and that broken definitions create no session
- filling a session that has no windows
- attaching through `script`
- byte-exact `--export` output, including recorded commands, process comments, and that the block that runs the export is not included
- a round trip that opens the exported definition
- migrating an `rx` definition and opening the result

The live test does not cover `session.select`, which `mx` uses in Rex, because it needs the app with Remote Control turned on.
