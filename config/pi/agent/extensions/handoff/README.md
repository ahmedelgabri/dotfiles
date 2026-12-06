# `/handoff`

A long session usually ends in compaction, and compaction removes detail without a warning. `/handoff <goal>` starts a focused new session instead. It shows you all the text that goes to the new session before Pi sends it.

```text
/handoff now implement this for teams as well
/handoff execute phase one of the plan
```

## Modes

| Mode        | Behavior                                                                    |
| ----------- | --------------------------------------------------------------------------- |
| TUI         | A loader shows progress. Press `Escape` to cancel the generation.           |
| RPC         | The same command, with no loader, because `custom()` needs a real terminal. |
| Print, JSON | The command refuses to run.                                                 |

## Workflow

1. The current model reads the conversation. It writes a self-contained prompt for the goal, with the context, the decisions, the files, and the next task. The extension records the usage of this request in the current session, so the footer and `/total-cost` include it.
2. The extension adds a session history to the prompt. The history lists the current transcript and its ancestors, newest first. It tells the reader that `pi --session <path>` opens any of them again.
3. The extension saves the prompt.
4. It opens a new session. The header of the new session links back to the current session.
5. It puts the prompt in the editor as a draft.
6. Edit the draft, then send it. Pi sends nothing to the new session before you do.

## Context that the model reads

The model reads the context after compaction:

- The latest compaction summary.
- The entries that the compaction kept.
- All entries after the compaction.

The model does not read messages that compaction removed, because the full branch of a long session can be larger than the context window of the model. These messages stay available in the linked transcripts.

## Files

The extension saves prompts to `${XDG_STATE_HOME:-$HOME/.local/state}/pi-handoff/<project>/<timestamp>.md`. `<project>` is the base name of the working directory.

- The extension never overwrites a file.
- Nothing deletes old files from this directory.
