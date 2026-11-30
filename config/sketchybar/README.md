# SketchyBar

This [SketchyBar](https://github.com/FelixKratz/SketchyBar) config draws the tmux status bar over the macOS menu bar. It also shows the coding agents that run in Rex.

## Install

[nix/parts/modules/darwin/sketchybar.nix](../../nix/parts/modules/darwin/sketchybar.nix) installs the bar on every Mac host:

- nix-darwin's `services.sketchybar` starts the bar at login. It starts the bar again if the bar quits.
- Home Manager links `~/.config/sketchybar` to this folder, out of the Nix store. Thus edits apply on `sketchybar --reload`, without a rebuild.
- The darwin defaults auto-hide the macOS menu bar, which the bar covers.

## Layout

| Side  | Items                                                                                                                                |
| ----- | ------------------------------------------------------------------------------------------------------------------------------------ |
| Left  | Front app, then one item per coding agent in any Rex session, named after its Rex tab (or the agent's directory for an untitled tab) |
| Right | npm and GitHub incidents, weather, battery, Wi-Fi, next prayer, Cairo time, and date, separated by `⦁` like tmux's `status-right`    |

Each agent item shows a glyph for the agent's state:

| State             | Glyph        |
| ----------------- | ------------ |
| Working           | Cyan spinner |
| Done              | Yellow `?`   |
| Blocked or failed | Red `▲`      |
| Idle              | No glyph     |

The left items use the same `⦁` separators as the right side. Both sides get the separator properties from `SEPARATOR` in `segments.sh`.

## Files

| File           | Role                                                                                                                                          |
| -------------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| `sketchybarrc` | Bar, items, and the two background helpers                                                                                                    |
| `segments.sh`  | Shared library: PATH, the plain-dark palette, the tmux-markup parser, the right-side segment commands, and the helpers' single-instance guard |
| `segment.sh`   | Plugin for each right-side segment and its separator                                                                                          |
| `front_app.sh` | Plugin for the front app name                                                                                                                 |
| `agents.sh`    | Plugin that adds, updates, orders, and removes the `agent.*` items                                                                            |
| `rex-watch.sh` | Helper that follows `rex events --all` and triggers `rex_agents_changed` on each agent status change                                          |
| `spinner.sh`   | Helper that animates working agents, because `update_freq` cannot be less than one second                                                     |

## How it works

- The right-side segments run the tmux scripts in [config/tmux/scripts/](../tmux/scripts/). They remove the `#[fg=…]` markup and keep the first colour. Thus the incident and low-battery colours stay.
- The agent list comes from Rex. Programs report their status to Rex with OSC 7501, and Rex keeps it. `agents.sh` reads the status with `rex block call … program_status`.
- Claude Code reports its status. Other agents show only if they also report a status.
- `segments.sh` exports `REX_AUTOSTART=0`, so the bar never starts a Rex server.

## Gotchas

- Use `PragmataPro VF Liga`, not `PragmataPro VF Mono Liga`. The Mono faces make Nerd Font icons one cell wide, and macOS has no system-wide Nerd Font that draws them at full width.
- `next-prayer` prints tmux markup only when `$TMUX` is set. Otherwise it prints ANSI escapes. Thus the prayer segment runs it with `TMUX=1`.
- `segments.sh` sets PATH itself, because the PATH from launchd does not have these:
  - A working per-user Nix profile. The launchd PATH has the entry, but launchd does not expand the `$USER` in it.
  - `~/.config/zsh/bin`, for `wifi`.
  - Rex's app bundle.
- macOS 27 breaks SketchyBar's `alias` items ([FelixKratz/SketchyBar#849](https://github.com/FelixKratz/SketchyBar/issues/849)). Thus the bar cannot show copies of other apps' menu bar items.
