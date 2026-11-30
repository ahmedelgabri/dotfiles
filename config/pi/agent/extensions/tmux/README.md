# tmux extension

`index.ts` registers the `tmux` tool. The agent uses it to start, read, control, list, and stop named worker panes. The extension loads only when Pi runs in tmux.

## Tool actions

| Action | Parameters                                                   | Behavior                                        |
| ------ | ------------------------------------------------------------ | ----------------------------------------------- |
| `run`  | `pane`, `command`, and optional `cwd`, `position`, `restart` | Start `command` in a named pane                 |
| `read` | `pane`, optional `lines`                                     | Capture the last `lines` of output (default 20) |
| `send` | `pane`, `keys` or `text`                                     | Send tmux keys, such as `C-c`, or literal text  |
| `stop` | `pane`                                                       | Stop the pane                                   |
| `list` | None                                                         | List the managed panes                          |

Managed panes have the tmux pane option `@pi_name`. The extension manages only panes in the window of Pi.

## Layout

The first worker splits the Pi pane:

- A `right` worker splits it horizontally.
- A `bottom` worker splits it vertically.

Later workers split a managed worker, not the Pi pane:

- A `right` worker splits the tallest managed worker vertically. Thus the width of Pi does not change, and the workers share the height. No single pane is cut in half again and again.
- A `bottom` worker splits the widest managed worker horizontally.

Panes that the extension does not manage are not part of the worker layout.

The extension rejects a split before tmux runs if a pane would have fewer than 20 columns or 3 rows. Then the layout does not change.

Tool calls from one assistant message can run at the same time. Thus all layout changes go through one in-process queue. A failed change does not stop the changes after it.

## Validation

Requirements:

- Node.js 24 or later.
- tmux.

Run the type check and the real-tmux regression suite from the repository root:

```sh
tsc -p config/pi/agent/extensions/tsconfig.json
node --test config/pi/agent/extensions/tmux/layout.test.ts
```

The suite uses `node:test`, strict assertions, and Node child processes. It does not need Bun. It covers:

- Split planning.
- Unmanaged panes.
- Recovery of the queue after errors.
- Sequential layouts.
- Rejection when there is not enough space.
- Seven `right` workers made at the same time in a detached tmux session.
