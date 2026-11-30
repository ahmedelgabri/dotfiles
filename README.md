# ~ 🍭 ~

[![built with nix](https://builtwithnix.org/badge.svg)](https://builtwithnix.org)

A Nix-flake-powered personal workstation setup for Unix machines.

This repository is the single source of truth for most of my system configuration: operating system settings, packages, shell, editor, terminal, automation, mail, and day-to-day development tooling. The main target is Apple Silicon macOS using [nix-darwin][nix-darwin] + [Home Manager][home-manager], with an experimental [NixOS][nix] host as well.

It is a personal setup first, but the structure is meant to stay reusable: hosts are composed from small feature modules, app configs live in [config/](./config/), and new machines can be bootstrapped with a single `nix run` command.

![screenshot](./screenshot.png)

> Font is [Pragmata Pro](https://fsd.it/shop/fonts/pragmatapro/), theme is [my own](./config/nvim/colors/plain.lua) fork of [vim-colors-plain](https://github.com/andreypopp/vim-colors-plain), Terminal is Rex.

> [!NOTE]
>
> `Pragmata Pro` is a commercial font and is **not** bundled with this repo. By default, this flake expects the `PragmataPro.zip` and `PragmataPro-Variable.zip` archives in the Nix store. Bootstrap accepts `--without-pragmatapro` to skip them for that run. See [Font prerequisite](#2-font-prerequisite).

## What this repo manages

The repo is split between reusable Nix modules in [nix/](./nix/) and checked-in application configuration in [config/](./config/). In practice it manages:

| Area                    | What is configured here                                                                                                       |
| ----------------------- | ----------------------------------------------------------------------------------------------------------------------------- |
| System management       | Nix, flake-parts, Home Manager, nix-darwin, host definitions, overlays, and small custom packages                             |
| Shell and terminal      | Zsh, tmux, Rex, Kitty, the [`mx`](./nix/pkgs/mx/README.md) session launcher, direnv, zoxide, eza, fzf, bat, ripgrep, and Yazi |
| Editor and coding tools | Neovim, formatters, language servers, and Node/Bun/Python/Go/Rust tooling                                                     |
| Source control          | Git, Jujutsu, gh, tig, and delta                                                                                              |
| macOS automation        | Hammerspoon, Karabiner-Elements, SketchyBar, system defaults, and window management                                           |
| Mail and communication  | aerc, isync/mbsync, msmtp, and pass                                                                                           |
| Browser                 | [Violentmonkey userscripts and Stylus userstyles](./config/userscripts/README.md), served on localhost                        |
| Notes and media         | zk, markdown-oxide, qmd, [Neovim notes workflow](./config/nvim/lua/_/notes/README.md), mpv, and yt-dlp                        |
| AI / agent tooling      | Claude, Pi, Codex, `sb`, the [`zh`](./nix/pkgs/zh/README.md) agent shell history, and related llm-agents tooling/config       |

Codex defaults are symlinked from [config/codex/config.toml](./config/codex/config.toml) to `/etc/codex/config.toml`. Hooks and themes remain in `~/.config/codex`, and Codex can write per-user settings to `~/.config/codex/config.toml`. Nix generates `hooks.json` with the absolute paths of the repository info and resume hooks; rebuild after editing the hook template.

Pi's [configuration](./config/pi/README.md) covers native tools, display settings, and model setup. Its [extensions](./config/pi/agent/extensions/README.md) each live in a directory with an `index.ts` entrypoint. The [`/simplify`](./config/pi/agent/extensions/simplify/README.md) command runs four parallel cleanup reviewers over the codebase and sends their findings to the current agent to apply fixes.

Agent [skills](./config/agents/README.md) shared by Claude, Pi, and Codex live in `config/agents/skills`. Skills for a single harness live in `config/<harness>/skills`.

## Supported targets

These are the targets currently represented in the flake:

| System           | Status                                               | Hosts                                                                          |
| ---------------- | ---------------------------------------------------- | ------------------------------------------------------------------------------ |
| `aarch64-darwin` | Primary target, actively used on Apple Silicon macOS | [rocket](./nix/parts/hosts/rocket/), [alcantara](./nix/parts/hosts/alcantara/) |
| `x86_64-linux`   | Experimental NixOS host                              | [nixos](./nix/parts/hosts/nixos/)                                              |

If you do not pass a host during bootstrap, the scripts default to `$(hostname -s)`.

## Repository layout

The repo is organized around a small number of top-level directories:

| Path                       | Purpose                                                                                                                          |
| -------------------------- | -------------------------------------------------------------------------------------------------------------------------------- |
| [config/](./config/)       | Checked-in application configs for Neovim, tmux, git, Rex, Kitty, Yazi, aerc, Hammerspoon, Karabiner, Claude/Pi config, and more |
| [nix/](./nix/)             | Flake composition, reusable modules, host definitions, overlays, custom packages, and encrypted/private files                    |
| [scripts/](./scripts/)     | Bootstrap, `doctor`, and `test-bootstrap` scripts packaged as flake apps; see [scripts](./scripts/README.md)                     |
| [tests/](./tests/)         | Offline checks run by `nix flake check` and live E2E tests; see [tests](./tests/README.md)                                       |
| [templates/](./templates/) | Small flake templates for starting new projects                                                                                  |

Inside [nix/](./nix/), the interesting pieces are:

| Path                                                     | Purpose                                                                                                                                 |
| -------------------------------------------------------- | --------------------------------------------------------------------------------------------------------------------------------------- |
| [nix/parts/flake/](./nix/parts/flake/)                   | Flake-parts imports, the feature list every host enables, and the host builders                                                         |
| [nix/parts/hosts/](./nix/parts/hosts/)                   | Per-machine host definitions                                                                                                            |
| [nix/parts/modules/base/](./nix/parts/modules/base/)     | Identity, user, and Home Manager options shared by every host                                                                           |
| [nix/parts/modules/shared/](./nix/parts/modules/shared/) | Reusable features such as `shell`, `git`, `vim`, `mail`, `yazi`, `ai`, `node`, and `python`                                             |
| [nix/parts/modules/darwin/](./nix/parts/modules/darwin/) | macOS-only modules such as defaults, Hammerspoon, Karabiner, and SketchyBar                                                             |
| [nix/parts/outputs/](./nix/parts/outputs/)               | Flake outputs like apps, packages, checks, templates, overlays, formatter, and dev shells; see [outputs](./nix/parts/outputs/README.md) |
| [nix/pkgs/](./nix/pkgs/)                                 | Small custom packages and overrides used by the configuration                                                                           |
| [nix/secrets/](./nix/secrets/)                           | age-encrypted or private inputs used by the setup                                                                                       |

The overall pattern is simple: every host enables one shared feature list (`commonFeatures` in [`nix/parts/flake/lib.nix`](./nix/parts/flake/lib.nix)) with features such as `shell`, `git`, `vim`, `mail`, and `ai`; darwin hosts also get `defaults`. The flake wires in the matching system and Home Manager modules automatically. A host file supplies only its own settings through [`mk-host.nix`](./nix/parts/hosts/mk-host.nix).

## Installation

### 1. Install Nix

I use the new Nix installer:

> [!WARNING]
>
> Before installing, check the [`quirks`](https://github.com/NixOS/nix-installer/blob/main/docs/quirks.md) section.

```bash
curl --proto '=https' --tlsv1.2 -sSfL https://artifacts.nixos.org/nix-installer | sh -s -- install
```

### 2. Font prerequisite

This setup installs `Pragmata Pro` through a custom Nix package that uses `requireFile`. If you own the font, add both archives (static and variable) to the Nix store before the first rebuild:

```bash
nix-store --add-fixed sha256 /path/to/PragmataPro.zip
nix-store --add-fixed sha256 /path/to/PragmataPro-Variable.zip
```

To bootstrap before importing the archive, skip the font for that invocation:

```bash
nix --experimental-features 'nix-command flakes' run 'github:ahmedelgabri/dotfiles' -- alcantara --without-pragmatapro
```

Pragmata Pro remains enabled by default. The flag selects the `<host>-without-pragmatapro` configuration without editing the checkout or saving a preference. A later bootstrap or rebuild using the normal host includes the font again and requires the archive. Other fonts remain installed.

### 3. Bootstrap a machine

Run the repo directly from GitHub:

```bash
nix --experimental-features 'nix-command flakes' run 'github:ahmedelgabri/dotfiles' -- <host>
```

> [!IMPORTANT]
>
> The value after `--` is the host name consumed by the bootstrap app, not a flake reference like `.#rocket`.

The host is the flake attribute (e.g. `rocket`), independent of the machine's current hostname — MDM-managed machines may be renamed at any time. If omitted, it falls back to `$(hostname -s)`, so on such machines pass the host explicitly.

Examples:

```bash
# macOS hosts
nix --experimental-features 'nix-command flakes' run 'github:ahmedelgabri/dotfiles' -- rocket
nix --experimental-features 'nix-command flakes' run 'github:ahmedelgabri/dotfiles' -- alcantara

# NixOS host
nix --experimental-features 'nix-command flakes' run 'github:ahmedelgabri/dotfiles' -- nixos
```

On the first run, the bootstrap app:

| Step | What happens                                          |
| ---- | ----------------------------------------------------- |
| 1    | Uses the flake source it was launched from            |
| 2    | Applies the selected host configuration               |
| 3    | Clones the repo into `~/.dotfiles` for later rebuilds |
| 4    | Reuses the local clone on subsequent runs             |
| 5    | Runs `doctor` to list the setup still left to do      |

Platform-specific behavior:

| Platform                 | Behavior                                                                                                                                                                                                                                    |
| ------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| macOS (`aarch64-darwin`) | Installs Xcode Command Line Tools if missing, installs Rosetta when needed, moves the Nix installer's `/etc/nix/nix.conf` to `nix.conf.before-nix-darwin` (nix-darwin refuses to overwrite it), then switches the system using `nix-darwin` |
| Linux (`x86_64-linux`)   | Expects `nixos-rebuild` to exist already, then switches the system using `nixos-rebuild`                                                                                                                                                    |

#### Checking what is left

SSH keys, GPG keys and the `pass` store are set up by hand afterwards. Run `nix run ~/.dotfiles#doctor` to see what is still missing; see [scripts](./scripts/README.md#doctor) for what it checks.

### 4. Rebuild after the first install

Once the repo is cloned locally, rebuild from `~/.dotfiles`.

#### macOS

```bash
cd ~/.dotfiles
nixup # helper for `nix flake update` that also refreshes the pi extension type pins
nixsw # helper for `darwin-rebuild switch --flake .#<host>`
```

Equivalent manual command:

```bash
darwin-rebuild switch --flake ~/.dotfiles#<host>
```

#### NixOS

```bash
cd ~/.dotfiles
nixup # optional helper for `nix flake update`
sudo nixos-rebuild switch --flake .#nixos
```

## Homebrew on macOS

I still use [Homebrew][homebrew] mainly for GUI apps.

Nix and/or Home Manager support for GUI applications on macOS is still a bit awkward, especially around symlinking into `Applications/`. Homebrew is still managed declaratively here, but it is installed and controlled through [`nix-homebrew`][nix-homebrew] rather than manually.

It also covers a few macOS-only dependencies that are awkward to source through Nix alone, such as `Tart`, which backs the `sb` sandbox helper.

Each macOS host trusts its configured `homebrew.taps` through `nix-homebrew.trust.taps`, without disabling Homebrew's trust checks. The AI module declares `openai/tools` for Tart on both hosts; only `rocket` adds the JetBrains and Docker taps. Removing a tap from the configuration does not revoke its trust; use `brew untrust <tap>` to revoke it.

## Machine-local configuration

Not everything belongs in Git. This repo intentionally keeps some values outside of the tracked tree and loads them from a host-specific location.

Home Manager sets a per-host config directory under `${XDG_DATA_HOME}`, and in my shell that path is exposed as `$HOST_CONFIGS`.

In practice this usually means something like:

```text
$HOST_CONFIGS = ~/.local/share/<host>
```

Useful files to create there:

| Path                                   | Purpose                                                                                                                                                                                                                        | Example                                            |
| -------------------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ | -------------------------------------------------- |
| `$HOST_CONFIGS/zshrc`                  | Machine-local shell setup; tokens live in the keychain (`secret set <name>`) and are exported as lookups, never literals                                                                                                       | `export GITHUB_TOKEN="$(secret get github-token)"` |
| `$HOST_CONFIGS/gitconfig`              | Local Git settings that should not be committed, especially GPG signing details                                                                                                                                                | `[user] signingkey =`                              |
| `$HOST_CONFIGS/hammerspoon/<host>.lua` | Machine-specific Hammerspoon extras loaded alongside the checked-in config in [config/.hammerspoon/](./config/.hammerspoon/); `<host>` is the logical host name read from `~/.local/share/host-name`, not the machine hostname | Host-specific Lua config                           |
| `$HOST_CONFIGS/tmux.conf`              | Machine-local tmux settings, sourced at the end of the checked-in `tmux.conf`                                                                                                                                                  | Host-specific key bindings                         |
| `$HOST_CONFIGS/nvimrc.lua`             | Machine-local Neovim overrides, sourced at the end of the checked-in `init.lua`                                                                                                                                                | Host-specific options                              |
| `$HOST_CONFIGS/snippets`               | Machine-local snippets in VS Code format, loaded by LuaSnip                                                                                                                                                                    | Private snippets                                   |
| `$HOST_CONFIGS/mx/sessions/<name>.lua` | Host-local `mx` session definitions (win over `~/.config/mx/sessions/`); see [nix/pkgs/mx/README.md](./nix/pkgs/mx/README.md)                                                                                                  | Private session                                    |

If you want GitHub to show commits as **Verified**, the email on the commit, the email on GitHub, and the email attached to the public key all need to match.

Also remember to:

- generate SSH keys
- import or create your GPG keys
- upload the public GPG key to GitHub if you use commit signing

## Secrets and private data

This repo includes [`agenix`][agenix], but I do **not** use it as the source of truth for important secrets.

The rough rule here is:

- truly sensitive credentials are generated or imported per machine and stored in [`pass`][pass]
- `agenix` is used only for lower-risk private files that I still want to keep out of the public repo

## Email setup

Mail is one of the more opinionated parts of this setup.

The stack looks like this:

| Component                   | Role                  |
| --------------------------- | --------------------- |
| [`isync` / `mbsync`][isync] | Synchronizes mail     |
| [`aerc`][aerc]              | Mail client           |
| `msmtp`                     | Handles outgoing mail |
| [`pass`][pass]              | Stores credentials    |

The mail module currently has service defaults for:

| Service        |
| -------------- |
| `fastmail.com` |
| `gmail.com`    |
| `cirrux.me`    |

It also supports two modes:

| Mode     | Behavior                                       |
| -------- | ---------------------------------------------- |
| `local`  | Mail is synced to local Maildir folders        |
| `remote` | `aerc` connects directly to the remote service |

An account can list `aliases`, with `fnmatch` wildcards such as `*@example.com` for a catch-all domain; aerc replies from the alias a mail was sent to and leaves those addresses out of reply-all. Each account also takes a `color` (default `blue`). aerc renders unread mail addressed to that account's email domain in it, through a generated per-account styleset.

On a synced Gmail account `A` deletes the message from the local INBOX instead of moving it to an `Archive` folder: mbsync propagates that as removing the INBOX label, which is what archiving means on Gmail, and the message stays in All Mail. When at least one account is local, aerc hooks run `mailsync-now` after moves, flag changes, sends, and on quit so changes reach the server before the next timer tick. Hosts with only remote accounts have no sync job, so they get no such hooks.

When local accounts are enabled, synchronization runs automatically:

| Platform | Scheduler              |
| -------- | ---------------------- |
| macOS    | `launchd`              |
| NixOS    | `systemd --user` timer |

The timer runs every 2 minutes in this setup.

### Authentication

Each account needs authentication for IMAP and SMTP. Some services also need extra credentials for JMAP or CardDAV.

Passwords are read from [`pass`][pass]. For an account named `Foo`, the module expects entries under the lowercased account name:

| Entry                        | Used for                      |
| ---------------------------- | ----------------------------- |
| `service/email/foo/password` | IMAP/SMTP password            |
| `service/email/foo/source`   | Fastmail/JMAP source access   |
| `service/email/foo/outgoing` | Fastmail/JMAP outgoing access |
| `service/email/foo/contacts` | Fastmail/CardDAV access       |

With two-factor authentication enabled, use an app-specific password where needed.

## Flake templates

This repo also exports a few project templates from [templates/](./templates/).

Use them like this:

```bash
nix flake init --template 'github:ahmedelgabri/dotfiles#<template name>'
```

or:

```bash
nix flake init --template 'github:ahmedelgabri/dotfiles#<template name>' ./my-project
```

`-t` can be used as a shorthand for `--template`.

Available templates:

| Template        | Description                                                  |
| --------------- | ------------------------------------------------------------ |
| `default`       | Empty flake template                                         |
| `node`          | Simple Node / JS / TS template using `pnpm`                  |
| `deno`          | Simple Deno template                                         |
| `bun`           | Simple Bun template                                          |
| `python`        | Simple Python project template                               |
| `python-script` | Simple one-off Python script template using `uv` script mode |
| `go`            | Simple Go template                                           |
| `rust`          | Simple Rust template                                         |

## Color system

The `plain-dark` and `plain-light` terminal themes are the color source of truth. Kitty follows the OS appearance, while terminal applications consume named ANSI slots instead of embedding independent truecolor or xterm-256 palettes. This keeps `bat`, delta, Jujutsu, `LS_COLORS`/eza, fzf, Yazi, aerc, tig, tmux, and the Zsh prompt synchronized automatically; Neovim's custom [`plain`](./config/nvim/colors/plain.lua) theme uses the same accents with extra structural shades needed by an editor. `bat` and delta render syntax through a custom [`plain.tmTheme`](./config/bat/themes/plain.tmTheme) that mirrors the Neovim theme's restraint (gray italic comments, blue strings and constants, default foreground for everything else) via bat's ANSI color encoding; the bat cache is rebuilt automatically on every Home Manager activation, so a rebuild picks up theme changes (or run `bat cache --build` by hand for an instant refresh).

File listing colors come from one checked-in file, [`config/zsh.d/ls_colors`](./config/zsh.d/ls_colors), which `user-shell.nix` splits at build time: lines prefixed `eza:` become `EZA_COLORS` (eza-only UI keys, plus `reset` to disable eza's built-in filetype styles) and the rest are joined into `LS_COLORS`, so eza, `ls`, `fd`, and zsh completions color files identically. The file header documents the SGR syntax and grouping; adding a color for a new extension is a one-line edit.

The dark palette is a restrained [Tomorrow Night](https://github.com/tinted-theming/base16-schemes/blob/main/tomorrow-night.yaml) derivative. The light palette uses the corresponding Tomorrow family hues with darker green, yellow, and cyan values so colored text remains readable on `#fafafa`. ANSI bright black is the shared muted color, and red/green/yellow retain error/success/warning semantics everywhere.

### How light/dark switching works

macOS appearance is the only switch. Kitty resolves its `*-theme.auto.conf` symlinks, and Neovim polls `AppleInterfaceStyle` on startup and `FocusGained` to set `background`, which reloads [`plain.lua`](./config/nvim/colors/plain.lua). tmux 3.8 detects the terminal's mode and switches the palette for its `theme*` colours (see [config/tmux](./config/tmux/README.md#colors)). Nothing else listens for appearance changes: every other tool only emits ANSI indices, so the terminal re-renders even already-printed output the moment its palette flips.

### Slot conventions

- Slot 0 (`black`) is subtle structure: tmux pane borders and `⦁` separators, aerc scrollbar and selection strips. The dark value is deliberately lifted to `#303030` because a true near-black is invisible against the `#111111` background — treat this slot as the chrome-visibility knob.
- Slot 8 (`bright black`) is dim text: status line text, comments, secondary info.
- Red, green, and yellow keep error/success/warning semantics everywhere; blue marks constants, strings, and links. Anything that is not a signal stays on the default foreground.
- Delta (the [`[delta]` section](./config/git/config)) draws added and removed lines like Neovim diff windows: the whole line in green or red on slot 16 or 17, Neovim's `DiffAdd`/`DiffDelete` backgrounds, and deletions struck through. A line style with its own foreground turns off delta's syntax highlighting on that line, so only context lines use `plain.tmTheme`; Neovim diff windows don't syntax-highlight changed lines either. Word-level emphasis is off, as in Neovim and Jujutsu.

### Sync points

The palette is intentionally duplicated in a few places that cannot reference each other. When one changes, change them all:

| What                                                                                                         | Where                                                                                                                                                                                                                                                                                   |
| ------------------------------------------------------------------------------------------------------------ | --------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| Full palettes (slots 0-15 plus the diff-tint slots 16-18 holding Neovim's DiffAdd/Delete/Change backgrounds) | [`config/kitty/themes/plain-dark.conf`](./config/kitty/themes/plain-dark.conf) and [`plain-light.conf`](./config/kitty/themes/plain-light.conf), and `terminal_palettes` (slots 0-15 only; `:terminal` cannot remap higher slots) in [`plain.lua`](./config/nvim/colors/plain.lua)      |
| Editor accents                                                                                               | the `themes` table in `plain.lua` mirrors the terminal accent hexes, plus editor-only structural shades and diff/conflict backgrounds                                                                                                                                                   |
| Syntax restraint rules                                                                                       | the treesitter groups in `plain.lua` and the scopes in [`plain.tmTheme`](./config/bat/themes/plain.tmTheme) express the same rules for Neovim and bat/delta respectively; the bat cache rebuild happens automatically at activation (or run `bat cache --build` for an instant refresh) |
| Comment markers (TODO/FIXME/…)                                                                               | painted by mini.hipatterns extmarks configured in [`plugin/mini.lua`](./config/nvim/plugin/mini.lua), styled via `MiniHipatterns*` groups that link to `@comment.*` in `plain.lua` — marker styling must go through those groups, not treesitter alone                                  |
| SketchyBar colors                                                                                            | `palette_hex` in [`segments.sh`](./config/sketchybar/segments.sh) copies the dark accent hexes; the bar has no light mode                                                                                                                                                               |

## Working on this repo

The flake also exposes a few outputs that are useful when editing the dotfiles repo itself:

| Command                    | What it does                                                                                                                                                                                           |
| -------------------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `nix develop`              | Provides the default development shell, including Python, Ruff, and ty                                                                                                                                 |
| `nix fmt`                  | Formats the Nix code with `nixfmt-rs`                                                                                                                                                                  |
| `nix develop .#go`         | Opens the Go-focused dev shell                                                                                                                                                                         |
| `nix develop .#rust`       | Opens the Rust dev shell, with jj, git, and zsh for the [`zh`](./nix/pkgs/zh/README.md) tests                                                                                                          |
| `nix build .#<host>`       | Builds a darwin host's system without switching                                                                                                                                                        |
| `nix run .#lint`           | Runs every repo check CI runs: formatting, dead-code, type, shell, spelling, workflow, test, Go, Rust, and host evaluation [checks](./nix/parts/outputs/README.md#checks), plus zizmor's online audits |
| `nix run .#test-bootstrap` | Bootstraps a host in a disposable macOS VM; see [scripts](./scripts/README.md#test-bootstrap)                                                                                                          |
| `nix run .#sb`             | Runs the `sb` sandbox VM helper (macOS)                                                                                                                                                                |

All Python files, including the interactive startup script, use the strict Ruff and ty settings in [`pyproject.toml`](./pyproject.toml). See [Python checks and tests](./tests/README.md#python-tooling) for local commands and the documented rule exceptions.

<!-- Reference links -->

[aerc]: https://aerc-mail.org/
[agenix]: https://github.com/ryantm/agenix
[home-manager]: https://github.com/nix-community/home-manager
[homebrew]: https://brew.sh/
[isync]: https://isync.sourceforge.io/
[nix]: https://nixos.org/
[nix-darwin]: https://github.com/nix-darwin/nix-darwin
[nix-homebrew]: https://github.com/zhaofengli/nix-homebrew
[pass]: https://www.passwordstore.org/
