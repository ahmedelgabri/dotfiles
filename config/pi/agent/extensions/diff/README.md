# `/diff` — Browser-Based Diff Review Extension

This Pi extension opens a diff in a local browser tab. The diff can be the working tree, a git ref, a git range, a jj revision, or a GitHub pull request. In the tab, you and Pi can add annotations, and each side sees them immediately.

The extension saves annotations on disk for each repository and diff source. When you close the same diff and open it again, the previous review comes back.

## Quick start

1. Run a `/diff` command:
   - `/diff` reviews the current jj revision stack or Git branch against `main` or `master`. If no base resolves, or the branch diff is empty, it shows the working diff.
   - `/diff --` or `/diff <flags…>` reviews the current working diff. In Git, a branch diff shows only commits. Use `/diff --` to see uncommitted changes.
   - `/diff <ref>`, `/diff pr <n>`, `/diff jj <revset>`, or a GitHub PR or commit URL reviews other diffs.
2. A local HTTP server starts, and your browser opens.
3. You and the agent add comments on specific lines. Both sides see them immediately.
4. Click **Send annotations to pi**. Pi gets all annotations and an optional cover note as a message.

The extension saves annotations under `$PI_CODING_AGENT_DIR/diff/<repo>/<source>.json`.

## Why this exists

Pi has good CLI support for code review, but a 2000-line diff is hard to read in a chat window. This extension lets a real browser show the diff:

- [`@pierre/diffs`](https://www.npmjs.com/package/@pierre/diffs) shows the diff with syntax highlighting.
- [`@pierre/trees`](https://www.npmjs.com/package/@pierre/trees) shows the file tree.
- Syntax highlighting uses the [`@pierre/highlights`](https://diffs.com/highlights) WebAssembly backend when `canUseWASM()` reports support. If not, it uses shiki-js.

Pi stays an active reviewer. It can add comments, reply to your comments, and respond to your final review notes.

## High-level architecture

```mermaid
flowchart LR
    classDef ext fill:#1e1b4b,stroke:#8b5cf6,color:#f1f1f3
    classDef tui fill:#0f172a,stroke:#38bdf8,color:#f1f1f3
    classDef br fill:#064e3b,stroke:#22c55e,color:#f1f1f3
    classDef vcs fill:#3f1d1d,stroke:#ef4444,color:#f1f1f3

    subgraph TUI["pi TUI / RPC"]
        cmd["/diff &lt;args&gt;"]:::tui
        followUp["follow-up message<br/>to pi"]:::tui
    end

    subgraph EXT["Extension process"]
        direction TB
        idx["<b>index.ts</b><br/>ReviewSession registry"]:::ext

        subgraph VCSMOD["vcs.ts"]
            resolve["resolveDiffRequest"]:::ext
            snap["load*Snapshot →<br/>DiffSnapshot"]:::ext
            confl["loadConflictFiles"]:::ext
        end

        store["<b>annotations-store.ts</b><br/>JSON per (repo, source)"]:::ext

        subgraph HTTP["HTTP server · 127.0.0.1:rand · token-guarded"]
            shell["GET /<br/>html.ts shell + import map"]:::ext
            apiDiff["GET /api/diff<br/>GET /api/conflicts"]:::ext
            apiSse["GET /api/events (SSE)"]:::ext
            apiAnn["POST /api/annotations(*)<br/>POST /api/replies(*)<br/>POST /api/conflicts/write"]:::ext
            apiSubmit["POST /api/submit<br/>POST /api/cancel"]:::ext
        end

        subgraph TOOLS["Tools exposed to pi"]
            tAnn[diff_annotate]:::ext
            tRep[diff_reply]:::ext
            tList[diff_list_annotations]:::ext
        end
    end

    subgraph BROWSER["Browser tab"]
        client["<b>client.js</b> · Preact UI<br/>@pierre/diffs · @pierre/trees<br/>marked + DOMPurify"]:::br
    end

    subgraph EXTERN["External processes / CDN"]
        git[(git)]:::vcs
        jj[(jj)]:::vcs
        gh[(gh)]:::vcs
        cdn[(esm.sh)]:::vcs
    end

    cmd --> idx
    idx --> VCSMOD
    VCSMOD -->|pi.exec| git & jj & gh
    idx <--> store
    idx --- HTTP
    idx --- TOOLS

    shell <-->|HTML| client
    apiDiff <-->|JSON| client
    apiSse -.->|annotations event| client
    client -->|POST| apiAnn
    client -->|POST| apiSubmit
    client -.->|ESM import| cdn

    tAnn -->|push + broadcast| apiSse
    tRep -->|push + broadcast| apiSse
    apiSubmit -->|pi.sendUserMessage| followUp
```

The extension never sends the diff through the Pi chat history. It calls git, jj, and gh directly with `pi.exec(...)`, and sends all data to a sandboxed local server. Only the final review summary goes into the conversation.

## End-to-end sequence

```mermaid
sequenceDiagram
    autonumber
    actor U as User
    participant P as pi (TUI)
    participant E as Extension
    participant B as Browser
    participant V as git / jj / gh

    U->>P: /diff pr 42
    P->>E: command "diff" handler
    E->>V: gh pr view --json …
    V-->>E: PR metadata
    E->>V: gh pr diff --patch
    V-->>E: unified patch
    E->>E: loadPersistedAnnotations()
    E->>E: start HTTP server on 127.0.0.1:rand
    E-->>U: open browser (URL + token)

    B->>E: GET /?token=…
    E-->>B: HTML shell + import map
    B->>E: GET /api/diff
    E-->>B: DiffSnapshot { patch, files, source }
    B->>E: GET /api/events (SSE)
    Note over B,E: SSE keep-alive every 25s

    P->>E: diff_annotate(path, line, text)
    E->>E: persist annotation
    E-->>B: event: annotations

    U->>B: type reply, submit
    B->>E: POST /api/replies
    E->>E: persist reply
    E-->>B: event: annotations

    U->>B: click "Send annotations to pi"
    B->>E: POST /api/submit
    E->>P: pi.sendUserMessage(summary)
    P-->>U: pi resumes / replies
```

## File layout

| File                   | Role                                                                                                                                                                                                                                     |
| ---------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `index.ts`             | Extension entrypoint. Registers the `/diff` command and the three `diff_*` tools. Manages the `ReviewSession`s, and serves the HTTP API.                                                                                                 |
| `vcs.ts`               | Decides where the patch comes from. Parses the `/diff` arguments, calls `jj`, `git`, or `gh`, parses unified-diff headers into `DiffFile[]`, and finds merge conflicts.                                                                  |
| `annotations-store.ts` | Saves annotations on disk. One JSON file for each repository and source, written with an atomic rename. Also reads the legacy single-file format.                                                                                        |
| `prefs.ts`             | Saves UI preferences on disk: sidebar widths and global line wrapping. One global JSON file, written with an atomic rename. It survives the random server port, which resets browser `localStorage`.                                     |
| `html.ts`              | A small HTML shell with an `importmap` that loads Preact, htm, marked, DOMPurify, `@pierre/diffs`, and `@pierre/trees` from `esm.sh`. Inlines `client.js` and `styles.css`. The CSP allows `wasm-unsafe-eval` for the Highlights lexers. |
| `client.js`            | Preact UI: file tree, diff view, annotation threads, merge-conflict editor, and SSE connection. Plain JS, so no build step is necessary.                                                                                                 |
| `styles.css`           | UI styles, light and dark with `light-dark()`.                                                                                                                                                                                           |

## Browser sidebar controls

When the file sidebar has focus, use these keys:

| Key | Action                        |
| --- | ----------------------------- |
| `j` | Open the next edited file     |
| `k` | Open the previous edited file |

If the file is in a collapsed folder, the sidebar expands its parent folders. For large trees, the sidebar toolbar has **Collapse all** and **Open all** buttons.

To resize a sidebar, drag its divider. You can also focus the divider and use the arrow keys. The server uses a new random port for each session. Browser `localStorage` belongs to one origin, so it would reset each time. Thus the server saves the widths through `POST /api/prefs` and gives them to the page when it loads.

### Line wrapping

The header has **Wrap all** and **Wrap file** controls:

- **Wrap all** sets the default for all files. It saves the setting through `/api/prefs`. Horizontal scrolling is the initial default.
- **Wrap file** overrides that setting for the selected file during the active review.
- When you change **Wrap all**, the per-file overrides are cleared, so the new global setting applies to all files.

Regular diffs and merge-conflict files both use the selected mode.

## The `/diff` command

`/diff [args…]` accepts several forms. The extension tries them in order, and the first match wins:

| Form                                                                                             | Meaning                                                                                                                                                                                                                                                                        |
| ------------------------------------------------------------------------------------------------ | ------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------ |
| `/diff`                                                                                          | Default branch diff. In a jj repository, uses `jj diff --git -r <base>..@`. If not, uses `git diff <base>...HEAD`. `<base>` is `main`, `master`, `trunk()` (jj), or the remote default branch (git). If no base resolves, or the branch diff is empty, shows the working diff. |
| `/diff --` / `/diff <flags…>`                                                                    | Working diff. In a jj repository, uses `jj diff --git`. If not, uses `git diff HEAD`. Passes the other arguments to the VCS (for example `/diff -- src/`).                                                                                                                     |
| `/diff pr [target]`                                                                              | GitHub PR, with `gh pr diff [target] --patch`. `target` can be `123`, `#123`, `pull/123`, a branch name, or a PR URL. `pull`, `pull-request`, and `pullrequest` are aliases for `pr`.                                                                                          |
| `/diff <github-pull-url>`                                                                        | The same as above. The extension finds the URL automatically.                                                                                                                                                                                                                  |
| `/diff #123` / `/diff 123`                                                                       | PR number. The extension also tries `123` as a PR if it is not a valid git ref.                                                                                                                                                                                                |
| `/diff ref <ref>` / `/diff commit <ref>` / `/diff show <ref>`                                    | `git show <ref>` for commits. `git diff <range>` for `A..B` and `A...B`.                                                                                                                                                                                                       |
| `/diff <ref>`                                                                                    | Automatic: tries a jj revset, then a git range or ref, then a PR number. If none match, shows the working diff.                                                                                                                                                                |
| `/diff jj <revset>` / `/diff rev <revset>` / `/diff revision <revset>` / `/diff revset <revset>` | Always uses `jj diff --git -r <revset>`.                                                                                                                                                                                                                                       |
| `/diff <github-commit-url>`                                                                      | Takes the SHA from the URL and runs `git show`.                                                                                                                                                                                                                                |
| `… -- <pathspec…>`                                                                               | Limits the diff to paths. Works for the working diff, git refs, and jj revisions. PR diffs do not support it yet.                                                                                                                                                              |

If the patch is empty **and** there are no merge conflicts, the command shows a notification and stops. It does not open a browser.

## Tools registered for pi

These tools are the only access that Pi has to the live review.

### `diff_annotate`

Adds a Markdown annotation to a specific line or range.

```jsonc
{
	"path": "src/foo.ts", // exactly as reported by /api/diff
	"side": "additions", // or "deletions"
	"line": 42,
	"endLine": 47, // optional, defaults to line
	"text": "This early-return swallows the error from `parse()`.",
}
```

The browser shows the annotation immediately through SSE.

### `diff_reply`

Replies to an existing thread.

```jsonc
{"annotationId": "a-abc123", "text": "Good catch — fixed in next patch."}
```

### `diff_list_annotations`

Returns all annotations of the current session, with replies, as JSON. Pi uses it to see what it already said.

All three tools need an _active_ session. Without one, they fail with `No active /diff review session`. Thus Pi cannot lose comments without a warning after you close the tab.

## HTTP API

- All endpoints listen on `127.0.0.1`, on a random ephemeral port.
- Each request needs `?token=<24-byte-hex>`. The extension makes a new token for each session, and shows it in the review URL with `ctx.ui.notify`. The token and the `127.0.0.1` address stop other network hosts from using the server.
- The server sends SSE keep-alive comments every 25 s.
- Request bodies can be at most 1 MiB. The server cuts annotation and reply text at 10 000 characters, and review notes at 20 000.

## Annotation persistence

The extension stores annotations by `(repoRoot, source.key)`:

- The same working diff keeps its threads across sessions.
- The threads of a PR follow its URL and head commit. The source key combines the URL from `gh pr view` with `headRefOid`. Thus a PR number, URL, or branch name use the same store, and a new head SHA starts a new store.
- `git ref abc123^` and `git ref abc123` get different stores, because they resolve to different commits.

The extension writes files atomically (`writeFile` to `*.tmp`, then `rename`) under:

```
$PI_CODING_AGENT_DIR/diff/<sanitized-repo-path>/<source-segment>.json
```

`<source-segment>` looks like `pr-42-abcdef012345-<sha>.json`, `working-<sha>.json`, or `jj-<revset>-<commit>-<sha>.json`.

The extension also reads the legacy single-file format (`$PI_CODING_AGENT_DIR/diff-annotations.json`) if it exists. It always writes the new layout.

To change the paths, set these variables:

| Variable                   | Default                                                      |
| -------------------------- | ------------------------------------------------------------ |
| `PI_CODING_AGENT_DIR`      | `~/.pi/agent`                                                |
| `PI_DIFF_ANNOTATIONS_DIR`  | `$PI_CODING_AGENT_DIR/diff`                                  |
| `PI_DIFF_ANNOTATIONS_PATH` | `$PI_CODING_AGENT_DIR/diff-annotations.json` (legacy reader) |
| `PI_DIFF_PREFS_PATH`       | `$PI_CODING_AGENT_DIR/diff/ui-prefs.json`                    |

## Merge-conflict editor

When the extension loads a diff, it asks the VCS for the files with conflicts. It gives them through `/api/conflicts`.

- Git uses `git diff --name-only --diff-filter=U`.
- Jujutsu uses `jj file list` with a template that selects the conflicted entries and prints NUL-delimited paths. This includes conflicts from merge parents, also when the working diff is empty. It keeps whitespace in file names.

The browser shows a side-by-side editor. When you save through `/api/conflicts/write`, the extension writes the file back into the repository. For Git, it also stages the file when no conflict markers remain. Marker detection supports Git, and the Jujutsu `diff`, `snapshot`, and `git` styles.

Conflict files must already exist. `safeRepoFilePath` resolves the repository root and the target to their real paths before it checks containment. It rejects:

- Absolute paths.
- Targets outside the repository, also file and directory symlinks that point outside.

Symlinks to files in the repository stay usable.

## Lifecycle & cleanup

- Each `/diff` command makes one `ReviewSession`. `activeSessions` tracks all live sessions.
- `currentSession` is the session that started last. The `diff_*` tools use this session.
- `POST /api/cancel` (the Cancel button) marks the session as finished. After 250 ms, it stops the HTTP server and the SSE clients.
- `POST /api/submit` formats the review with `formatReviewMessage`. If Pi is idle, it calls `pi.sendUserMessage(...)`. If not, it calls `pi.sendUserMessage(..., { deliverAs: 'followUp' })`. The session continues, so Pi can still add annotations while it answers.
- The Pi `session_shutdown` event, for example when you quit the TUI, closes all active sessions.

## Requirements

- Node 18 or later. Pi loads the extension, so you do not need to install anything else.
- A working `git`, `jj`, or `gh` on `$PATH`, for the `/diff` forms that you use. PR mode needs a successful `gh auth status`.
- A Pi session with a UI (`ctx.hasUI` must be true). RPC works. Print and JSON modes do not.
- HTTPS access to `esm.sh` the first time you open the UI. The UI loads ESM modules from this CDN, and the browser caches them.
- A default browser. On macOS, the extension uses `open`. On other systems, it uses `xdg-open`. If that fails, the TUI shows the URL.

## Security notes

- The HTTP server listens only on `127.0.0.1`. **Every** request needs the token, also SSE. Without the token, the server returns `403`.
- Conflict writes can go only to paths in the repository.
- The extension uploads no diff content or annotation text. The browser loads only ESM modules from `esm.sh`.

## Tests

Requirements: Node 24 or later, Git, and Jujutsu on `PATH`. Run from the repository root:

```sh
node --test config/pi/agent/extensions/diff/diff.test.ts
node --test config/pi/agent/extensions/diff/diff.e2e.test.ts
nix build .#checks.aarch64-darwin.pi-diff
```

`diff.test.ts` has offline unit and integration tests. They cover:

- Argument and patch parsing.
- Annotation persistence and limits.
- Preferences, also line wrapping.
- Real Git and Jujutsu repositories.
- Symlink containment.
- Jujutsu conflict discovery and resolution. The tests use real merges for all three Jujutsu marker styles.

The tests use the Node test runner and its TypeScript support, so no test framework or transpiler is necessary. The local `package.json` declares these files as ES modules.

`diff.e2e.test.ts` also needs `pi` on `PATH`. It starts the real extension over RPC and tests:

- The token-protected HTTP API.
- Annotations, replies, and SSE.
- Persistence when you open the diff again.
- Conflict writes.
- Shutdown.

It makes temporary repositories and an isolated Pi configuration. It removes the browser launchers, to test the URL fallback. It makes no model calls and no external network requests. It does not test browser rendering or GitHub PR mode. It does not run in the sandboxed Nix check.

## Extending

The parts are small on purpose:

- **New diff source:** add an `is*Command` predicate and a branch in `resolveDiffRequest`, and a `load*Snapshot` function in `vcs.ts`. The function must return a `DiffSnapshot` with a unified-diff `patch` and a stable `source.key`. Then rendering, persistence, and tools work with no other change.
- **New tool:** register it in `registerTools` in `index.ts`. Use `requireSession()` to get the active session.
- **Different UI:** replace `client.js`. The HTTP API is the contract.
