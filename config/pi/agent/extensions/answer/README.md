# `/answer`

This extension finds the questions in the latest complete assistant response. Then it shows them in a form, where you type your answers. Run `/answer` or press `Ctrl+.` in the Pi terminal UI.

## Requirements

- A selected model.
- Working Pi credentials.

## How it finds the questions

The extension sends a separate model request to find the questions and their context. It is not a local text parser, so it can cost model usage. The extension records that usage in the current session, so the footer and `/total-cost` include it. It uses the first model that has authentication, in this order:

1. `openai/gpt-5.6-luna`
2. `anthropic/claude-sonnet-5`
3. The current model

The command stops in these cases:

- The latest assistant response is not complete. The command shows an error.
- The response has no questions. The command shows only a notification.

To add notes to the response by hand, with no model request, use [`/edit-answer`](../edit-answers/README.md).

## Keys in the form

| Key                 | Action                                                      |
| ------------------- | ----------------------------------------------------------- |
| `Tab` / `Shift+Tab` | Next / previous question                                    |
| `Enter`             | Next question. On the last question, open the confirmation. |
| `Shift+Enter`       | Add a new line                                              |
| `Up` / `Down`       | Previous / next question, when the answer editor is empty   |
| `Esc` / `Ctrl+C`    | Cancel                                                      |

## Confirmation

| Key                     | Action              |
| ----------------------- | ------------------- |
| `Enter` or `y`          | Send all answers    |
| `Esc`, `Ctrl+C`, or `n` | Go back to the form |

The extension marks a question with no answer as `(no answer)`. When you send the answers, the extension adds the questions and answers to the conversation. It starts an agent turn immediately. It does not put a draft in the editor.

See [extension loading](../README.md#activation).
