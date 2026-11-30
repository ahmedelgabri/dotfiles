# Terminal notifications

This extension sends a notification when the agent is ready for input. The title is `Pi` and the body is `Ready for input`. The extension has no commands or settings.

It uses the `agent_settled` event. Pi sends this event only after automatic retries, compaction retries, and queued continuations are complete.

## When it sends

The extension sends notifications only in the interactive TUI. Print, JSON, and RPC runs, such as `/loop` runs, get no notification. Thus no escape sequence goes into their captured output.

## Terminal support

| Condition                | Behavior                                                    |
| ------------------------ | ----------------------------------------------------------- |
| `REX_BLOCK` is set       | Send nothing. Rex shows agent notifications itself.         |
| `KITTY_WINDOW_ID` is set | Use the Kitty OSC 99 notification protocol.                 |
| Other terminals          | Use OSC 777. Ghostty, WezTerm, and rxvt-unicode support it. |
| `TMUX` is set            | Wrap the escape sequences for tmux passthrough.             |

tmux must allow passthrough. The tmux configuration in this repository enables it.

The extension uses no separate desktop notification program. The settings of the terminal and of the operating system decide if you see the notification.

## Tests

Run the tests from `config/pi/agent/extensions`:

```sh
node --test notify/notify.test.ts
```

This suite checks each run mode. It starts real Pi in print and RPC mode against a loopback model.

To do the print-mode check again with the real agent directory and model, run:

```sh
PI_E2E_MODEL=anthropic/claude-haiku-4-5 node --test notify/notify.e2e.test.ts
```

See [extension loading](../README.md#activation).
