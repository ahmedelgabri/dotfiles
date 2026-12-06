# `/total-cost`

This extension shows the recorded model costs of the saved Pi sessions. It groups them by UTC month, with message and session counts. It sends no model or billing API request.

| Mode          | Output                                        |
| ------------- | --------------------------------------------- |
| Terminal UI   | A report. Press `Enter` or `Esc` to close it. |
| Print or JSON | A plain-text report.                          |

## Which files it reads

The extension reads the `.jsonl` files one project-directory level below `$PI_CODING_AGENT_DIR/sessions`. If `PI_CODING_AGENT_DIR` is not set, it uses `~/.pi/agent/sessions`. It does not read a different directory from `--session-dir` or `PI_CODING_AGENT_SESSION_DIR`.

## How it counts

- **Cost:** the positive, finite `usage.cost.total` values on assistant messages and on standalone `usage` entries. Cache warming and the model requests of `/handoff`, `/answer` and `/simplify` are included.
- **Messages:** only assistant messages that add cost.
- **Sessions:** the files that add cost. A session can show in more than one month, but the total counts it one time.
- **Month:** the timestamp of the entry. If it has none, the timestamp of the assistant message.

The extension skips unreadable files, malformed lines, invalid timestamps, and entries with no cost. The interactive report shows the file count and the number of unreadable files that it skipped.

## Limits

The report adds up stored estimates. It is not a billing statement.

- It reads the full files, not only the active branches.
- It does not remove history that Pi copied into a different session file. Thus the same cost can count two times.
- It does not count usage on tool-result messages separately.
- Sessions that Pi does not save have no file, so the report does not include them.

See [extension loading](../README.md#activation).
