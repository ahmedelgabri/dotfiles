# next-prayer

A CLI tool that displays the next Islamic prayer time. Designed to run inside a tmux status bar but works standalone too. When 30 minutes or less remain before the prayer, the line is red: tmux style codes when `$TMUX` is set, ANSI escapes otherwise.

Supports two data sources:

- **[Mawaqit](https://mawaqit.net/)** — mosque-specific prayer times (requires an account)
- **[Aladhan](https://aladhan.com/)** — city-level calculated prayer times (public API, no account needed)

## Prerequisites

- **Mawaqit**: a free account at [mawaqit.net](https://mawaqit.net/). Username and password are needed for API access.
- **Aladhan**: no account required.
- **Local builds**: Go 1.24+.

## Configuration

Configuration lives at `$XDG_CONFIG_HOME/prayer-times/config.toml` (typically `~/.config/prayer-times/config.toml`).

Both `[mawaqit]` and `[aladhan]` sections should be populated so either source can be used depending on whether location data is available.

```toml
[mawaqit]
# Username and password are best set via MAWAQIT_USERNAME / MAWAQIT_PASSWORD
# environment variables to keep credentials out of the config file.
latitude = 52.3676
longitude = 4.9041
mosque = "amsterdam-blue-mosque"

[aladhan]
city = "Amsterdam"
country = "NL"
method = 12
tune = "0,-18,0,0,0,0,0,12,0"
```

### Resolution order

Most configurable values resolve in this order:

1. **CLI flag** (highest priority)
2. **Config file**
3. **Environment variable**

Required values still cause the command to exit with an error when unresolved. Mawaqit requires username, password, latitude, longitude, and mosque; Aladhan requires city, country, and method. `tune` and the Mawaqit `--city`/`--country` cache-key flags are optional.

### Environment variables

| Variable            | Description                      |
| ------------------- | -------------------------------- |
| `MAWAQIT_USERNAME`  | Mawaqit account username         |
| `MAWAQIT_PASSWORD`  | Mawaqit account password         |
| `MAWAQIT_LATITUDE`  | Latitude for mosque search       |
| `MAWAQIT_LONGITUDE` | Longitude for mosque search      |
| `ALADHAN_CITY`      | City for prayer time calculation |
| `ALADHAN_COUNTRY`   | Country name or code             |
| `ALADHAN_METHOD`    | Calculation method number        |
| `ALADHAN_TUNE`      | Prayer time tuning offsets       |

## Mosque selection

Mawaqit returns multiple mosques near the given coordinates. The `mosque` config field (or `--mosque` flag) selects which one to use. It is matched against several fields in the following order:

1. **Exact UUID** — e.g. `"594fd1c6-7a3c-4489-a693-b40cbb07510f"`
2. **Exact slug** — e.g. `"amsterdam-blue-mosque"`
3. **Substring match** against `name`, `label`, and `associationName` — e.g. `"Blue Mosque"` or `"المسجد الأزرق"`

Substring matching is case-insensitive and Unicode-normalized (NFC) so Arabic and other non-Latin names work reliably regardless of encoding form.

If the substring matches multiple mosques, the tool errors with a list of the ambiguous matches (including UUIDs and slugs) so you can pick a more specific value.

### Finding your mosque

Use `--list-mosques` to discover mosques near a location:

```
$ next-prayer mawaqit --list-mosques --latitude 52.3676 --longitude 4.9041

Mosques near 52.3676, 4.9041:

  Name:    Amsterdam Blue Mosque
  Slug:    amsterdam-blue-mosque
  UUID:    594fd1c6-7a3c-4489-a693-b40cbb07510f
  Dist:    850m
  Address: Keizersgracht 123, Amsterdam, Netherlands
```

Copy the `Name`, `Slug`, or `UUID` into your config file.

## CLI usage

```
Usage
    $ next-prayer <command> [options]

Commands
    mawaqit     Get prayer times from Mawaqit
    aladhan     Get prayer times from Aladhan

Options
    --version   Print the CLI version
    --help      Print help
```

### Mawaqit

```
$ next-prayer mawaqit [options]

Options
    --username       Mawaqit username
    --password       Mawaqit password
    --latitude       Latitude
    --longitude      Longitude
    --city           City (for cache keying)
    --country        Country (for cache keying)
    --mosque         Mosque name, label, slug, associationName, or UUID
    --list-mosques   List nearby mosques and exit
    --json           Print today's full schedule as JSON
    --config         Config file path override
    --help           Print help
```

Example:

```bash
next-prayer mawaqit --latitude 52.3676 --longitude 4.9041
```

### Aladhan

```
$ next-prayer aladhan [options]

Options
    --city      City name
    --country   Country name or code
    --method    Calculation method
    --tune      Prayer time tuning
    --json      Print today's full schedule as JSON
    --config    Config file path override
    --help      Print help
```

Example:

```bash
next-prayer aladhan --city Amsterdam --country NL --method 3
```

### JSON output

Both commands accept `--json`, which prints today's full schedule as a single JSON object on stdout instead of the formatted next-prayer line:

```json
{
	"source": "mawaqit",
	"date": "2026-08-01",
	"timings": {
		"fajr": "04:30",
		"dhuhr": "13:36",
		"asr": "17:47",
		"maghrib": "21:24",
		"isha": "23:07"
	},
	"mosque": {"name": "..."}
}
```

`source` is `mawaqit` or `aladhan`, `date` is `YYYY-MM-DD`, and `mosque` is present only for Mawaqit. This is the stable machine-readable interface for external consumers; the on-disk cache files are private and their naming may change.

### Aladhan calculation methods

The `method` field corresponds to a calculation method from the [Aladhan API](https://aladhan.com/prayer-times-api#GetCalendarByCitys). Common values:

| Method | Organization                                        |
| ------ | --------------------------------------------------- |
| 1      | University of Islamic Sciences, Karachi             |
| 2      | Islamic Society of North America (ISNA)             |
| 3      | Muslim World League                                 |
| 4      | Umm Al-Qura University, Makkah                      |
| 5      | Egyptian General Authority of Survey                |
| 12     | UOIF (Union des Organisations Islamiques de France) |

## Caching

Prayer times are cached daily in `$TMPDIR` to avoid repeated API calls. The cache key includes the source, source-specific request parameters, mosque (Mawaqit only), location, and date, so the cache is automatically invalidated when:

- A new day starts
- The user's coordinates change
- The data source or selected mosque changes
- The Aladhan calculation method or tuning changes

Cache files are named `.prayer-<source>[_v-<parameters-hash>][_<mosque>][_<city>_<country>]_<DD-MM-YYYY>.json`, with empty parts omitted. Mawaqit cache files also include selected mosque metadata. A cached file whose timings fail validation is treated as a cache miss and refetched.

The cache file naming is an internal detail of this tool. External consumers such as the Hammerspoon `prayer.lua` menubar module use the `--json` output (via `get-prayer --json`) to get the day's schedule, the mosque metadata, and everything needed for notifications, instead of reading the cache files.

## tmux integration

The companion script `get-prayer` is designed to be called from `tmux.conf`, and the Hammerspoon menubar module invokes it with `--json` to get its schedule:

```tmux
set -g status-right "#(~/.config/tmux/scripts/get-prayer)"
```

`get-prayer` reads location data from `$TMPDIR/.location.json` (written by [Hammerspoon](https://www.hammerspoon.org/)) and decides which source to use:

- **Location available** → uses Mawaqit with the current latitude and longitude
- **Location unavailable, or the Mawaqit call fails** → falls back to Aladhan using values from the config file

This means prayer times update automatically when:

- tmux refreshes its status bar (controlled by `status-interval`)
- The location changes (Hammerspoon writes new coordinates, the cache key changes, and either the next tmux refresh or the menubar fallback fetches fresh data)

## Building

Build from the repository root:

```bash
nix build .#next-prayer
```

## Testing

Local tests require Go 1.24+. From the repository root, enter the Go shell and run the offline suite:

```bash
nix develop .#go
cd nix/pkgs/next-prayer
go test -race -count=1 -coverprofile=coverage.out ./...
go vet ./...
```

The offline tests cover provider validation, HTTP requests and failures, mosque matching, configuration precedence, caching, JSON output, and CLI exit codes. HTTP integration tests use local servers. CLI tests build the real executable, isolate its config and cache directories, and block external API access. The existing `next-prayer` Nix check runs these tests during the package build.

Open the offline coverage report with `go tool cover -html=coverage.out`. CLI subprocess execution is not included in `go test`'s statement coverage, so the main package's percentage does not reflect its subprocess tests.

### Live end-to-end tests

Export `MAWAQIT_USERNAME` and `MAWAQIT_PASSWORD` through your usual secret-management workflow, then run:

```bash
go test -tags=e2e -run '^TestLiveCLI$' -count=1 -timeout=3m ./cmd/next-prayer
```

This suite calls the real Aladhan and Mawaqit APIs using Amsterdam as a test location. It discovers a mosque through `--list-mosques`, fetches JSON schedules with fresh caches, validates the selected mosque and prayer times, and checks cached JSON and text output with network access blocked. It does not mock API responses or read your normal config or cache. Credentials stay in the child process environment, not command arguments or fixtures, and failure messages redact them.

Live tests require both credentials and network access. They fail when either is unavailable and run separately from the offline suite and sandboxed Nix checks. `-count=1` prevents Go from reusing a previous test result.
