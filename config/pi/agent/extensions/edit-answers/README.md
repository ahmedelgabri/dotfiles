# `/edit-answer`

This extension opens the latest assistant response as Markdown in an external editor. Then it puts the edited text in the Pi input editor. Run `/edit-answer` or press `Ctrl+Shift+V` in the Pi terminal UI.

Unlike [`/answer`](../answer/README.md), this command sends no model request to find questions. It also does not send the edited text automatically.

## Workflow

1. The extension finds the latest assistant message with text on the current branch:
   - The slash command first waits until Pi is idle.
   - The shortcut does not wait.
2. It writes the text to `<system-temp>/pi-edit-answer/answer-<timestamp>.md`. Thinking and tool-call blocks are not included. An incomplete response is accepted.
3. Pi stops its terminal UI while the editor runs.
4. When you close the editor:
   - If the editor exits with status 0, the extension copies the file into the Pi input editor. Review the text, then send it yourself.
   - If the editor exits with another status, the input does not change.

The extension keeps the temporary Markdown files.

## Editor selection

The extension runs `$EDITOR`. If `$EDITOR` is not set, it runs `vim`.

- Set `$EDITOR` to an executable name or path. Do not set it to a shell command with arguments.
- The extension does not use `$VISUAL` or the Pi `externalEditor` setting.

See [extension loading](../README.md#activation).
