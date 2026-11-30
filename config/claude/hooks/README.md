# Claude Code Hooks

This directory holds the hook scripts for Claude Code. Home Manager links the directory to `~/.claude/hooks`. `config/claude/settings.json` connects each script to its event.

## Configured hooks

| Event                | Hook commands                                                                      | Purpose                                                                                                                             |
| -------------------- | ---------------------------------------------------------------------------------- | ----------------------------------------------------------------------------------------------------------------------------------- |
| `SessionStart`       | `log-event.sh SessionStart`, `inject-repo-info.sh`, `rex __internal session-start` | Log the session start. Add the repository VCS context. Tell Claude its Rex session and pane, and how to resume after a Rex restart. |
| `PostCompact`        | `inject-repo-info.sh`                                                              | Add the repository VCS context again after compaction.                                                                              |
| `SessionEnd`         | `log-event.sh SessionEnd`                                                          | Log the session end.                                                                                                                |
| `PostToolUse`        | `zh record claude` (matcher `Bash`)                                                | Record Bash commands in the agent history.                                                                                          |
| `PostToolUseFailure` | `zh record claude` (matcher `Bash`)                                                | Record Bash calls that did not run (denied, tool error).                                                                            |
| `Stop`               | `run-ccpeek.sh`                                                                    | Refresh the `ccpeek` index.                                                                                                         |
| `Notification`       | `log-event.sh Notification`, `notify.sh`                                           | Log the notification and show it as a desktop notification.                                                                         |

### The Rex hook

- `rex skill setup` installs the `rex __internal session-start` hook.
- This repository sets `--feature-session-naming=false`, so Claude does not rename the Rex session.
- The hook is in `settings.json` because this repository manages that file. Setup finds the hook already there and does not change the file.
- `config/codex/hooks.json` has the same hook for Codex.

## Hook scripts

### `log-event.sh`

- **Events**: `SessionStart`, `SessionEnd`, and `Notification`. The event name is the first argument.
- **What it does**: writes the event name and the raw JSON input to a log file.
- **Why only these events**: Claude Code's transcripts in `~/.claude/projects` do not keep their payloads. These payloads are the `SessionStart` `source`, the `SessionEnd` `reason`, and the `Notification` `message` and `notification_type`.
- **Events it does not log**: the transcripts already keep prompts, tool calls and results, stops, subagents, and compaction. `~/.claude/history.jsonl` also keeps prompts.
- **Debugging**: to see the payload of a different event, connect `log-event.sh <Event>` to that event for a short time.
- **Log location**:
  - In a project: `~/.claude/logs/<project-slug>/hook-events.jsonl`. The slug encodes `$CLAUDE_PROJECT_DIR` as `~/.claude/projects` does: `/` and `.` become `-`.
  - Without a project directory: `~/.claude/logs/hook-events.jsonl`.
  - The logs stay outside the project tree, so archives, backups, and build contexts do not include them.
- **Rotation**: when the log is larger than 32 MiB, the script moves it to `hook-events.jsonl.1`. This replaces the previous `.1` file.
- **Format**: JSON Lines, one JSON object per line.
- **Fields**: `timestamp`, `event`, `project_dir`, `input`.

### `inject-repo-info.sh`

- **Events**: `SessionStart` and `PostCompact` in Claude Code. Codex connects it in `config/codex/hooks.json`.
- **What it does**: finds out if `$CLAUDE_PROJECT_DIR` is a Jujutsu or a Git repository. Then it writes `hookSpecificOutput.additionalContext`, which tells the agent which VCS to use.
- **After compaction**: the `PostCompact` hook adds this context again.

### `codex-resume.sh`

- **Events**: Codex `SessionStart`, from `config/codex/hooks.json`. The event also fires on `codex resume`, so the report always names the current session.
- **Approval**: Codex asks you to approve the hook one time, with `/hooks`.
- **Claude Code**: does not use this script. Rex's own hook reports the Claude session and its flags.
- **What it does**: sends `codex resume <session id>` and the session directory to the terminal. It uses [`resume-report`](../../zsh.d/zsh/bin/resume-report) and the [Program Resume Protocol](https://www.superlogical.com/rex/docs/build/program-resume).
- **After a Rex server restart**: Rex starts that command in the pane again. The `codex` rule that Rex ships makes Rex trust the command.
- **Behavior**:
  - Without `OSC7577_TOKEN`, the script does nothing. Rex sets this variable in the shell of each pane.
  - The report names the nearest `codex` process above the hook, because Rex compares that process with the command.
  - The resume command has no other flags.

### `zh` (from `nix/pkgs/zh`)

- **Events**: `PostToolUse` and `PostToolUseFailure`, matcher `Bash`. Codex connects `zh record codex` to `PostToolUse` only, in `config/codex/hooks.json`.
- **What it does**: adds one record to `$ZDOTDIR/.zh.db`, the agent-only history. The zsh Ctrl-R widget searches this history with CTRL-A and CTRL-D. A record has these fields:
  - the Bash command
  - its working directory
  - the session id
  - Claude's description of the call
  - if the event was `PostToolUseFailure`
- **Which calls it records**:
  - `PostToolUse` fires for each command that ran, with any exit status.
  - `PostToolUseFailure` fires for calls that did not run (denied, tool error). Thus the history also shows what an agent tried to do.
  - A call that you stop with Esc sends no event, so `zh` does not record it.
  - `zh` drops commands that match credential patterns.
- **Failure mode**: a bad payload or a file that `zh` cannot write makes it exit with status 1 and a message on stderr. A `PostToolUse` hook only shows a warning for a non-zero exit, so it never blocks the agent.

### `run-ccpeek.sh`

- **Events**: `Stop`.
- **What it does**: refreshes the `ccpeek` index. If `ccpeek` is not installed, it exits without output.
- **Log location**: `~/Library/Logs` on macOS, and `$XDG_STATE_HOME` (default `~/.local/state`) on other systems. The script finds the location when it runs, because all platforms share `settings.json`.

### `notify.sh`

- **Events**: `Notification`.
- **What it does**: shows the notification message as a desktop notification. It uses `terminal-notifier` on macOS and `notify-send` on other systems. The script selects the tool when it runs, because all platforms share `settings.json`.
- **When it does nothing**:
  - inside Rex (`REX_BLOCK` is set), because Rex shows Claude's notifications itself
  - when no notification tool is installed
  - when the message is empty

## Viewing logs

```bash
# Resolve the current project's log dir
LOGS=~/.claude/logs/"${PWD//[\/.]/-}"

# View project-specific logs
cat "$LOGS"/hook-events.jsonl

# View global logs (sessions without a project directory)
cat ~/.claude/logs/hook-events.jsonl

# Pretty print with jq
cat "$LOGS"/hook-events.jsonl | jq

# Filter by event type
cat "$LOGS"/hook-events.jsonl | jq 'select(.event == "Notification")'
cat "$LOGS"/hook-events.jsonl | jq 'select(.event == "SessionEnd")'

# Count events by type
cat "$LOGS"/hook-events.jsonl | jq -r '.event' | sort | uniq -c

# View last 10 events
tail -n 10 "$LOGS"/hook-events.jsonl | jq

# Search across all projects
cat ~/.claude/logs/*/hook-events.jsonl | jq 'select(.project_dir == "/path/to/project")'
```

## Hook events

| Event                | When it fires                              |
| -------------------- | ------------------------------------------ |
| `SessionStart`       | Claude Code starts a session.              |
| `PostCompact`        | Claude Code compacts the conversation.     |
| `SessionEnd`         | Claude Code ends a session.                |
| `UserPromptSubmit`   | You submit a prompt.                       |
| `PreToolUse`         | A tool is about to run.                    |
| `PostToolUse`        | A tool call is complete.                   |
| `PostToolUseFailure` | A tool call fails.                         |
| `PermissionRequest`  | A tool call waits for a permission prompt. |
| `Elicitation`        | An MCP server asks the user a question.    |
| `ElicitationResult`  | The user answers an MCP server's question. |
| `Stop`               | Claude finishes its response.              |
| `StopFailure`        | A turn ends with an error.                 |
| `Notification`       | Claude sends a notification.               |

## Hook behavior

A hook gets its JSON input on stdin. It can then:

- Exit with status 0 to let the operation continue. For events that support it, the hook can also print JSON output.
- Exit with status 2 from a blocking hook, such as `PreToolUse`, to stop the operation. Claude gets the stderr text as feedback.

### Example: block writes to certain files

```bash
#!/bin/bash
input=$(cat)
file_path=$(echo "$input" | jq -r '.tool_input.file_path // empty')

if [[ "$file_path" == *".env"* ]]; then
	echo "Blocked: Cannot write to .env files" >&2
	exit 2
fi

exit 0
```

### Example: tool-specific hook

Add a matcher to make a hook apply to specific tools only:

```json
"PreToolUse": [
  {
    "matcher": "Write",
    "hooks": [
      {
        "type": "command",
        "command": "/path/to/validate-write.sh"
      }
    ]
  }
]
```

## Useful tips

- Use `jq` to parse the JSON input.
- Keep hooks fast. Claude waits while a hook runs.
- Set a timeout for hooks that run for a long time.
- Look at the `$CLAUDE_*` environment variables for context.
- Test a hook with sample JSON before you add it to `settings.json`.

## Testing hooks

To test a hook by hand, run:

```bash
echo '{"message": "sample notification"}' | CLAUDE_PROJECT_DIR=$PWD ./log-event.sh Notification
```

## Resources

- [Official hooks documentation](https://docs.claude.com/en/docs/claude-code/hooks)
