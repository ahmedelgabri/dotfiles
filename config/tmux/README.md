# tmux Configuration

Personal tmux setup, managed with [Home Manager](https://github.com/nix-community/home-manager) (Nix). Home Manager links each file into `~/.config/tmux/`, out of the Nix store. An edit applies when you reload the config. A new file needs a rebuild.

The config needs **tmux 3.8 or later**. It uses these 3.8 features: theme detection, floating and modal panes, and auto-hiding scrollbars.

## Dependencies

| Dependency    | Purpose                              | Required   |
| ------------- | ------------------------------------ | ---------- |
| tmux ≥ 3.8    | See the requirement above            | Yes        |
| Neovim        | vim-tmux-navigator                   | Optional   |
| `jq`          | JSON parsing in scripts              | Yes        |
| `curl`        | GitHub/npm status APIs               | Yes        |
| `battery`     | Battery status bar segment           | Optional   |
| `wifi`        | Wi-Fi status bar segment             | Optional   |
| `weather`     | Weather status bar segment           | Optional   |
| `next-prayer` | Prayer times                         | Optional   |
| Go ≥ 1.24     | Local `next-prayer` builds and tests | Build only |

## File Structure

```
tmux/
├── README.md                          # This file
├── tmux.conf                          # Main configuration
└── scripts/
    ├── get-prayer                     # Prayer times (wrapper for next-prayer)
    ├── tmux-battery                   # Battery segment wrapper with charging icon
    ├── tmux-statuspage                # statuspage.io incident indicator (GitHub, npm)
    └── tmux-weather                   # Weather segment (via wttr.in)
```

## Prefix

The prefix is **`C-a`** (`Ctrl-a`). The default prefix `C-b` has no binding.

To reload the config, press `prefix + r`.

## Key Bindings

### Navigation

Pane navigation works with [vim-tmux-navigator](https://github.com/christoomey/vim-tmux-navigator). The same `C-h/j/k/l` keys move between tmux panes and Neovim splits.

- The keys in this table work **without the prefix**.
- `C-h/j/k/l` also work in copy mode.

| Key                | Action                     |
| ------------------ | -------------------------- |
| `C-h`              | Select pane left (or Vim)  |
| `C-j`              | Select pane down (or Vim)  |
| `C-k`              | Select pane up (or Vim)    |
| `C-l`              | Select pane right (or Vim) |
| `C-\`              | Select last pane (or Vim)  |
| `Shift-Left`       | Previous window            |
| `Shift-Right`      | Next window                |
| `Ctrl-Shift-Left`  | Swap window left           |
| `Ctrl-Shift-Right` | Swap window right          |

### Windows & Panes

All keys in this table need the prefix.

| Key              | Action                                             |
| ---------------- | -------------------------------------------------- |
| `prefix + c`     | New window after the current one (inherits `$PWD`) |
| `prefix + v`     | Vertical split (left/right)                        |
| `prefix + s`     | Horizontal split (top/bottom)                      |
| `prefix + x`     | Kill pane (no confirmation)                        |
| `prefix + b`     | Break pane to new window                           |
| `prefix + C-o`   | Rotate panes                                       |
| `prefix + q`     | Display pane numbers                               |
| `prefix + C-p`   | Choose tree (session/window picker)                |
| `prefix + Tab`   | Fuzzy window switcher (tmux default)               |
| `prefix + S-Tab` | Fuzzy session switcher (tmux default)              |
| `prefix + C-q`   | Kill session (with confirmation)                   |
| `prefix + +`     | Main-horizontal layout                             |
| `prefix + =`     | Main-vertical layout                               |
| `prefix + Arrow` | Resize pane by 10 cells (repeatable)               |

### Copy Mode (vi)

| Key          | Action                         |
| ------------ | ------------------------------ |
| `v`          | Begin selection                |
| `V`          | Select line                    |
| `r`          | Toggle rectangle selection     |
| `R`          | Toggle following pane output   |
| `y`          | Yank to system clipboard       |
| `Escape`     | Cancel                         |
| Mouse drag   | Copies selection to clipboard  |
| `prefix + *` | Save entire scrollback to file |

Copy mode highlights the line under the cursor.

In tmux's default copy mode, `r` refreshes the pane. This config uses `r` for rectangle selection. Thus the follow-output toggle (`refresh-toggle`) is on `R`.

The clipboard uses tmux's own copy commands and OSC 52 (`set-clipboard on`). This works in terminals such as Kitty and Ghostty. No external clipboard helper script is necessary.

### Popups

| Key          | Action                                        |
| ------------ | --------------------------------------------- |
| `prefix + p` | Toggle persistent popup shell (per directory) |
| `prefix + t` | Quick modal shell (75×75%, non-persistent)    |
| `prefix + g` | Project/session picker (`mx --pick`)          |

The persistent popup (`prefix + p`):

- Makes one tmux session for each working directory, named `popup_<basename>_<hash>`.
- Keeps the session when you close the popup.
- Opens on the right side, at 40% width and full height.
- Hides the status bar in popup sessions.
- Is a popup, not a floating pane, because tmux cannot hide a floating pane and show it again.

The quick shell (`prefix + t`) is a modal floating pane in the center of the window:

- It blocks the other panes until the shell exits.
- A click outside the pane closes it.
- You can move and resize it with the mouse. You cannot do this with a popup.

## Mouse

Mouse support is on (`mouse on`):

- Click a pane to select it.
- Drag to start copy mode and select text. tmux copies the text when you release the button.
- Scroll to start copy mode and scroll the history.
- Applications that capture the mouse (for example, vim and less) get the mouse events directly.
- Scrollbars show over the pane only while you scroll or hover.

## Status Bar

The status bar is at the **top**. It refreshes every **15 seconds**.

### Layout

```
 left           center                                   right
├──────────────┬───────────┬──────────────────────────────────────────────────────────────────────────┤
│ SESSION_NAME │ ⦁ ⦁ win ⦁ │ prefix ⦁ npm ⦁ gh ⦁ weather ⦁ bat ⦁ wifi ⦁ prayer time ⦁ CAI ⦁ date/time │
└──────────────┴───────────┴──────────────────────────────────────────────────────────────────────────┘
```

| Position | Segment     | Description                                                                                                    |
| -------- | ----------- | -------------------------------------------------------------------------------------------------------------- |
| Left     | Session     | Session name, blue while the prefix is active                                                                  |
| Center   | Window list | `⦁` per window: dark=inactive, grey=activity, red `▲`=bell. Current window shows name (yellow `` when zoomed) |
| Right    | Prefix      | `^A` in blue while the prefix is active                                                                        |
|          | npm         | npm icon, only during incidents (5 min cache)                                                                  |
|          | GitHub      | GitHub icon, only during incidents (5 min cache)                                                               |
|          | Weather     | Condition, temp, humidity, wind, moon phase (1 hr cache)                                                       |
|          | Battery     | Percentage with charging icon via `tmux-battery`                                                               |
|          | Wi-Fi       | Network name, or an icon when on another interface or offline                                                  |
|          | Prayer      | Next prayer name and time, red when 30 min or less remain                                                      |
|          | CAI         | Cairo time                                                                                                     |
|          | Date/time   | Local day, date and time                                                                                       |

## Appearance

### Pane Borders

Each pane has its border at the **top**. In normal mode, the border uses `themedarkgrey`. In **copy mode**, the border shows this indicator:

```
  -- COPY --                                    (N results)  [offset/total]
```

- Left: a yellow `-- COPY --` marker.
- Right: the scroll position, counted from the top, and the number of search results. A `+` after the number means that the search timed out.

A `pane-mode-changed` hook hides tmux's default position indicator.

### Colors

The config uses `bg=terminal`, named ANSI slots, and tmux's theme colours. Thus it follows the terminal's dark or light palette, without fixed xterm-256 grays.

- tmux detects the terminal's mode. It gets the `theme*` colours from the `dark-theme-*` or `light-theme-*` options, which map them to the plain palette.
- The theme colours also style tmux's own UI (menus, popups, copy mode, scrollbars, choose tree) in both modes.
- Structure (borders, separators, session name) uses `themedarkgrey`. ANSI `black` is near the background only in plain-dark, so it cannot do this job in both modes.
- Dim text uses `bright black`.

For the slot conventions, see the [Color system](../../README.md#color-system) section in the root README.

| Element                   | Color         |
| ------------------------- | ------------- |
| Prefix active             | bright blue   |
| Current window            | blue          |
| Zoomed window             | yellow        |
| Activity                  | bright black  |
| Bell                      | bright red    |
| Command line messages     | bright red    |
| Pane borders              | themedarkgrey |
| Separators / session name | themedarkgrey |
| Status bar dim text       | bright black  |

## Terminal Support

The config sets terminal features and overrides for these terminals:

| Terminal | Support                                                  |
| -------- | -------------------------------------------------------- |
| All      | RGB colour, undercurl/style                              |
| Kitty    | Extended keys, OSC 8 hyperlinks, blinking text (`\E[5m`) |

- `allow-passthrough on` lets escape sequences through, for shell theming and Yazi image previews.
- `clear-on-attach off` keeps the shell output from before you attach in the terminal's scrollback.

## Status Bar Scripts

The status bar calls each script with `#(...)`. Each script does its own caching and error recovery.

### `tmux-weather`

- Gets the weather from [wttr.in](https://wttr.in) through the `weather` CLI wrapper.
- Caches the result in `$TMPDIR/weather.tmp` for 1 hour.
- Prints nothing when the `weather` command is missing.
- Refreshes only when a ping (2 s timeout) succeeds. Offline, it keeps the cached data.

### `tmux-statuspage`

One script checks any [statuspage.io](https://www.githubstatus.com/api) status API: `tmux-statuspage <name> <statuspage-id> <icon>`. `tmux.conf` uses it for GitHub and npm.

- Caches the result in `$TMPDIR` for 5 minutes, one file per service.
- Uses a curl timeout of 5 seconds.
- Shows an icon only during an active incident.
- Takes the icon as a Unicode codepoint escape, not as a raw glyph.

| Severity            | Color  |
| ------------------- | ------ |
| Major / Critical    | Red    |
| Minor / Maintenance | Yellow |
| None (operational)  | Hidden |

### `tmux-battery`

A small wrapper around the `battery` CLI. It adds the charging icon. It adds the separator only when `battery` prints output. Thus the status bar shows no empty segment on a system without `battery`.

### `get-prayer`

A wrapper script that selects the prayer times source:

1. If `$TMPDIR/.location.json` has a latitude and longitude, it runs `next-prayer mawaqit` with them. Mawaqit uses the configured mosque. The script also passes the city and country, for the cache key.
2. If there is no location, or the Mawaqit call fails, it runs `next-prayer aladhan` (city-based).

When location data is available, the segment starts with a location icon. The prayer time is **red** when 30 minutes or less remain.

With `--json` as the first argument, the script passes `-json` to `next-prayer`. It then prints the full schedule for the day as JSON, without an icon or tmux styling. Programs such as the Hammerspoon `prayer.lua` module use this interface.

## `next-prayer` CLI

A Go CLI tool that finds the next Islamic prayer time. The source is in [nix/pkgs/next-prayer/](../../nix/pkgs/next-prayer/), and Nix builds it with `next-prayer.nix`. This config needs only the installed binary. The [next-prayer README](../../nix/pkgs/next-prayer/README.md) describes the config file, all flags, and the tests.

### Usage

```sh
# Mawaqit (location-based, configured mosque)
next-prayer mawaqit -latitude 52.35 -longitude 4.74

# Aladhan (city-based)
next-prayer aladhan --country nl --city amsterdam --method 3

# Full day's schedule as stable JSON (for scripts and other tools)
next-prayer aladhan -json
```

### Providers

| Provider | API                   | Auth                | Lookup                                                           |
| -------- | --------------------- | ------------------- | ---------------------------------------------------------------- |
| Mawaqit  | `mawaqit.net/api/2.0` | Username + password | Lat/long → nearby mosques, matched against the configured mosque |
| Aladhan  | `api.aladhan.com/v1`  | None                | City + country                                                   |

### Caching

`next-prayer` caches the prayer times for each day in this file:

```text
$TMPDIR/.prayer-<source>[_v-<parameters-hash>][_<mosque>][_<city>_<country>]_<DD-MM-YYYY>.json
```

- `<source>` is `mawaqit` or `aladhan`.
- The mosque part is only in Mawaqit file names.
- The parameter hash covers the Mawaqit coordinates, or the Aladhan calculation method and tuning.
- `next-prayer` calls the API again when the source, mosque, location, calculation settings, or date changes.

The cache file name format is private to `next-prayer`. Other programs, such as the Hammerspoon `prayer.lua` menubar module, must not read the cache files. They get the schedule for the day from `get-prayer --json`, which passes `-json` to `next-prayer`.

### Environment Variables

| Variable            | Used by | Description                |
| ------------------- | ------- | -------------------------- |
| `MAWAQIT_USERNAME`  | mawaqit | API username               |
| `MAWAQIT_PASSWORD`  | mawaqit | API password               |
| `MAWAQIT_LATITUDE`  | mawaqit | Fallback latitude          |
| `MAWAQIT_LONGITUDE` | mawaqit | Fallback longitude         |
| `ALADHAN_CITY`      | aladhan | City                       |
| `ALADHAN_COUNTRY`   | aladhan | Country name or code       |
| `ALADHAN_METHOD`    | aladhan | Calculation method         |
| `ALADHAN_TUNE`      | aladhan | Prayer time tuning offsets |

### Building

From the repository root:

```sh
nix build .#next-prayer
```

The `tmux` feature installs the same package. The overlay in [`nix/parts/outputs/overlays.nix`](../../nix/parts/outputs/overlays.nix) defines it.

## Sessions (`mx`)

[`mx`](../../nix/pkgs/mx/README.md) makes sessions and attaches to them. Press `^G` in zsh or `prefix + g` in tmux to start it. The mx README describes session definitions, shared windows, `--export`, and `--migrate`.

## Host-Specific Overrides

At the end, the config sources `$HOST_CONFIGS/tmux.conf` if that file exists. Use it to change one machine (for example, status bar segments, colors, or bindings) without a change to the shared config. Put session definitions for one machine in `$HOST_CONFIGS/mx/sessions/`.
