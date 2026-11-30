# `/md`

This extension saves the latest assistant response on the current branch as a Markdown file. It sends no model request.

## Usage

| Command                         | Destination                                                         |
| ------------------------------- | ------------------------------------------------------------------- |
| `/md`                           | `agent-message-<UTC-message-timestamp>.md` in the working directory |
| `/md notes/review`              | `notes/review.md` relative to the working directory                 |
| `/md "notes/review summary.md"` | A path that contains spaces                                         |
| `/md ~/Desktop/`                | A file with a timestamp name in an existing directory               |

Path rules:

- Absolute paths and `~` work.
- If the path has no `.md` extension, the command adds it.
- The command makes missing parent directories.
- A directory destination must exist. The command treats a path that does not exist as a file name.

## What it saves

The command waits until Pi is idle. Then it saves only the text blocks of the response. It does not save thinking or tool calls. The file ends with a newline.

The command can save an incomplete response. Then the notification also shows the stop reason.

## Existing files and permissions

| Mode          | Destination exists                     |
| ------------- | -------------------------------------- |
| With a UI     | The command asks before it overwrites. |
| Print or JSON | The command does not overwrite.        |

The command writes to a temporary file, then renames it. It makes files with mode 0644, less the process umask. For a sensitive response, choose a private destination.

See [extension loading](../README.md#activation).
