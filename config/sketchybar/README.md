# SketchyBar

This [SketchyBar](https://github.com/FelixKratz/SketchyBar) config draws a status bar over the macOS menu bar. It reuses some tmux status scripts and shows the coding agents that run in Rex.

## Install

[nix/parts/modules/darwin/sketchybar.nix](../../nix/parts/modules/darwin/sketchybar.nix) installs the bar on every Mac host:

- nix-darwin's `services.sketchybar` starts the bar at login. It starts the bar again if the bar quits.
- Home Manager links `~/.config/sketchybar` to this folder, out of the Nix store. Thus edits apply on `sketchybar --reload`, without a rebuild.
- The darwin defaults auto-hide the macOS menu bar, which the bar covers.
- The bar shows only on the main display, the built-in one. There, macOS keeps the strip beside the notch free of windows. An external display has no such strip, so the bar would cover the top of maximized windows; it keeps the auto-hidden macOS menu bar. If an external display becomes the main one, such as with the lid closed, the bar moves to it.

## Layout

| Side  | Items                                                                                                                                |
| ----- | ------------------------------------------------------------------------------------------------------------------------------------ |
| Left  | Apple menu, front app, one item per coding agent in any Rex session, named after its Rex tab (or the agent's directory for an untitled tab), then the next MyCal event |
| Right | npm and GitHub incidents, weather (condition, temperature, wind speed), volume, battery, Wi-Fi, Tailscale, keep-awake, the next prayer, and the date and time |

Each agent item shows a glyph for the agent's state:

| State             | Glyph        |
| ----------------- | ------------ |
| Working           | Cyan spinner |
| Done              | Yellow `?`   |
| Blocked or failed | Red `▲`      |
| Idle              | No glyph     |

The items have no separators. Their padding spaces them. Their text is a muted grey (`COLOR_MUTED`); only the time uses the bright foreground colour.

A left click on the cup turns keep-awake on until turned off, or off; a right click opens its popup. The bar runs its own `caffeinate -di` and keeps its pid in `$TMPDIR/sketchybar-keep-awake`, so it never stops a `caffeinate` of another app. The Hammerspoon Caffeine item stays as it is. When keep-awake is on, the cup is yellow, with the time left for a timed one.

The Tailscale icon is muted when Tailscale is connected, faint when it is stopped, and red when it needs a login.

Within 30 minutes of the next prayer, its item turns into a red pill, like the red title of the Hammerspoon prayer menu.

## Files

| File           | Role                                                                                                                                          |
| -------------- | --------------------------------------------------------------------------------------------------------------------------------------------- |
| `sketchybarrc` | Bar, items, and the two background helpers                                                                                                    |
| `segments.sh`  | Shared library: PATH, the plain-dark palette, fonts, the tmux-markup parser, the tmux segment commands, and the helpers' single-instance guard |
| `segment.sh`   | Plugin for each item that shows a tmux status script                                                                                          |
| `apple.sh`     | Plugin for the Apple menu: About This Mac, System Settings, Activity Monitor, Force Quit, a reload of the bar, Lock Screen, Sleep, Restart, Shut Down and Log Out |
| `calendar.sh`  | Plugin for the next MyCal event, from `mycal next --json`, and the agenda and month popup |
| `clock.sh`     | Plugin for the date and time, and the date popup                                                                                              |
| `prayer.sh`    | Plugin for the next prayer, from `get-prayer --json`, and the prayer popup                                                                    |
| `keep_awake.sh` | Plugin for keep-awake: the bar's own `caffeinate`, its popup, and the apps that keep the Mac awake. Hammerspoon's keep-awake menu runs it too, with `status`, `held`, a duration in minutes, or `off` |
| `tailscale.sh` | Plugin for the Tailscale state, from `tailscale status --json`, and the device popup |
| `volume.sh`    | Plugin for the volume icon, scrolling on it, and the volume popup                                                                   |
| `weather.sh`   | Plugin for the weather, from wttr.in's JSON (`format=j1`), cached for an hour, and the weather popup |
| `front_app.sh` | Plugin for the front app name                                                                                                                 |
| `agents_menu.sh` | Plugin for the empty item that holds the agents popup: and the Claude, Codex and Antigravity plan limits in `~/.cache/sketchybar/limits.json` |
| `agents.sh`    | Plugin that adds, updates, orders, and removes the `agent.*` items                                                                            |
| `rex-watch.sh` | Helper that follows `rex events --all` and triggers `rex_agents_changed` on each agent status change                                          |
| `spinner.sh`   | Helper that animates working agents, because `update_freq` cannot be less than one second                                                     |
| `hover.sh`     | Helper that gives a clickable popup row a background while the pointer is on it |

## Popups

A click on an item with a popup opens it, and a second click or leaving the item and its popup closes it. `segments.sh` holds the shared parts:

- `POPUP_STYLE` gives every popup the same look.
- `popup_event` handles the clicks and the closing. Before a popup opens, it calls the plugin's `fill_popup`, which rebuilds the rows from current data.
- Rows follow the design's columns: an icon column (`popup_row`) or a dim key column (`popup_key`), the text, and an optional right-aligned part after a tab. `popup_title` and `popup_line` add titles and dividers; `popup_slider` adds a bar with a key and a right-aligned value. A row with a command runs it on click, gets a hover background (`hover.sh`) and closes the popup.
- Rows that open something end with the "open in new" icon (`OPEN_ICON`).
- A row is one SketchyBar item with one icon and one label, so it has two colours. Read-only rows that need three, such as a prayer row, use `popup_info`: a slider without a bar, whose knob is the middle text. Sliders take clicks only on their bar, so a clickable `popup_info` row draws an invisible bar under the middle text, and only that part takes clicks.
- The font is monospaced, so `popup_fit` pads the right-aligned part into place. ⌘ and ⌥ are two columns wide in this font.
- Rows use figure spaces (U+2007) in place of spaces, because SketchyBar lays out plain spaces unevenly. It also measures figure spaces too narrow and cuts the label off, so every label gets a fixed width.
- A popup is all rows or all columns. Thus the design's buttons, such as Join or the keep-awake durations, are rows or the right part of a row.

Restart, Shut Down and Log Out ask `loginwindow`, which shows the macOS confirmation dialog first.

| Item   | Popup                                                                                                                                                                       |
| ------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Apple  | The Apple menu that the hidden menu bar takes away, plus a reload of the bar                                                                                                |
| Prayer | The rows of the Hammerspoon prayer menu: location and mosque, the Hijri date, a line for the day from Fajr to Isha with a red mark for now, and the five prayers with a countdown to the next one, which turns red within 30 minutes. Then the source, and Refresh. |
| Volume | Sliders for the output and mic volume (click to set), Mute, the name of the output device, and Sound Settings. The output cannot be switched here; Control Center does that. |
| MyCal  | Today and tomorrow from `mycal events --json`. Time and dot take the colour of the calendar. Only the last two past events of today show, dim and marked done; the next timed event gets a row with its time to start, end, place and Join for its meeting link. A click on an event opens it in MyCal. A Month row switches to a month grid, with today boxed, a dot under days with timed events and the next three events, and an Agenda row switches back. |
| Agents | Every agent with its app, and its state in the state's colour with, unless it is working, the time since. A click on any agent item in the bar opens this popup, and a click on an agent's name here focuses its Rex pane. LIMITS USED has one bar per plan window, which fills as the window is used, with the percent used and when it resets: the time for the 5-hour window, the weekday for weekly ones. A bar turns yellow at 70% used and red at 90%. |
| Keep awake | 30m, 1h, 2h or until off, with a check on the one that runs; "held by": every app that keeps the Mac or its display awake, from `pmset -g assertions`; and Turn off. |
| Tailscale | The status with Connect or Disconnect, this Mac, and up to 8 other devices, online ones first, with the exit node in use marked. A click on a device copies its IP; offline devices show when they were last seen. Admin console opens the web admin. |
| Weather | The condition, temperature and feels-like, wind, humidity, sunrise and sunset, the moon phase, and the next two days, all from the same cached wttr.in answer as the bar |
| Date   | The time, the date and its ISO week, the Hijri date in Arabic and in English, and the time in Cairo and UTC (`CLOCKS` in `clock.sh`)                                        |

The Hijri date comes from the Umm al-Qura calendar of macOS, through JXA, like in the Hammerspoon prayer menu.

## How it works

- The volume item updates on `volume_change`, and also polls every 5 seconds, because the mute key sends no `volume_change`. Scrolling on it changes the volume in steps of 5.

- The npm, GitHub, battery and Wi-Fi items run the tmux scripts in [config/tmux/scripts/](../tmux/scripts/). They remove the `#[fg=…]` markup and keep the first colour. Thus the incident and low-battery colours stay.
- The plan limits come from the same sources as the usage views of Claude Code, Codex and Antigravity. `agents_menu.sh` checks them every 5 minutes, and when the agents popup opens on data older than a minute; the check runs in the background, and the open popup updates when it ends.
  - Claude: `GET https://api.anthropic.com/api/oauth/usage` with Claude Code's OAuth token from the Keychain item `Claude Code-credentials`. `curl` reads the header from stdin, so the token never shows in a process list. The bar never refreshes the token. When it has expired, the popup keeps the last numbers and says "paused until Claude Code runs".
  - Codex: `account/rateLimits/read` of `codex app-server`.
  - Antigravity: `agy usage --json`, once per model group. The Gemini group shows as `gemini`; the Claude and GPT group, a quota of Antigravity's own, as `agy`. A window not used yet has no reset time, so it shows none.
  - A failed check keeps the last numbers; the title shows their age. A window whose reset time has passed shows 0% used.
- The plugins keep their logic in functions and update their item only when executed. Thus [tests/sketchybar.sh](../../tests/sketchybar.sh) can source them.
- The agent list comes from Rex. Programs report their status to Rex with OSC 7501, and Rex keeps it. `agents.sh` reads the status with `rex block call … program_status`.
- Claude Code reports its status. Other agents show only if they also report a status.
- `segments.sh` exports `REX_AUTOSTART=0`, so the bar never starts a Rex server.

## Gotchas

- Use `PragmataPro VF Liga`, not `PragmataPro VF Mono Liga`. The Mono faces make Nerd Font icons one cell wide, and macOS has no system-wide Nerd Font that draws them at full width.
- An Arabic word at the start of a label makes the whole label right-to-left. Thus `isolate` in `segments.sh` wraps Arabic text in a directional isolate (U+2066 to U+2069), so the text after it stays in place.
- `segments.sh` sets PATH itself, because the PATH from launchd does not have these:
  - A working per-user Nix profile. The launchd PATH has the entry, but launchd does not expand the `$USER` in it.
  - `~/.config/zsh/bin`, for `wifi`.
  - Rex's app bundle.
  - Homebrew's `bin`, for `mycal`, which comes from a cask.
- SketchyBar runs a `click_script` with launchd's PATH, not the plugin's, so `popup_click` puts the plugin's PATH in front of the command (`click_command`).
- `rex focus` moves only the Rex server's focus; the app keeps showing its tab. Thus a click on an agent first runs the app's `session.select` action for the agent's session and window, which needs Remote Control turned on in the Rex app.
- macOS 27 breaks SketchyBar's `alias` items ([FelixKratz/SketchyBar#849](https://github.com/FelixKratz/SketchyBar/issues/849)). Thus the bar cannot show copies of other apps' menu bar items.
