# Hammerspoon configuration

This folder has a modular Hammerspoon setup. It does these tasks:

- Starts apps and opens URLs.
- Keeps the preferred browser on the largest display.
- Runs refresh steps after wake and unlock.
- Gets the location and reverse geocodes it.
- Detects Wi-Fi changes.
- Holds keep-awake, with a cup in the menu bar.
- Shows the plan usage of the coding agents in a menu bar menu.
- Gives modal launcher keymaps.
- Moves and sizes windows on a grid.
- Makes runtime status snapshots on request, from the Hammerspoon console.

The config uses small Lua modules, not one large `init.lua`.

[`nix/parts/modules/darwin/hammerspoon.nix`](../../nix/parts/modules/darwin/hammerspoon.nix) installs the Hammerspoon Homebrew cask. It also links `~/.hammerspoon` to this folder, out of the Nix store. Thus an edit applies on reload, without a rebuild.

Contents:

- [Directory layout](#directory-layout) and [Quick tweak map](#quick-tweak-map)
- [Startup flow](#startup-flow) and [Host-specific overrides](#host-specific-overrides)
- [Permissions and requirements](#permissions-and-requirements)
- [Module reference](#module-reference), with the key bindings in [`mappings.lua`](#mappingslua) and [`window-management.lua`](#window-managementlua)
- [Development support](#development-support), [Useful console snippets](#useful-console-snippets) and [Troubleshooting](#troubleshooting)
- [Design notes](#design-notes)

---

## Directory layout

| File                    | Purpose                                                                                                         |
| ----------------------- | --------------------------------------------------------------------------------------------------------------- |
| `init.lua`              | Startup entry point. Configures Hammerspoon, loads the modules, applies the host override, and starts watchers. |
| `log.lua`               | Small wrapper around `hs.logger`.                                                                               |
| `utils.lua`             | Shared helpers: app resolution, deep copy and merge, app and URL opening, debounce, and config reload watching. |
| `layout.lua`            | Keeps the preferred browser on the largest screen.                                                              |
| `lifecycle.lua`         | Runs delayed layout and location refresh phases after wake and unlock events.                                   |
| `location.lua`          | Gets the current location, reverse geocodes it, and writes it as JSON.                                          |
| `prayer.lua`            | Shows prayer times in the menu bar and sends a notification at each prayer time.                                |
| `wifi.lua`              | Watches SSID changes, sends notifications, and starts location refreshes.                                       |
| `keep_awake.lua`        | Keep-awake, with a cup in the menu bar.                                                                         |
| `agents.lua`            | The menu bar menu with the plan usage of Claude, Codex and Antigravity.                                         |
| `spoons.lua`            | Loads SpoonInstall and configures EmmyLua and URLDispatcher.                                                    |
| `mappings.lua`          | Global hotkeys, modal launcher layers, and meeting mute.                                                        |
| `window-management.lua` | Grid-based window sizing and screen movement shortcuts.                                                         |
| `status.lua`            | Snapshot and logging helper for the console. `init.lua` does not load it.                                       |
| `.luarc.jsonc`          | LuaLS configuration for Hammerspoon globals and EmmyLua annotations.                                            |
| `.gitignore`            | Ignores the generated `Spoons/` (except `SpoonInstall.spoon`) and `.DS_Store`.                                  |

---

## Quick tweak map

For the usual changes, start here:

| To change                                | Edit                    |
| ---------------------------------------- | ----------------------- |
| Preferred browser or screen behavior     | `layout.lua`            |
| Wake and unlock timing                   | `lifecycle.lua`         |
| URL dispatch rules                       | `spoons.lua`            |
| Hotkeys or launcher actions              | `mappings.lua`          |
| Window movement                          | `window-management.lua` |
| Location output path or minimum interval | `location.lua`          |
| Agents menu or plan limit checks         | `agents.lua`            |
| Runtime inspection                       | `status.lua`            |

For a change on one machine only, use a host override file. Do not edit the shared modules for it.

---

## Startup flow

At startup, `init.lua` does these steps:

1. Installs and enables the Hammerspoon IPC CLI.
2. Saves the IPC CLI history.
3. Sets the window animation duration to `0`.
4. Enables Spotlight for application name searches.
5. Gets the host name with `utils.hostName()`. This function reads the logical host name (the flake host attribute) from `~/.local/share/host-name`, which Home Manager writes. If that file is missing, it uses `hs.host.localizedName()`.
6. Adds a host-specific Lua path: `~/.local/share/<host>/hammerspoon/?.lua`.
7. Resolves the app bundle IDs with `utils.setup()`.
8. Loads the startup modules: `agents`, `keep_awake`, `layout`, `lifecycle`, `location`, `mappings`, `prayer`, `spoons`, `wifi`, and `window-management`.
9. Tries to load a host override module with the same name as the host.
10. Runs the setup or start function of each module, in this order: spoons, mappings, window management, location, prayer, keep-awake, agents, Wi-Fi, layout, and lifecycle.
11. Starts config watchers for `hs.configdir` and for the host-specific module directory.
12. Shows an alert and a notification with the startup time.

`status.lua` is **not** part of startup. To see the runtime state, load it from the Hammerspoon console.

---

## Host-specific overrides

A host override is a Lua module outside the repo. `init.lua` finds it by the host name.

`init.lua` adds this directory to the search path:

```text
~/.local/share/<host>/hammerspoon/
```

Then it does the equivalent of:

```lua
require(hostName)
```

Thus, for the host `alcantara`, the override file is:

```text
~/.local/share/alcantara/hammerspoon/alcantara.lua
```

The directory is `$HOST_CONFIGS/hammerspoon/`, next to the other host-local configs.

### Load order

The host override loads **after** `init.lua` loads the startup modules, and **before** it calls their `setup()` functions.

Thus the override is a good place to configure the modules that have a public config API:

- `layout`
- `lifecycle`
- `spoons`

An override can also load `status.lua`. Nothing else loads it automatically.

These modules have **no** stable runtime config API. To change them, edit their code:

- `agents`
- `keep_awake`
- `location`
- `mappings`
- `prayer`
- `wifi`
- `window-management`

### Example override

```lua
local layout = require 'layout'
local lifecycle = require 'lifecycle'
local spoons = require 'spoons'

layout.setExternalBrowserPriority { 'helium', 'firefox', 'safari' }

lifecycle.configure {
	layoutDelaySeconds = 0.25,
	locationDelaySeconds = 5,
	watchedEvents = {
		sessionDidBecomeActive = true,
		screensDidUnlock = true,
		screensDidWake = false,
		systemDidWake = true,
	},
}

spoons.configureURLDispatcher {
	default_handler = 'helium',
	url_patterns = {
		{ 'https?://meet.google.com/', 'meet' },
	},
}
```

The config watcher also watches the host-specific directory. Thus an edit to the override starts a reload automatically.

---

## Permissions and requirements

Some features need macOS permissions:

| Permission        | Use                                                                                    |
| ----------------- | -------------------------------------------------------------------------------------- |
| Accessibility     | Necessary to move and size windows, and for some automation                            |
| Location Services | Necessary for `location.lua`                                                           |
| Notifications     | Prayer times, Wi-Fi, layout, meeting mute, app start failures, and the startup message |
| Network access    | Spoon updates, reverse geocoding, and the Claude plan limits                           |

If Location Services are off, the rest of the config works. Manual status snapshots then show location errors or a degraded state.

---

## Module reference

Each section below describes one module. For the key bindings, see [`mappings.lua`](#mappingslua) and [`window-management.lua`](#window-managementlua).

## `log.lua`

A small wrapper around this logger:

```lua
hs.logger.new('ahmed', 'info')
```

Helpers:

- `log.d`, `log.df`
- `log.i`
- `log.w`, `log.wf`
- `log.e`, `log.ef`
- `log['if']`
- `log.setLevel(level)`
- `log.getLevel()`
- Level setters, for example `log.debug()`, `log.info()`, `log.warning()`

Example:

```lua
local log = require 'log'
log.setLevel 'debug'
```

---

## `utils.lua`

The shared helper module. It does these five tasks:

- Resolves app keys to the bundle IDs of installed apps.
- Reads the logical host name (`utils.hostName()`).
- Gives table helpers, for example `deepCopy()` and `deepMerge()`.
- Starts apps and opens URLs by app key.
- Watches config directories and combines the reload events into one reload.

### App resolution

At startup, `init.lua` calls `utils.setup()`. This function resolves a built-in catalog of known apps.

Known app keys:

| Group                     | App keys                                |
| ------------------------- | --------------------------------------- |
| Browsers                  | `chrome`, `firefox`, `helium`, `safari` |
| Terminals                 | `kitty`, `rex`                          |
| Chat                      | `x`, `discord`, `slack`, `imessage`     |
| Calendar, password, video | `calendar`, `1password`, `zoom`, `meet` |

Most-used helpers:

- `utils.getAppBundleID(appKey)`
- `utils.resolvePreferredBrowser(priority)`
- `utils.launchOrFocus(appKey[, opts])`
- `utils.openURL(url[, appKey])`
- `utils.deepCopy(value)`
- `utils.deepMerge(base, override)`
- `utils.hostName()`
- `utils.findCommand(name)`: the full path of a command on `utils.toolPath()`, a PATH with the Nix, Rex and Homebrew tools, or nil

### Merge behavior

`utils.deepMerge()` merges tables recursively. It replaces arrays (lists) as a whole. It does not merge them item by item.

### Debounce + reload watching

`utils.startConfigWatcher()` watches one or more directories. It reloads only when a changed file ends in one of these extensions:

- `.lua`
- `.json`
- `.jsonc`

`utils.debounce()` and `utils.cancelDebounce()` are public. They combine these events:

- Lifecycle events
- Config reload events

### Default browser preference

The shared fallback browser order:

1. `helium`
2. `firefox`
3. `safari`
4. `chrome`

`layout.lua` and `spoons.lua` both use this app-resolution layer.

---

## `layout.lua`

This module keeps the preferred browser on the **largest screen**.

### What it does

- Lists all screens.
- Selects the screen with the largest full-frame area.
- Resolves the preferred browser from app keys or bundle IDs.
- Applies a Hammerspoon layout with one rule: maximize that browser on the target screen.
- Sends a notification when the browser moves to a different screen in a multi-monitor setup.
- Watches for screen layout changes (a monitor is added, removed, or moved) and applies the layout again at once. A focus change to another screen does not start it.

### Public functions

- `layout.setup()`
- `layout.stop()`
- `layout.switchLayout()`
- `layout.getStatus()`
- `layout.buildLayout(screens)`
- `layout.setExternalBrowserPriority(priority)`
- `layout.setExternalBrowser(browser)`

### Notes

- If no browser resolves, the module does not apply a layout.
- The module moves only windows that can be maximized. Thus Picture-in-Picture windows keep their size and screen.
- `priority` can be a string or a list.
- A candidate can be an app key, for example `firefox`, or a bundle ID.
- `layout.setup()` resets the runtime state. It does **not** clear the browser priority that you set.
- `setExternalBrowserPriority()` and `setExternalBrowser()` apply the layout at once.

### Example

```lua
local layout = require 'layout'
layout.setExternalBrowserPriority { 'helium', 'firefox', 'safari' }
layout.switchLayout()
```

---

## `lifecycle.lua`

This module watches wake, unlock, and session events. After an event, it runs a refresh in two delayed phases.

### Default settings

```lua
{
	enabled = true,
	debounceSeconds = 1,
	layoutDelaySeconds = 0.5,
	locationDelaySeconds = 3,
	watchedEvents = {
		sessionDidBecomeActive = true,
		screensDidUnlock = true,
		screensDidWake = true,
		systemDidWake = true,
	},
}
```

### What a lifecycle run does

After the debounce, a run has two phases:

1. A **layout** phase, after `layoutDelaySeconds`.
2. A **location** phase, after `locationDelaySeconds`.

If a phase fails or returns `false`, the result of the run is `degraded`.

### Public functions

- `lifecycle.setup()`
- `lifecycle.stop()`
- `lifecycle.run(reason)`
- `lifecycle.schedule(reason)`
- `lifecycle.getConfig()`
- `lifecycle.getStatus()`
- `lifecycle.configure(overrides)`
- `lifecycle.setConfig(config)`
- `lifecycle.resetConfig()`

### Example

```lua
local lifecycle = require 'lifecycle'

lifecycle.configure {
	debounceSeconds = 2,
	layoutDelaySeconds = 0.25,
	locationDelaySeconds = 4,
	watchedEvents = {
		screensDidWake = false,
	},
}

lifecycle.run 'manual'
```

---

## `location.lua`

This module gets the current location, reverse geocodes it, and writes the result to a JSON file.

### Default settings

```lua
{
	outputPath = hs.fs.temporaryDirectory() .. '.location.json',
	minimumUpdateIntervalSeconds = 5,
}
```

### Startup behavior

`setup()` does these steps:

1. Checks that Location Services are available.
2. Starts location tracking with `hs.location.start()`, so that a location becomes available.
3. Schedules a startup update after 1 second.
4. Tries up to 5 times, 2 seconds apart, while no location is available.
5. Stops the tracking after a success or after the last attempt.

### Runtime behavior

`location.updateLocationData(opts)` does these steps:

- Records the reason for the request.
- Stops if Location Services are off.
- Skips an update that is not forced if the last update is less than `minimumUpdateIntervalSeconds` ago.
- Reads the current location with `hs.location.get()`.
- Reverse geocodes it with `hs.location.geocoder.lookupLocation()`.
- Writes a JSON payload to `outputPath`.
- Writes the raw location data if reverse geocoding fails.

### Public functions

- `location.setup()`
- `location.stop()`
- `location.updateLocationData(opts)`
- `location.getStatus()`
- `location.writeLocationData(data)`
- `location.reverseGeocode(loc, callback)`
- `location.sanitizeLocationResult(item)`
- `location.fallbackLocationData(loc, reason)`

### Notes

- This module has **no** runtime `configure()` API.
- `setup()` sets the settings back to `DEFAULT_SETTINGS`.
- To change the output path or the minimum update interval, edit the module.

### Manual refresh example

```lua
require('location').updateLocationData {
	force = true,
	reason = 'manual',
}
```

---

## `prayer.lua`

This module adds a menu bar item for the prayer times from `next-prayer`.

### Default settings

```lua
{
	autosaveName = 'prayer-times',
	fetchCommand = '~/.config/tmux/scripts/get-prayer',
	fetchCooldownSeconds = 300,
	fetchShell = '/bin/zsh',
	locationPath = hs.fs.temporaryDirectory() .. '.location.json',
	notificationGraceSeconds = 90,
	notificationsEnabled = true,
	refreshIntervalSeconds = 60,
	warningThresholdMinutes = 30,
}
```

### What it does

Schedule:

- Gets the schedule for the day from `get-prayer --json`. When location data is available, `get-prayer` uses Mawaqit (times for one mosque). Otherwise it uses Aladhan (calculated for a city).
- `next-prayer` owns its cache files. This module never reads them.
- Runs the fetch in the background, through a login shell. When the command exits, the module refreshes itself.
- Automatic retries for the same day wait `fetchCooldownSeconds` after the last attempt.
- The menu's `Refresh` item deletes the schedule in memory and starts a new fetch.
- Watches `$TMPDIR/.location.json`. A location change starts a new fetch.
- Refreshes every minute.

Menu bar title:

- Shows the next prayer in Arabic, without the 🕋 emoji.
- Is red when the prayer is within `warningThresholdMinutes`. `next-prayer` and `get-prayer` use the same rule.

Menu (on click):

- The header shows the location and the mosque name, when the schedule has a mosque.
- The next line shows the Hijri date, from macOS's Umm al-Qura Islamic calendar.
- Each prayer has a row with three aligned columns: the English name, the time, and the Arabic name (aligned right).
- The row of the next prayer has a check mark and a dimmed `(-hh:mm)` label with the remaining time.
- All other rows are disabled. `Refresh` is the only action.

Notification:

- A timer sends a macOS notification at the time of the next prayer. The module sends one notification per prayer.
- The title is the Arabic prayer name. The body is `حان الان وقت صلاة <prayer>`. The image is the Guidance app icon.

### Public functions

- `prayer.setup()`
- `prayer.stop()`
- `prayer.update()`
- `prayer.menu()`
- `prayer.getStatus()`

---

## `keep_awake.lua`

This module keeps the Mac awake. It has a cup in the menu bar and no menu: a click on the cup turns keep-awake on or off. The module draws the cup with `hs.canvas`, like the Caffeine spoon's: full and steaming when keep-awake is on, empty when it is off. There is no timer: keep-awake is on until a click turns it off.

### What it does

- Holds a `displayIdle` assertion with `hs.caffeinate`. That keeps the display and the system awake, like `caffeinate -di`.
- Hammerspoon holds the assertion itself, so it ends when Hammerspoon quits.

### Public functions

- `keep_awake.setup()`
- `keep_awake.stop()`
- `keep_awake.isOn()`
- `keep_awake.toggle()`: returns the new state.

---

## `agents.lua`

This module shows how much of the coding agents' plan limits is used. It has a gauge in the menu bar, and a click on it opens the menu.

### What it shows

Limits used: one row per agent, with a coloured bar and the percent used of its most-used window, drawn with `hs.canvas`. An agent that has not used any window yet says "not used yet". The submenu of a row has one bar per plan window, with the percent used and when it resets: the time for the 5-hour window, the weekday for weekly ones. A bar turns yellow at 70% used and red at 90%. The title shows the age of the oldest check.

### Limit resets

Codex can give free resets that you use when you want. When one is available, the Codex row has a green `↺`. The submenu of Codex has one item for each available reset, with its expiry. A click asks you to confirm, uses the reset through `account/rateLimitResetCredit/consume` of `codex app-server`, shows the result in a notification, and checks the Codex limits again. If the result is not clear, the next try on the same reset repeats the same request, so it cannot use a second reset.

The usage endpoint has an undocumented reset status (`?cedar_ember=1`), but it answers this module with `eligible: false` and the reason `surface`. So the Claude submenu has "Open usage settings", which opens `https://claude.ai/settings/usage`. Antigravity reports no resets.

### Plan limits

The limits come from the same sources as the usage views of each agent:

| Agent       | Source                                                                                                                           |
| ----------- | -------------------------------------------------------------------------------------------------------------------------------- |
| Claude      | `GET https://api.anthropic.com/api/oauth/usage`, with Claude Code's OAuth token from the Keychain item `Claude Code-credentials` |
| Codex       | `account/rateLimits/read` of `codex app-server`, over JSON-RPC on stdin                                                          |
| Antigravity | One `agy usage --json`. The Gemini group shows as `gemini`; the Claude and GPT group, a quota of Antigravity's own, as `agy`.    |

- The module checks every 5 minutes. The checks run in the background, so the menu shows the last numbers at once.
- Each source is checked only when its command (`security`, `codex` or `agy`) is on the PATH. The module looks for commands on `utils.toolPath()`, because Hammerspoon's own PATH has none of the Nix, Rex or Homebrew tools.
- The Claude token stays in Hammerspoon, so it never shows in a process list. The module never refreshes the token. When it has expired, the menu keeps the last numbers and says "paused until Claude Code runs". When Codex is not logged in, the menu says "not logged in" for it.
- A failed check keeps the last numbers. A window whose reset time has passed shows 0% used. An Antigravity window not used yet has no reset time, so it shows none.
- A check that does not end in 20 seconds counts as failed.

### Public functions

- `agents.setup()`
- `agents.stop()`
- `agents.refresh()`

---

## `wifi.lua`

This module watches SSID changes.

### What it does

- Keeps the current and the previous network names.
- Records the time of the last network change.
- Sends a notification when the network changes.
- Starts a location refresh with the reason `wifi`.

### Public functions

- `wifi.start()`
- `wifi.stop()`
- `wifi.getStatus()`

### Notes

- The network at start is the baseline. It does not cause a change notification.
- The location refresh is direct. `location.lua` does the rate limiting.

---

## `spoons.lua`

This module manages SpoonInstall and a small set of spoons.

### Managed spoons

- `EmmyLua`
- `URLDispatcher`

### What setup does

1. Loads `SpoonInstall`.
2. Updates the Spoon repos, and installs or updates the managed spoons.
3. Enables `EmmyLua`.
4. Makes and applies the URLDispatcher configuration.

### URLDispatcher defaults

- Zoom meeting URLs (`https://*.zoom.us/j/`) open in `zoom`.
- Old `https://nixos.wiki/...` URLs go to `https://wiki.nixos.org/...`.
- Slack redirect decoding is on.
- URLDispatcher sets itself as the system URL handler.
- The default browser comes from the configured browser, then from the default browser order. If no browser resolves, Safari is the fallback.

### Public functions

- `spoons.setup()`
- `spoons.updateSpoons()`
- `spoons.getStatus()`
- `spoons.buildURLDispatcherConfig()`
- `spoons.getURLDispatcherConfig()`
- `spoons.getEffectiveURLDispatcherConfig()`
- `spoons.configureURLDispatcher(overrides)`
- `spoons.setURLDispatcherConfig(config)`
- `spoons.resetURLDispatcherConfig()`
- `spoons.applyURLDispatcherConfig()`

### Merge behavior

`configureURLDispatcher()` merges into the current config.

For these list fields, it puts the new items before the defaults. It does not replace the defaults:

- `url_patterns`
- `url_redir_decoders`

To replace the full config, use `setURLDispatcherConfig()`.

### Example

```lua
require('spoons').configureURLDispatcher {
	default_handler = 'helium',
	url_patterns = {
		{ 'https?://meet.google.com/', 'meet' },
	},
}
```

---

## `mappings.lua`

This module sets the global hotkeys, the modal launcher layers, and meeting mute.

### Default global hotkeys

| Shortcut | Action                                 |
| -------- | -------------------------------------- |
| `⌥⌘R`    | Reload Hammerspoon                     |
| `F10`    | Open the Hammerspoon console           |
| `§`      | Toggle mute in a supported meeting app |

### Hyper key

The modal layers use this Hyper key:

```lua
{ 'shift', 'ctrl', 'alt', 'cmd' }
```

### Layers

#### `Hyper + B` — browse

| Key   | Action                        |
| ----- | ----------------------------- |
| `m`   | Fastmail                      |
| `r`   | Reddit                        |
| `h`   | Raycast Hacker News extension |
| `f`   | Facebook                      |
| `y`   | YouTube                       |
| `x`   | X                             |
| `c`   | GitHub                        |
| `Esc` | Cancel                        |

#### `Hyper + O` — open

| Key   | Action          |
| ----- | --------------- |
| `1`   | 1Password       |
| `g`   | Google Chrome   |
| `b`   | Helium          |
| `s`   | Slack           |
| `m`   | Messages        |
| `t`   | Rex             |
| `c`   | Notion Calendar |
| `z`   | Zoom            |
| `d`   | Discord         |
| `Esc` | Cancel          |

### Overlay behavior

When a layer opens, a small overlay on the active screen shows the keys of the layer. The overlay closes when the layer closes.

### Meeting mute behavior

The meeting mute hotkey does these steps:

1. Selects the frontmost app if it is a supported meeting app. Otherwise it selects a supported meeting app that runs.
2. Activates that app.
3. Waits `activationDelaySeconds` (default `0.2`).
4. Sends the keystroke for that app.
5. Optionally activates the app that was frontmost before (`restorePreviousApp`, off by default).

Default keystrokes:

| App key | Keystroke |
| ------- | --------- |
| `zoom`  | `⌘⇧A`     |
| `meet`  | `⌘D`      |

### Notes

- `setup()` sets the settings back to `DEFAULT_SETTINGS`.
- There is no runtime `configure()` API.
- For a permanent change, edit the module.

---

## `window-management.lua`

This module sets up grid-based window management. The grid is `12x12`, with no margins.

### Grid UI defaults

- Font: `PragmataPro VF Mono`
- Text size: `24`

### Shortcut behavior

Each direction shortcut cycles through related sizes for the focused window. Press the same shortcut again within 2 seconds to go to the next size. After the last size, the cycle starts again on the next screen.

### Shortcuts

| Shortcut | Action                                         |
| -------- | ---------------------------------------------- |
| `⌥⌘↑`    | top half → top third → top two-thirds          |
| `⌥⌘→`    | right half → right third → right two-thirds    |
| `⌥⌘↓`    | bottom half → bottom third → bottom two-thirds |
| `⌥⌘←`    | left half → left third → left two-thirds       |
| `⌥⌘C`    | centered big → centered small                  |
| `⌥⌘F`    | fullscreen                                     |
| `⌃⌥⌘←`   | move focused window one screen west            |
| `⌃⌥⌘→`   | move focused window one screen east            |

---

## `status.lua`

A snapshot and logging helper that you use manually.

`init.lua` does **not** load it. It has **no** menu bar item, **no** timer, and it logs **nothing** automatically.

Load it from the Hammerspoon console when you want a runtime snapshot.

### What it includes

A snapshot has:

- The host name
- The `layout` status
- The `lifecycle` status
- The `location` status
- The `prayer` status
- The `wifi` status
- The `spoons` status
- The current log level
- A short `summary` block for lifecycle, location, prayer, URLDispatcher, and Wi-Fi

### Public functions

- `status.snapshot()`
- `status.log([snapshot])`
- `status.getStatus()`
- `status.clear()`

### Behavior

- `status.snapshot()` makes a new snapshot and keeps it.
- `status.log()` prints the snapshot that you give it. Without an argument, it prints the last kept snapshot. If there is none, it makes a new one.
- `status.getStatus()` returns a small table with `hasSnapshot` and `lastLoggedAt`.
- `status.clear()` deletes the kept snapshot.

### Examples

```lua
local status = require 'status'
status.log()
```

```lua
local status = require 'status'
local snapshot = status.snapshot()
print(hs.inspect.inspect(snapshot))
```

```lua
require('status').getStatus()
```

---

## Development support

### LuaLS

`.luarc.jsonc` configures LuaLS:

- Runtime: Lua 5.4
- Globals: `hs`, `spoon`
- `checkThirdParty = false`
- EmmyLua annotations from `Spoons/EmmyLua.spoon/annotations`

Thus the editor support is better after SpoonInstall installs the spoons.

### Tests

`prayer.lua` has a Lua 5.4 suite and a live E2E test. For the commands, see [Hammerspoon prayer module](../../tests/README.md#hammerspoon-prayer-module).

`agents.lua` has a Lua 5.4 suite for its parsing and formatting. See [Hammerspoon agents module](../../tests/README.md#hammerspoon-agents-module).

### Ignored/generated files

`.gitignore` ignores:

- `.DS_Store`
- `Spoons/`, except `Spoons/SpoonInstall.spoon/`

The host override is in the external `~/.local/share/.../hammerspoon/` directory, not in this folder.

---

## Useful console snippets

### Reload config

```lua
hs.reload()
```

### Show module status

```lua
require('layout').getStatus()
require('lifecycle').getStatus()
require('location').getStatus()
require('wifi').getStatus()
require('spoons').getStatus()
```

### Run lifecycle now

```lua
require('lifecycle').run 'manual'
```

### Apply layout now

```lua
require('layout').switchLayout()
```

### Refresh location now

```lua
require('location').updateLocationData { force = true, reason = 'manual' }
```

### Log a runtime snapshot

```lua
local status = require 'status'
status.log()
```

### Capture a snapshot without printing it

```lua
local status = require 'status'
status.snapshot()
```

### Change preferred browser at runtime

```lua
require('layout').setExternalBrowserPriority { 'helium', 'firefox', 'safari' }
```

---

## Troubleshooting

### The browser is not moving to the expected display

Check these items:

- The preferred browser is installed and resolves.
- The output of `require('layout').getStatus()`.
- Hammerspoon sees more than one screen.
- The configured app key maps to a real bundle ID.

### Location never updates

Check these items:

- Hammerspoon has the macOS Location Services permission.
- `hs.location.servicesEnabled()` returns true.
- The output path in `require('location').getStatus().outputPath`.
- The minimum update interval does not skip the updates.

### Manual status output shows an error or degraded state

Look at this output:

```lua
local status = require 'status'
status.log()
require('location').getStatus()
require('lifecycle').getStatus()
```

### URLDispatcher rules are not taking effect

Check these items:

- `URLDispatcher` installed correctly.
- The output of `require('spoons').getStatus()`.
- The target app key resolves to an installed app.
- You used the correct function: `configureURLDispatcher()` merges, `setURLDispatcherConfig()` replaces.

### Hotkeys do nothing

Check these items:

- Hammerspoon has the Accessibility permission.
- No other app captures the shortcut.
- The target app of the action is installed.

---

## Design notes

- **Debounce only where it is necessary.** Config reloads, lifecycle wake and unlock events, and prayer location-file changes have a debounce. Layout changes and Wi-Fi location refreshes are direct.
- **Location updates have a rate limit, not a queue.** `location.lua` skips ordinary refreshes within a minimum interval. There is no separate scheduling layer.
- **Status inspection is manual.** `status.lua` is not part of startup and has no UI. It prints a snapshot only when you load it and call it.
- **Host overrides are outside the repo.** This keeps the shared config separate from changes for one machine.
- **App resolution is in one place**, `utils.lua`. Layout, launcher actions, meeting mute, and URL dispatch all use the same app keys.
