# Pi extensions

Each extension lives in `<name>/index.ts`, with its documentation and other extension-specific files in the same directory. Pi discovers these entrypoints automatically. The common `package.json`, `tsconfig.json`, and Nix-managed `node_modules` stay at the extensions root. `lib/` holds helpers shared by several extensions and their tests, such as `pane-identity.ts`; it has no `index.ts`.

Pi's built-in `system` theme follows the terminal palette without a macOS polling extension. See [Pi configuration](../../README.md) for settings and activation.

## Extension reference

Each extension has a colocated README covering its usage, requirements, configuration, and state where applicable. Linear and Exa use [native MCP configuration](../../README.md#native-mcp-servers), not custom extension tools.

| Extension                                        | Commands, tools, or behavior                                                     |
| ------------------------------------------------ | -------------------------------------------------------------------------------- |
| [agent-history](agent-history/README.md)         | Record Bash tool calls in the agent history file                                 |
| [answer](answer/README.md)                       | `/answer` and `Ctrl+.` extract questions into an interactive form                |
| [diff](diff/README.md)                           | `/diff` opens browser reviews with annotation tools                              |
| [edit-answers](edit-answers/README.md)           | `/edit-answer` and `Ctrl+Shift+V` edit the latest response externally            |
| [handoff](handoff/README.md)                     | `/handoff` drafts a focused prompt and opens a linked new session                |
| [headless](headless/README.md)                   | Tell agents in print and JSON runs to proceed instead of asking questions        |
| [jujutsu](jujutsu/README.md)                     | jj footer, Git-write guard, and `/jj-refresh`                                    |
| [loop](loop/README.md)                           | `/loop` runs recurring tasks in background Pi processes                          |
| [md](md/README.md)                               | `/md` saves the latest assistant response as Markdown                            |
| [notify](notify/README.md)                       | Terminal notifications when the agent settles                                    |
| [rex-session-start](rex-session-start/README.md) | Tell the agent its Rex session and pane, as Rex's hook does for Claude and Codex |
| [simplify](simplify/README.md)                   | `/simplify` runs four reviewers before parent-applied cleanup                    |
| [tmux](tmux/README.md)                           | Manage named worker panes without shrinking Pi below usable dimensions           |
| [todos](todos/README.md)                         | `/todos` manager and file-backed `todo` tool                                     |
| [total-cost](total-cost/README.md)               | `/total-cost` summarizes recorded monthly session costs                          |

## Activation

Rebuild Home Manager before starting or reloading Pi after moving files. Home Manager links each file individually, so existing top-level extension symlinks point to missing files until the rebuild replaces them with directory entrypoints. For an explicit load, use `pi -e /path/to/extensions/<name>/index.ts`.

## Validation

Run `tsc -p config/pi/agent/extensions/tsconfig.json` from the repository root to check the extension imports and types. The flake's `pi-extensions` check runs the same type check, and the `pi-diff`, `pi-simplify`, `pi-loop`, and `pi-notify` checks run those extensions' offline test suites (see [`nix/parts/outputs/checks.nix`](../../../../nix/parts/outputs/checks.nix)).

The Nix-managed `node_modules` holds type declarations only. `update-pi-extension-types` (run by `nixup`) regenerates its lockfile from the bare imports in the extensions' `.ts` files and the `types` in `tsconfig.json`, then follows each package's `.d.ts` imports. Adding or removing an import changes the package set on the next run. Pi packages are pinned to the pi version in `flake.lock`; other packages use the version that the importing package declares.

At runtime pi resolves `@earendil-works/pi-ai` to its extension view, which adds TypeBox's `Type` and a TypeBox-typed `StringEnum`. The published pi-ai types return a pi-schema `Schema` from `StringEnum`, which TypeBox's `Static` cannot read inside `Type.Object`. The `paths` entry in `tsconfig.json` points `tsc` at the extension view's declarations so type checks match what pi loads.

The local, uncommitted tests under `scripts/tests/` cover the directory layout, relative imports, documentation links, type checking, and real Pi discovery through an isolated agent directory:

```sh
python3 scripts/tests/pi-extension-layout.test.py
bun test scripts/tests/pi-upgrade.test.ts
```

The discovery test starts the installed Pi CLI and checks registered commands, tools, and entrypoint paths without making model requests or mocking Pi APIs.

Extensions with colocated `<name>.test.ts` suites, such as [`/simplify`](simplify/README.md#tests) and [`/loop`](loop/README.md#validation), document how to run them in their READMEs.
