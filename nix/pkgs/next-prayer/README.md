# next-prayer

`next-prayer` is a CLI tool that shows the time of the next Islamic prayer. It is made for the tmux status bar, but you can also use it on its own.

When 30 minutes or less remain before the prayer, the line is red. Inside tmux (`$TMUX` is set), the tool uses tmux style codes. In other terminals, it uses ANSI escapes.

The tool has two data sources:

| Source                              | Prayer times                | Account                    |
| ----------------------------------- | --------------------------- | -------------------------- |
| **[Mawaqit](https://mawaqit.net/)** | the times of one mosque     | Necessary                  |
| **[Aladhan](https://aladhan.com/)** | times calculated for a city | Not necessary (public API) |

## Prerequisites

- **Mawaqit**: a free account at [mawaqit.net](https://mawaqit.net/). The API needs the username and password.
- **Aladhan**: no account.
- **Local builds**: Go 1.24 or later.

## Configuration

The configuration file is `$XDG_CONFIG_HOME/prayer-times/config.toml`. Usually this is `~/.config/prayer-times/config.toml`.

Fill in both the `[mawaqit]` and the `[aladhan]` sections. Then the tool can use either source, depending on whether location data is available.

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

The tool looks for most values in this order:

1. **CLI flag** (highest priority)
2. **Config file**
3. **Environment variable**

If a required value is not found, the command stops with an error.

| Source  | Required values                                 | Optional values                                     |
| ------- | ----------------------------------------------- | --------------------------------------------------- |
| Mawaqit | username, password, latitude, longitude, mosque | the `--city` and `--country` flags (cache key only) |
| Aladhan | city, country, method                           | `tune`                                              |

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

Mawaqit returns many mosques near the coordinates. The `mosque` config field, or the `--mosque` flag, selects one of them. The tool compares the value with these fields, in this order:

1. **Exact UUID**, for example `"594fd1c6-7a3c-4489-a693-b40cbb07510f"`
2. **Exact slug**, for example `"amsterdam-blue-mosque"`
3. **Part of** `name`, `label`, or `associationName`, for example `"Blue Mosque"` or `"المسجد الأزرق"`

The part match ignores letter case. It also applies Unicode normalization (NFC), so Arabic and other non-Latin names match in all encoding forms.

If the part match finds more than one mosque, the tool stops with an error. The error lists the matching mosques with their UUIDs and slugs, so you can select a more specific value.

### Finding your mosque

To find mosques near a location, use `--list-mosques`:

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

Both commands accept `--json`. With `--json`, the tool prints the full schedule for today as one JSON object on stdout. It does not print the usual next-prayer line.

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

| Field     | Value                                 |
| --------- | ------------------------------------- |
| `source`  | `mawaqit` or `aladhan`                |
| `date`    | `YYYY-MM-DD`                          |
| `timings` | the five prayer times                 |
| `mosque`  | the selected mosque, for Mawaqit only |

The JSON output is the stable interface for other programs. The cache files are private, and their names can change.

### Aladhan calculation methods

The `method` field is a calculation method of the [Aladhan API](https://aladhan.com/prayer-times-api#GetCalendarByCitys). Common values:

| Method | Organization                                        |
| ------ | --------------------------------------------------- |
| 1      | University of Islamic Sciences, Karachi             |
| 2      | Islamic Society of North America (ISNA)             |
| 3      | Muslim World League                                 |
| 4      | Umm Al-Qura University, Makkah                      |
| 5      | Egyptian General Authority of Survey                |
| 12     | UOIF (Union des Organisations Islamiques de France) |

## Caching

The tool keeps the prayer times of each day in a cache file in `$TMPDIR`, so it does not call the API again and again. The cache key contains:

- the source
- the request parameters of the source
- the mosque (Mawaqit only)
- the location
- the date

Thus the tool gets new data when:

- a new day starts
- your coordinates change
- the data source or the selected mosque changes
- the Aladhan calculation method or tuning changes

The cache file name is `.prayer-<source>[_v-<parameters-hash>][_<mosque>][_<city>_<country>]_<DD-MM-YYYY>.json`. Empty parts are not included. Mawaqit cache files also keep data about the selected mosque. If the timings in a cache file are not valid, the tool ignores the file and gets the data again.

The cache file name is internal to this tool. Other programs must not read the cache files. For example, the Hammerspoon `prayer.lua` menubar module runs `get-prayer --json`. This gives it the schedule of the day, the mosque data, and all that it needs for notifications.

## tmux integration

`tmux.conf` calls the `get-prayer` script. The Hammerspoon menubar module calls it with `--json` to get its schedule.

```tmux
set -g status-right "#(~/.config/tmux/scripts/get-prayer)"
```

`get-prayer` reads location data from `$TMPDIR/.location.json`. [Hammerspoon](https://www.hammerspoon.org/) writes this file. The script then selects the source:

| Condition                                   | Source                                           |
| ------------------------------------------- | ------------------------------------------------ |
| Location data is available                  | Mawaqit, with the current latitude and longitude |
| No location data, or the Mawaqit call fails | Aladhan, with the values from the config file    |

Thus the prayer times update automatically when:

- tmux refreshes its status bar (`status-interval` sets how often).
- The location changes. Hammerspoon writes the new coordinates, and the cache key changes. Then the next tmux refresh or the menubar fallback gets new data.

## Building

From the repository root, run:

```bash
nix build .#next-prayer
```

## Testing

The local tests need Go 1.24 or later. From the repository root, open the Go shell and run the offline tests:

```bash
nix develop .#go
cd nix/pkgs/next-prayer
go test -race -count=1 -coverprofile=coverage.out ./...
go vet ./...
```

The offline tests cover:

- provider validation
- HTTP requests and failures
- mosque matching
- configuration precedence
- caching
- JSON output
- CLI exit codes

The HTTP integration tests use local servers. The CLI tests build the real executable, keep its config and cache directories separate, and block access to the external APIs. The `next-prayer` Nix check runs these tests when it builds the package.

To open the offline coverage report, run `go tool cover -html=coverage.out`. `go test` does not count the CLI subprocesses in its statement coverage. Thus the percentage for the main package does not include its subprocess tests.

### Live end-to-end tests

Export `MAWAQIT_USERNAME` and `MAWAQIT_PASSWORD` with your usual secret-management workflow. Then run:

```bash
go test -tags=e2e -run '^TestLiveCLI$' -count=1 -timeout=3m ./cmd/next-prayer
```

These tests call the real Aladhan and Mawaqit APIs. They use Amsterdam as the test location. The tests:

1. find a mosque with `--list-mosques`
2. get the JSON schedules with empty caches
3. check the selected mosque and the prayer times
4. check the cached JSON and text output, with network access blocked

The tests do not mock API responses. They do not read your usual config or cache. The credentials stay in the environment of the child process. They are not in command arguments or fixtures, and failure messages hide them.

The live tests need both credentials and network access. If either is missing, the tests fail. They run separately from the offline tests and from the Nix checks, which run in a sandbox. `-count=1` stops Go from using a previous test result again.
