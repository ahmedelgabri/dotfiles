# Pi extensions

Each extension has its own directory, `<name>/`. The entrypoint is `<name>/index.ts`. The README and the other files of the extension are in the same directory. Pi finds these entrypoints automatically.

The extensions root holds the shared files:

- `package.json` and `tsconfig.json`.
- `node_modules`, which Nix manages.
- `lib/`, with helpers that several extensions and their tests use, such as `pane-identity.ts`. `lib/` has no `index.ts`, so it is not an extension.

Pi's built-in `system` theme follows the terminal colors. See [Pi configuration](../../README.md) for settings and activation.

## Extension reference

The README of each extension gives its usage, requirements, configuration, and state, where they apply. Linear and Exa use [native MCP configuration](../../README.md#native-mcp-servers), not extension tools.

| Extension                                        | Commands, tools, or behavior                                                        |
| ------------------------------------------------ | ----------------------------------------------------------------------------------- |
| [agent-history](agent-history/README.md)         | Records Bash tool calls in the agent history file                                   |
| [answer](answer/README.md)                       | `/answer` and `Ctrl+.` put the questions of a response into a form                  |
| [diff](diff/README.md)                           | `/diff` opens a review in the browser, with annotation tools                        |
| [edit-answers](edit-answers/README.md)           | `/edit-answer` and `Ctrl+Shift+V` open the latest response in an editor             |
| [handoff](handoff/README.md)                     | `/handoff` writes a focused prompt and opens a linked new session                   |
| [headless](headless/README.md)                   | Tells agents in print and JSON runs to continue, not to ask questions               |
| [jujutsu](jujutsu/README.md)                     | jj footer, Git-write guard, and `/jj-refresh`                                       |
| [loop](loop/README.md)                           | `/loop` runs recurring tasks in background Pi processes                             |
| [md](md/README.md)                               | `/md` saves the latest assistant response as Markdown                               |
| [notify](notify/README.md)                       | Sends a terminal notification when the agent stops                                  |
| [rex-session-start](rex-session-start/README.md) | Tells the agent its Rex session and pane, as the Rex hook does for Claude and Codex |
| [simplify](simplify/README.md)                   | `/simplify` runs four reviewers, then the parent applies the cleanup                |
| [tmux](tmux/README.md)                           | Manages named worker panes, and keeps the Pi pane at a usable size                  |
| [todos](todos/README.md)                         | `/todos` manager and the file-based `todo` tool                                     |
| [total-cost](total-cost/README.md)               | `/total-cost` shows the recorded session costs for each month                       |

## Activation

Home Manager links each file separately into the checkout. Thus Pi sees an edit to an existing file without a rebuild. Pi sees a new, moved, or deleted file only after a rebuild.

1. Rebuild Home Manager.
2. Start Pi, or run `/reload` in a running session.

To load one extension explicitly, run `pi -e /path/to/extensions/<name>/index.ts`.

## Validation

To check the imports and types of the extensions, run this command from the repository root:

```sh
tsc -p config/pi/agent/extensions/tsconfig.json
```

The flake has checks for the extensions (see [`nix/parts/outputs/checks.nix`](../../../../nix/parts/outputs/checks.nix)):

| Check           | What it runs                      |
| --------------- | --------------------------------- |
| `pi-extensions` | The same `tsc` type check         |
| `pi-diff`       | The offline `diff` test suite     |
| `pi-simplify`   | The offline `simplify` test suite |
| `pi-loop`       | The offline `loop` test suite     |
| `pi-notify`     | The offline `notify` test suite   |

Extensions with a colocated `<name>.test.ts` suite tell how to run it in their README, for example [`/simplify`](simplify/README.md#tests) and [`/loop`](loop/README.md#validation).

### Type declarations

The `node_modules` that Nix manages holds only type declarations. `update-pi-extension-types` makes its lockfile again, and `nixup` runs it. The command:

1. Reads the bare imports in the `.ts` files of the extensions, and the `types` in `tsconfig.json`.
2. Follows the `.d.ts` imports of each package.
3. Pins the Pi packages to the Pi version in `flake.lock`. Other packages get the version that the importing package declares.

When you add or remove an import, the package set changes on the next run.

At runtime, Pi resolves `@earendil-works/pi-ai` to its extension view. That view adds the TypeBox `Type` and a `StringEnum` with TypeBox types. The published pi-ai types return a pi-schema `Schema` from `StringEnum`. TypeBox's `Static` cannot read that `Schema` inside `Type.Object`. Thus the `paths` entry in `tsconfig.json` points `tsc` to the declarations of the extension view. Then the type check matches what Pi loads.

### Local tests

The tests under `scripts/tests/` are local and not committed. They check:

- The directory layout and the relative imports.
- The documentation links.
- The type check.
- Real Pi discovery, through an isolated agent directory.

```sh
python3 scripts/tests/pi-extension-layout.test.py
bun test scripts/tests/pi-upgrade.test.ts
```

The discovery test starts the installed Pi CLI. It checks the registered commands, the tools, and the entrypoint paths. It makes no model requests and does not mock Pi APIs.
