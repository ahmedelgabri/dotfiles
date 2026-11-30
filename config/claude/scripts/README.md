# Claude statusline

`statusline.sh` reads Claude Code's session JSON from stdin and prints one status line. `config/claude/settings.json` runs it as `~/.claude/scripts/statusline.sh`.

## Requirements

- Bash, jq, and Git.
- For jj repositories: jj, and the `prompt_revs()` and `prompt_fields()` aliases in `config/jj/config.toml`. The shell prompt and other tools use the same aliases.

## What the statusline shows

The full statusline shows these items, from left to right:

1. The directory path. A path in `$HOME` starts with `~`. A path outside `$HOME` stays absolute.
2. The VCS state in parentheses. When there is no VCS state, the parentheses are not shown.
3. The model name.
4. The lines added and removed.
5. The elapsed time and the API time.
6. The estimated cost.
7. The context usage.

## Input handling

- One jq call reads the input and does all number formatting.
- The script prints text from the input as it is. It does not interpret backslash escapes.
- Missing metrics show as zero. The API time is different: when it is missing or null, the script does not show it.
- The context capacity default is 200,000 tokens. The model name default is `Claude`.
- When the directory is missing, the script shows `?`. It does not look at the repository of the current shell.

The script stops before it prints anything if the input is not valid. These inputs are not valid:

- empty, malformed, or non-object JSON
- more than one JSON value
- numbers that are not valid
- control characters in text fields

On failure, the script prints nothing on stdout, writes `statusline: invalid session data` to stderr, and exits with status 1.

## Context usage

- The context bar has 15 cells in the full layout. The bar cannot become longer than 15 cells.
- The percentage shows the real usage, also above 100%.
- The bar and the percentage are yellow from 70% and red from 90%.
- Token counts use short units, such as `84k/200k` or `3.4k/1M`.
- The token count is input tokens plus cache creation tokens plus cache read tokens. It does not include output tokens. This is [Claude's documented formula](https://code.claude.com/docs/en/statusline#context-window-fields).

## Time

- The elapsed time is the total wall-clock time of the session.
- `API` is the total time spent waiting for API responses, from `cost.total_api_duration_ms`.
- The two times use the same format.

## VCS state

The script tries jj before Git, so a colocated repository shows the jj state.

### jj

| Item                                   | Shown as                   |
| -------------------------------------- | -------------------------- |
| Workspace name, unless it is `default` | the name in brackets       |
| Change ID of `@`                       | the shortest unique prefix |
| `@` is not empty                       | `*`                        |
| Conflicts                              | a red `✗`                  |
| Nearest local bookmarks                | the bookmark names         |

- `--ignore-working-copy` stops jj from making a snapshot, so the script does not race other jj commands.
- Thus the `*` marker shows the state at the last jj snapshot. It does not show file changes that jj has not recorded yet.

### Git

| Item                                       | Shown as                    |
| ------------------------------------------ | --------------------------- |
| Branch                                     | the branch name             |
| Detached HEAD                              | a seven-character commit ID |
| Staged, unstaged, or untracked changes     | `*`                         |
| Conflicts                                  | a red `✗`                   |
| Ahead of or behind the configured upstream | `↑N` and `↓N`               |

- The ahead and behind counts use local refs only. The script never fetches.
- `--no-optional-locks` stops the status check from writing the index to disk.
- Unborn branches and linked worktrees work.

## Compact layout

Claude sets `COLUMNS` to the terminal width before it starts the script. When `COLUMNS` is less than 120, the script uses the compact layout:

- The context bar has 5 cells.
- The line counts, the times, and the cost are not shown.
- A path longer than 24 characters shows as an ellipsis and its last 23 characters.
- A branch, bookmark list, or workspace name longer than 18 characters shows as its first 17 characters and an ellipsis.
- The VCS state markers, the model, the context percentage, and the token counts stay visible.

When `COLUMNS` is missing or not valid, the script uses the full layout. The compact layout shows less detail, but it does not make sure that the line fits. A very narrow terminal or a long model name can still make the line wrap. The script does not probe the terminal and does not use a cache.

Full layout:

```text
~/work/project (main) | Opus +1,234 -12 in 1.1m (API 1.0s) for $0.123 | ██████░░░░░░░░░ 42% 84k/200k
```

Compact layout:

```text
~/work/project (main) | Opus | ██░░░ 42% 84k/200k
```

## Validation

From the repository root, run:

```sh
bash -n config/claude/scripts/statusline.sh
shellcheck config/claude/scripts/statusline.sh
shfmt -d config/claude/scripts/statusline.sh
```
