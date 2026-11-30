# Headless mode

A run without a UI has nobody to answer questions. If the agent asks a question in such a run, the run ends with a question and no result. This extension prevents that. It has no commands or settings.

## When it applies

| Run                                            | Gets the section                                                              |
| ---------------------------------------------- | ----------------------------------------------------------------------------- |
| `pi -p`                                        | Yes                                                                           |
| `pi --mode json`                               | Yes                                                                           |
| [`/loop`](../loop/README.md) iterations        | Yes. `/loop` also gives its children a similar instruction, so they get both. |
| Interactive sessions                           | No                                                                            |
| RPC sessions                                   | No. An RPC client can answer through its own UI.                              |
| [`/simplify`](../simplify/README.md) reviewers | No. `/simplify` starts them with `--no-extensions`.                           |

## What it adds

When `ctx.hasUI` is false, the extension adds a `<headless>` section to the system prompt. The section tells the agent to:

- Make reasonable assumptions, and state them.
- Not offer more work or ask for input.
- Report what it did.
- Explain any blocker in its final response.

The extension adds the section through `systemPromptOptions.sections`. It does not return a `systemPrompt`. A returned prompt replaces the full prompt. Then Pi loses the sections and guidelines that extensions add later, such as the [jujutsu](../jujutsu/README.md) guideline.
