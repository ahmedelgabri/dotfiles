# Dotfiles tests

Run these commands from the repository root.

- `nix flake check` also runs the offline unit and integration checks.
- `live/` holds the E2E tests. They use real APIs or runtimes, without mocks.
- Some E2E tests need network access or desktop services. Others, such as doctor, run fully on the local machine.

| Suite                                                     | Nix check                                        | Live E2E test                     |
| --------------------------------------------------------- | ------------------------------------------------ | --------------------------------- |
| [Python tooling](#python-tooling)                         | `ruff`, `ty`                                     | —                                 |
| [Python startup](#python-startup)                         | `python-startup`                                 | —                                 |
| [Prayer wrapper](#prayer-wrapper)                         | `get-prayer`                                     | `live/get_prayer_test.py`         |
| [Hammerspoon prayer module](#hammerspoon-prayer-module)   | `hammerspoon-prayer`                             | `live/hammerspoon_prayer_test.py` |
| [Hammerspoon agents module](#hammerspoon-agents-module)   | `hammerspoon-agents`                             | —                                 |
| [Doctor](#doctor)                                         | `doctor-tests`                                   | `live/doctor_test.py`             |
| [Bootstrap](#bootstrap)                                   | `bootstrap-args`, `bootstrap-fonts`              | —                                 |
| [aerc hooks](#aerc-hooks)                                 | `aerc-mailsync-hooks`                            | —                                 |
| [mx](#mx)                                                 | `mx`                                             | —                                 |
| [mx in Rex](#mx-in-rex)                                   | —                                                | `nix/pkgs/mx/tests/live-rex.sh`   |
| [Rex config](#rex-config)                                 | `rex-init`                                       | `live/rex-init.sh`                |
| [resume-report](#resume-report)                           | `resume-report`                                  | —                                 |
| [SketchyBar](#sketchybar)                                 | `sketchybar`                                     | —                                 |
| [Resume after a Rex restart](#resume-after-a-rex-restart) | —                                                | `live/rex-resume.sh`              |
| [jj templates](#jj-templates)                             | `jj-templates`                                   | —                                 |
| [Pi extensions](#pi-extensions)                           | `pi-diff`, `pi-simplify`, `pi-loop`, `pi-notify` | Next to each extension            |

## Python tooling

Use the default Nix shell. It gives the pinned Python 3.14, Ruff, and ty versions of the flake. A Ruff that you installed globally can be too old for the configuration.

```sh
nix develop
ruff check .
ruff format --check .
ty check .
```

To apply formatting, run `ruff format .`. Nix runs both Ruff checks through `checks.<system>.ruff`, and type checking through `checks.<system>.ty`.

[`pyproject.toml`](../pyproject.toml) sets these rules:

- Ruff `ALL` and preview rules
- ty `all = "error"`, strict equality semantics, and strict generic narrowing
- No repository Python file is excluded.
- The chevron prompt glyph is explicitly allowed.
- ty has no rule suppressions.

The configuration gives the reason for each narrow Ruff exception:

- Docstring rules that cannot be used together
- Commas that the formatter owns
- No copyright-header policy for each file
- Script layout
- The upstream encoding header, which the startup script keeps
- Descriptive unittest names and assertions
- Subprocess test harnesses that are intentional
- The CLI output and the `yt-dlp` launch of the youtube-transcript skill script

Some exceptions on single source lines document these cases: REPL output that is intentional, the external editor launch, the standard-library `locals` parameter, and unit tests that load checked-in definitions.

The Python test helpers have explicit signatures and command-response types. Executable and regex lookups fail before a missing result can get to a subprocess or path constructor. The tests assert exit statuses explicitly, also for expected failures.

## Python startup

```sh
nix build .#checks.aarch64-darwin.python-startup
python3 tests/python_startup_test.py
```

The direct command needs the Vim `ex` command on `PATH`. The Nix check supplies it.

The startup suite covers:

- Terminal colors
- Pretty-printing and the `_` binding
- Compiler state
- Cleanup after an editor fails
- Real readline history
- Editing through a real `ex` executable, with temporary paths that contain spaces

The real-editor E2E test uses no mocks. Only the unit cases replace single functions. Everything runs offline, in isolated homes and temporary directories.

For the startup behavior and the editor configuration, see [`config/python/README.md`](../config/python/README.md).

## Prayer wrapper

```sh
nix build .#checks.aarch64-darwin.get-prayer
python3 tests/get_prayer_test.py
python3 tests/live/get_prayer_test.py
```

The offline suite needs Python, Bash, jq, and next-prayer. It tests:

- Source selection and argument preservation, with a substitute CLI
- Failure propagation, with the real `next-prayer` executable

To use a built executable, set `NEXT_PRAYER_BIN`. If it is not set, the suite uses `next-prayer` from `PATH`.

The live E2E test needs `MAWAQIT_USERNAME` and `MAWAQIT_PASSWORD` in the environment. It uses the real APIs of both providers and finds a mosque near Amsterdam. It checks the JSON output and the fallback, with isolated config and cache directories. The test does not write credentials to fixtures or pass them as command arguments.

The wrapper must obey two rules:

- A missing location field stays empty. It does not move the arguments that come after it.
- If both providers fail, the wrapper returns the Aladhan failure status. It does not report success.

## Hammerspoon prayer module

```sh
nix build .#checks.aarch64-darwin.hammerspoon-prayer
lua tests/hammerspoon_prayer.lua "$PWD"
python3 tests/live/hammerspoon_prayer_test.py
```

The Lua 5.4 suite runs the real prayer and utility modules, with a controlled clock and substitute Hammerspoon services. It covers:

- Prayer selection and highlighting
- Year rollover and stale schedules
- Notification deduplication and late timers
- Fetch cooldowns and invalid responses
- Location watchers and cleanup

The suite asserts the expected failure logs.

The E2E test needs a running Hammerspoon app with its `hs` CLI. It loads a separate instance of the module. It uses the real task and calendar APIs to get an Aladhan schedule through `get-prayer`, and checks the status that results. The test does not replace the active prayer module, make a menubar item, or send notifications. It isolates its config, cache, Lua modules, and task, and removes them at the end.

## Hammerspoon agents module

```sh
nix build .#checks.aarch64-darwin.hammerspoon-agents
lua tests/hammerspoon_agents.lua "$PWD"
```

The Lua 5.4 suite loads the real agents module with weekdays in UTC. It covers:

- ISO times with `Z`, a fraction, and `+` and `-` offsets
- Claude's usage `limits`, Codex's `account/rateLimits/read` answer, and the buckets of one `agy usage` model group, turned into the same windows; no windows for a failed `agy usage` or a Codex error
- A failed check that keeps the last windows and their time, and the message for a rejected Claude token
- Limit rows in a fixed agent order, percent used and reset times (0% after a reset), and unused Antigravity windows with no reset
- The filled width of the bars and the warning colours

## Doctor

```sh
nix build .#checks.aarch64-darwin.doctor-tests
python3 tests/doctor_test.py
python3 tests/live/doctor_test.py
```

The unit tests cover each setup probe, the account-shell lookup on Darwin and Linux, environment overrides, the GPG no-autostart flags, and the report. The subprocess integration tests check the exit status of the full script. They also check that the script does not change an isolated home.

The E2E test uses real account tools, GnuPG, and a temporary SSH key that `ssh-keygen` makes. It links the real checkout into its temporary home. Then it checks the reported setup state, that no files changed, and that no GPG agent socket exists. It never reads or copies your private keys or your password store.

## Bootstrap

```sh
nix build .#checks.aarch64-darwin.bootstrap-args
bash tests/bootstrap-args.sh
nix build .#checks.aarch64-darwin.bootstrap-fonts
```

`bootstrap-args.sh` sources the real `scripts/utils`. It checks that `parse_bootstrap_args`:

- Uses `hostname -s` when you give no host
- Accepts `--without-pragmatapro` before or after the host
- Refuses unknown options and a second host, with status 64
- Prints the usage line for `-h` and `--help`, also through both bootstrap scripts

[`bootstrap-fonts.nix`](bootstrap-fonts.nix) evaluates every host of the current system. It asserts that the normal host installs Pragmata Pro. It also asserts that the `-without-pragmatapro` variant removes only that font and keeps the host name and user.

## aerc hooks

```sh
nix build .#checks.aarch64-darwin.aerc-mailsync-hooks
```

[`aerc-mailsync-hooks.nix`](aerc-mailsync-hooks.nix) evaluates the generated `aerc.conf` of each host. It asserts that the config runs `mailsync-now` from hooks only when the host defines the `mailsync` launchd agent or systemd user service.

## mx

```sh
nix build .#checks.aarch64-darwin.mx
nix build .#mx && MX_BIN=$PWD/result/bin bash nix/pkgs/mx/tests/mx.sh
```

The suite is in the package directory. For what it covers, see [nix/pkgs/mx/README.md](../nix/pkgs/mx/README.md#tests).

## mx in Rex

```sh
nix build .#mx && MX_BIN=$PWD/result/bin bash nix/pkgs/mx/tests/live-rex.sh
```

This suite needs the Rex app in `/Applications`. Rex is not in nixpkgs, so this is a live test with no Nix check.

The suite starts a real Rex server on a private socket. It runs the built `mx` with `MX_BACKEND=rex` against that server. Every `rex` call goes through a wrapper that pins `-S` to the private socket. The suite stops if `rex whoami` does not report that socket. For what it covers, see [nix/pkgs/mx/README.md](../nix/pkgs/mx/README.md#tests).

## Rex config

```sh
nix build .#checks.aarch64-darwin.rex-init
lua tests/rex_init.lua "$PWD"
bash tests/live/rex-init.sh
```

### Lua suite

The suite uses Lua 5.1, which is the Lua that Rex runs. It loads the real [`config/rex/init.lua`](../config/rex/init.lua) against a substitute `rex` table. It checks:

- The keymap.
- The process names for which ctrl+h/j/k/l go through to the block. These are the programs that the tmux `VIM_PATTERN` matches, including Nix `-wrapped` names.
- For all other programs, and for a block that is not a terminal, the keys move the Rex focus in the correct direction, and wrap at the edges.
- `pane_focus_unless_zoomed` does nothing while the active window is zoomed.
- `tab_new_next` passes the directory of the current tab, puts the new tab after the current one, and raises API errors.
- `mx_pick` lists `mx --list` in the command palette.
- `mx_pick` opens a session by name, or a project by path. It uses a login shell in the directory of the pane, with `REX_BLOCK` set.
- `mx_pick` opens nothing on cancel, and raises the errors of `mx`.

### E2E suite

The suite starts a real Rex server on a private socket with the `init.lua` of the checkout. It uses the same `-S` wrapper and `rex whoami` guard as the mx Rex suite.

First, it checks that new tabs open in the directory of the current tab. It checks this for a tab at the end, and for a tab between other tabs after a `cd`.

Then it presses ctrl+h/j/k/l through `client.key`, which is the path that Rex.app uses. The tab has a shell, a shell below it, and a real nvim with two windows that loads the `config/nvim` of the checkout. The suite covers:

- Moves between Rex panes
- Keys that go to nvim
- nvim giving an edge move back to Rex
- Wrapping to the far side at every edge. Rex picks the far pane by position, not by recent use.
- A zoomed nvim that stays in place and does not wrap
- A zoomed shell that unzooms, like `select-pane` in tmux

Without an app, `tab_new_next` ends with the expected Rex error `client action was not delivered`. The suite asserts this error. The suite does not cover whether Rex.app shows the focus change, because that needs the app.

## resume-report

```sh
nix build .#checks.aarch64-darwin.resume-report
bash tests/resume-report.sh
```

The suite runs the real [`resume-report`](../config/zsh.d/zsh/bin/resume-report) with a fixed clock. It compares the output, byte for byte, with the lazygit example of the [Program Resume Protocol](https://www.superlogical.com/rex/docs/build/program-resume#valid-reports). The `mac` in that example is the real hash for its token. Without `OSC7577_TOKEN`, the script must print nothing.

## SketchyBar

```sh
nix build .#checks.aarch64-darwin.sketchybar
bash tests/sketchybar.sh
```

The suite sources the real [SketchyBar plugins](../config/sketchybar/) and checks the functions that turn command output into what the bar shows. Each plugin updates its item only when it is executed, so sourcing it does not call SketchyBar. The Nix check sets `TZDIR` to the `tzdata` package, because the sandbox has no `/usr/share/zoneinfo`.

| Plugin | What the suite checks |
| --- | --- |
| `prayer.sh` | The next prayer and the minutes to it, at and after a prayer time, after Isha (tomorrow's Fajr), and with a missing time. The countdown format, and the day line from Fajr to Isha. |
| `volume.sh` | One icon for muted and zero volume |
| `segments.sh` | A popup click command brings the plugin's PATH, with a space in it, into a shell with an empty environment. Durations as `1h 39m` and `0m`. |
| `clock.sh` | The offset of another time zone, ahead, behind and the same, with zones that have no summer time so the result does not depend on the date |
| `weather.sh` | Day and night around sunrise and sunset in wttr.in's 12-hour times, a separate clear-sky icon for the night, the popup details with 24-hour times (also at 12 PM), and the forecast days with their noon condition |
| `tailscale.sh` | The device list: this Mac first, then online devices before offline ones, names from the DNS name (iOS devices all report `localhost`) with the host name as a fallback, the exit node in use, and the last-seen time of offline devices |
| `calendar.sh` | The agenda rows of one day: an all-day event, an event that began the day before, and past, current and later events with their colour, link, meeting and place. The next events after a day, the days with events, the month grid with days of other months, today and event days, month ends in a leap year, and cutting a title with non-ASCII characters. |

## Resume after a Rex restart

```sh
bash tests/live/rex-resume.sh
```

The E2E suite starts a real Rex server on a private socket with the [`init.lua`](../config/rex/init.lua) of the checkout. It uses the same `-S` wrapper and `rex whoami` guard as the other Rex suites. It never touches your own Rex server and sessions.

Setup:

- The panes run bare zsh, with a pi state directory inside the work directory of the suite.
- The `pi` rule makes that directory from `HOME`. Thus the server gets a `HOME` inside the work directory.
- Like the real Rex server, the server has no `PI_CODING_AGENT_DIR`.
- Like the server that Rex starts at login, the server has no `__NIX_DARWIN_SET_ENVIRONMENT_DONE`, so the pane shells run all of nix-darwin's `/etc/zshenv`. The suite fails if `/etc/zshenv` replaces the `ZDOTDIR` that Rex sets.

Steps:

1. Pi reports nothing for a session without messages, so the suite writes a session file with one message.
2. The suite resumes that session with real pi.
3. It checks that Rex trusts the report of pi through the `pi` rule, with the directory of the pane and a `pi --agent-dir <dir> --session <uuid>` command.
4. It restarts the private server.
5. It checks that Rex starts the same command in the restored pane.

The suite does not cover Codex, because the Codex hook needs approval in Codex through `/hooks`.

## jj templates

```sh
nix build .#checks.aarch64-darwin.jj-templates
bash tests/jj-templates.sh
```

The suite adds [`config/jj/config.toml`](../config/jj/config.toml) under a test identity through `JJ_CONFIG`. It shows real jj output for a temporary repository. The commits come from three authors: the configured user, the same name with a different email, and a different person.

- The compact log, the oneline log, the `gr`/`oneline` aliases, and `jj show` leave out the author only when both name and email match. In all other cases, they show the name and email.
- `jj file annotate` shows the author in a 32-character column. It truncates a longer value with `…`, and leaves the column blank for the configured user.
- `jj show` also applies this rule to the committer. Thus a commit by a different person that the configured user reworded still shows its author.
- With no configured email, an author without an email still shows the `NO EMAIL` warning.

## Pi extensions

The Node unit, integration, and E2E tests of these extensions are next to each extension, not in this directory:

- [diff](../config/pi/agent/extensions/diff/README.md#tests)
- [simplify](../config/pi/agent/extensions/simplify/README.md#tests)
- [notify](../config/pi/agent/extensions/notify/README.md#tests)
- [loop](../config/pi/agent/extensions/loop/README.md#validation)
- [rex-session-start](../config/pi/agent/extensions/rex-session-start/README.md#tests)
- [tmux](../config/pi/agent/extensions/tmux/README.md#validation)

The RPC client and scripted-model helpers of simplify are in [`lib/test-support.ts`](../config/pi/agent/extensions/lib/test-support.ts).
