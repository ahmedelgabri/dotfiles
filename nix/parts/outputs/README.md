# Flake outputs

Each file here adds one kind of flake output through flake-parts. There are two exceptions:

- `apps.nix` also defines `packages`.
- `pkgs.nix` adds no output. It sets the `pkgs` that every per-system output uses, with unfree packages allowed and the shared overlays applied.

## Checks

`checks.nix` defines the checks for `nix flake check`.

`nix run .#lint` (defined in `apps.nix`) does two steps:

1. It runs `nix flake check --all-systems`.
2. It runs the zizmor online audits (see [Online workflow audits](#online-workflow-audits)).

CI runs the same app on Ubuntu (`.github/workflows/nix-eval.yml`).

### Lint and format

| Check        | What it enforces                                                                                                                                                                                       |
| ------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `deadnix`    | No unused Nix bindings or arguments. The check skips `nix/parts/hosts/nixos/hardware-configuration.nix`, because `nixos-generate-config` owns it and adds the unused argument again each time it runs. |
| `actionlint` | GitHub workflows are valid (syntax, expressions, runner labels). shellcheck also checks their `run:` scripts.                                                                                          |
| `zizmor`     | GitHub workflows and `dependabot.yml` pass the zizmor offline security audits. Checks have no network or token, so the online audits run separately.                                                   |
| `nix-format` | `nixfmt-rs` formatting                                                                                                                                                                                 |
| `ruff`       | All Python files pass the Ruff `ALL` rules, including preview rules, and the formatter check                                                                                                           |
| `ty`         | All Python files pass type checking. Every diagnostic is an error, with strict equality and strict generic narrowing.                                                                                  |
| `shellcheck` | Every bash or `sh` script in the repository                                                                                                                                                            |
| `stylua`     | Lua formatting in `config/` and `nix/pkgs/mx`                                                                                                                                                          |
| `typos`      | Spelling                                                                                                                                                                                               |

### Pi extensions

| Check           | What it enforces                                                                                                                                                                                                          |
| --------------- | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `pi-extensions` | The pi extensions and their colocated TypeScript tests pass `tsc` type checking                                                                                                                                           |
| `pi-diff`       | Node unit and integration tests for diff parsing, annotation persistence, preferences, real repositories, and conflict-file safety. See the [E2E instructions](../../../config/pi/agent/extensions/diff/README.md#tests). |
| `pi-simplify`   | Node tests of the `/simplify` extension against scripted loopback model endpoints. See [tests](../../../config/pi/agent/extensions/simplify/README.md#tests).                                                             |
| `pi-loop`       | Node tests of the `/loop` extension. They start real Pi against a scripted loopback model. See [validation](../../../config/pi/agent/extensions/loop/README.md#validation).                                               |
| `pi-notify`     | Node tests of the notify extension, with real Pi in print and RPC mode against a loopback model. See [tests](../../../config/pi/agent/extensions/notify/README.md#tests).                                                 |

### Test suites

| Check                 | What it enforces                                                                                                                                                              |
| --------------------- | ----------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `python-startup`      | Startup helpers, history, display hooks, and external editing, with real Python and Vim `ex` in an isolated home                                                              |
| `next-prayer`         | The Go package builds, and its offline unit and integration tests pass. The [live API tests](../../pkgs/next-prayer/README.md#live-end-to-end-tests) run separately.          |
| `hammerspoon-prayer`  | Prayer selection, date rollover, notification scheduling, retries, and location changes, in a controlled Lua runtime                                                          |
| `hammerspoon-agents`  | The plan limit parsing, limit rows, bars, and colours of the agents menu, in a controlled Lua runtime                                                                         |
| `notes-frontmatter`   | Neovim preserves note metadata when the closing delimiter has trailing spaces or tabs                                                                                         |
| `rex-init`            | The keymap, pane focus, tab, and `mx` picker actions of `config/rex/init.lua`, in Lua 5.1 against a substitute `rex` table. See [tests](../../../tests/README.md#rex-config). |
| `atuin`               | Agent recording, filtering and exact selection and deletion with the AI-free Atuin package. See [tests](../../../tests/README.md#atuin).                                      |
| `mx`                  | The `mx` session launcher against a private tmux server. See [mx](../../pkgs/mx/README.md#tests).                                                                             |
| `resume-report`       | The `resume-report` output is the same, byte for byte, as the Program Resume Protocol example                                                                                 |
| `jj-templates`        | The jj log, show, and annotate templates in `config/jj/config.toml` against a real repository                                                                                 |
| `doctor-tests`        | Setup detection, platform-specific probes, exit status, and read-only behavior                                                                                                |
| `get-prayer`          | Source selection, location parsing, fallback, JSON output, and failure status of the prayer wrapper. See [tests](../../../tests/README.md).                                   |
| `bootstrap-args`      | Bootstrap parses the host and the run-only font flag, keeps the default, and refuses invalid arguments                                                                        |
| `bootstrap-fonts`     | Normal hosts enable Pragmata Pro. The font-free variants remove only that font and keep the host identity.                                                                    |
| `aerc-mailsync-hooks` | The generated aerc configs run `mailsync-now` from hooks only on hosts that define the mail sync job                                                                          |

### Builds and evaluation

| Check            | What it enforces                                                                                              |
| ---------------- | ------------------------------------------------------------------------------------------------------------- |
| `<host>-eval`    | Every darwin host of the current system evaluates, including its `-without-pragmatapro` variant               |
| `doctor`         | The `doctor` app builds. The build runs the `writeShellApplication` shellcheck.                               |
| `zh`             | The Rust package builds, and its `cargo test` suite passes. See [zh](../../pkgs/zh/README.md#build-and-test). |

### Darwin host evaluation

`nix flake check` does not evaluate `darwinConfigurations`. Thus each darwin host gets a `<host>-eval` check, made from its configuration. The check writes the `drvPath` of the host system without its string context. This forces a full evaluation, but does not build the closure of the host. On a local machine, the check takes seconds.

On the Ubuntu runner, `--all-systems` evaluates these aarch64-darwin checks without building them. This works only while no evaluation step needs a darwin build. Thus `nix run .#lint` passes `--option allow-import-from-derivation false`, which makes the check fail fast if an evaluation step starts to import from a derivation.

A host that imports a private flake input needs CI access to that input. If CI cannot get access, do not include the host.

### Keeping CI current

Workflows pin actions by commit SHA. Each week, `.github/dependabot.yml` updates those pins and their version comments:

- It makes one grouped PR with the `ci` commit prefix.
- It skips releases that are less than seven days old. bun and pnpm use the same delay.

### Online workflow audits

The zizmor online audits check for impostor commits, ref confusion, known-vulnerable actions, and stale refs. They resolve action references against the GitHub API, so they need network access and a token. Flake checks cannot have these.

`nix run .#lint` runs the online audits on `.github` after the flake checks. It uses `$GH_TOKEN` or `$GITHUB_TOKEN`. If neither is set, it uses `gh auth token`.

CI passes the `secrets.GITHUB_TOKEN` of the job as `GITHUB_TOKEN`, because Actions does not export it to steps automatically. The workflow sets empty `permissions`, but the token can still read the public action repositories that the audits query.
