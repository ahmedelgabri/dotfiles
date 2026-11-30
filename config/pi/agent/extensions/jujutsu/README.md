# Jujutsu

This extension does two things in jj repositories:

- It shows the current jj change in the Pi footer.
- It blocks common Git write commands from the agent.

To find the repository, the extension goes up from the working directory of the session until it finds `.jj`. This works in colocated repositories and in secondary workspaces.

## Requirements

- `jj` on `PATH`.
- The shared `prompt_revs()` and `prompt_fields()` aliases in [`config/jj/config.toml`](../../../../jj/config.toml).

## Footer

The footer shows `[workspace] change[*][✗] bookmarks`. Only the terminal UI shows it.

| Part          | Meaning                                                                                                           |
| ------------- | ----------------------------------------------------------------------------------------------------------------- |
| `[workspace]` | The workspace name. Not shown for the default workspace.                                                          |
| `change`      | The change ID of the working-copy revision.                                                                       |
| `*`           | The working-copy revision is not empty.                                                                           |
| `✗` (red)     | The revision has conflicts.                                                                                       |
| `bookmarks`   | The bookmarks of the nearest bookmarked ancestors. They show also when the working-copy revision has no bookmark. |

The queries use `--ignore-working-copy`. Thus the `*` marker shows the revision that jj recorded. It does not show file edits that jj has not snapshotted.

The footer updates:

- When the session starts.
- When the operation heads of jj change.
- When you run `/jj-refresh`. Use it if file watching does not work.

If a query fails, the extension clears the footer. It does not show old data.

## Agent guard

In a jj repository, the extension:

- Adds a repository instruction to the system prompt.
- Blocks the common forms of `git add`, `git stage`, `git history`, and `git commit` that come through the `bash` tool.

Read-only Git commands stay available.

The guard uses regular expressions. It is not a shell parser and not a security boundary:

- It does not stop commands that do not come through the Bash tool.
- It uses the repository that it found when the session started. It does not follow `cd` in shell commands.

See [extension loading](../README.md#activation).
