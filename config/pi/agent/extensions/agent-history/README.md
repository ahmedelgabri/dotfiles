# Agent history

This extension records the commands of the Pi `bash` tool in the agent-only history database, `$ZDOTDIR/.zh.db`. Each record has the agent name `pi`. The extension runs automatically. It adds no command, shortcut, or tool.

## Requirements

- `zh` (from `nix/pkgs/zh`) must be on `PATH`.

## What it records

The extension listens for the `tool_result` event. Pi sends this event only for tool calls that ran:

| Tool call                                      | Recorded |
| ---------------------------------------------- | -------- |
| A command that ran and succeeded               | Yes      |
| A command that ran and failed                  | Yes      |
| A call that another extension blocked          | No       |
| A call that stopped before its process started | No       |
| A `!` or `!!` user-shell command               | No       |

This matches the `PostToolUse` hooks for Claude Code and Codex. Pi has no event like the Claude `PostToolUseFailure`, so this extension does not record calls that did not run.

Each record contains the Pi working directory and the Pi session ID. To show the commands of one session, run `zh list --session ID`.

## How it records

The extension starts `zh record pi` with the data on stdin and a timeout of ten seconds. If the recorder fails, Pi shows its message as a warning. The tool result does not change.

See [extension loading](../README.md#activation).
