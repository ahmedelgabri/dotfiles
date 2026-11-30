# Todos

This extension keeps tasks in files. Use the `/todos [search]` command or the `todo` tool. All sessions that use the same storage directory share the tasks. The tasks are not only in the conversation history.

## Interactive manager

Run `/todos` to see the tasks. Run `/todos search terms` to start with a search. The search matches IDs, titles, tags, status, and assignment data.

| Key            | Action                                            |
| -------------- | ------------------------------------------------- |
| Type           | Filter the tasks                                  |
| `Up` / `Down`  | Select a task                                     |
| `Enter`        | Open the action menu of the task                  |
| `Ctrl+Shift+W` | Put a prompt to work on the task in the Pi editor |
| `Ctrl+Shift+R` | Put a refinement prompt in the Pi editor          |
| `Esc`          | Close, or go back                                 |

The selection keys follow the key bindings in your Pi configuration.

The action menu has these actions: view, work, refine, close or reopen, release, delete, and two clipboard actions.

- The work and refine actions do not send the prompt automatically.
- The refinement prompt tells the agent to ask about missing details before it writes the task again.
- The detail view scrolls by line and by page. In the detail view, `Enter` selects work.
- Deletion from the menu asks for confirmation.

Without a UI, `/todos` prints the task list. It ignores the search argument. The `todo` tool is also available without a UI.

## Agent tool

| Action     | Input and behavior                                                           |
| ---------- | ---------------------------------------------------------------------------- |
| `list`     | List the tasks that are not closed. Assigned tasks come first.               |
| `list-all` | List all tasks, also the closed tasks                                        |
| `get`      | Read a task by `id`                                                          |
| `create`   | Needs `title`. Can also set `body`, `tags`, and `status`.                    |
| `update`   | Needs `id`. Replaces the `title`, `body`, `tags`, or `status` that you give. |
| `append`   | Needs `id`. Adds the Markdown `body` to the end.                             |
| `claim`    | Assign an open task to the current session                                   |
| `release`  | Remove the session assignment                                                |
| `delete`   | Delete the task by `id`. There is no confirmation step.                      |

A task ID has eight hexadecimal characters. Pi shows it as `TODO-deadbeef`. Tool calls accept that form or the raw ID.

The default status of a task is `open`. The statuses `closed` and `done` mean that the task is closed. When a task closes, its assignment is cleared.

## Assignment

Claim a task before you work on it. Release or close it when you are done.

- `claim` and `release` refuse a task that another session has, unless you give `force: true`.
- The release action in the interactive manager always forces the release.
- Assignment helps sessions work together. It does not protect the files: `update`, `append`, and `delete` work on any task.

## Storage

The default directory is `.pi/todos`, relative to the current working directory. To use another directory, set `PI_TODO_PATH` to an absolute path or to a path relative to the working directory. The extension makes the directory when a session starts.

Each task is a file, `<id>.md`:

1. A JSON front-matter object. It is not YAML.
2. A blank line.
3. Optional Markdown.

The front matter has `id`, `title`, `tags`, `status`, `created_at`, and optionally `assigned_to_session`.

A `.lock` file for each task protects changes. The extension removes the lock after the change. If a lock is older than 30 minutes, the extension asks in the UI before it takes the lock.

## Cleanup

Set the cleanup policy in `<todo-directory>/settings.json`. These are the defaults:

```json
{
	"gc": true,
	"gcDays": 7
}
```

When a session starts, the extension deletes closed tasks whose `created_at` is older than `gcDays`. The age starts at creation, not at closing. Thus an old task can be deleted at the next startup after you close it. To keep closed tasks, set `gc` to `false`.

See [extension loading](../README.md#activation).
