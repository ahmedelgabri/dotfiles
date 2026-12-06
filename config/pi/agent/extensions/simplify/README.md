# `/simplify`

This extension finds ways to make code simpler, and applies them. Four separate Pi processes review the code. Then the current agent removes duplicate findings and applies cleanup that keeps the behavior.

The reviewers look at reuse, simplification, efficiency, and root-cause depth. This is a quality review. It is not a review for correctness or bugs.

## Requirements

- `pi`, `rg`, and `fd` on `PATH`.
- A selected model that a new Pi process can use.
- `jj` and `git` are optional. The extension uses them only to decide if it shows a warning.

The four reviewers use the model separately from the parent apply turn. The extension records the usage of each reviewer turn in the parent session, so the footer, `/session` and `/total-cost` include it. A reviewer that fails records nothing.

## Load and run

Home Manager links the extension when you rebuild. In a running Pi session, run `/reload` after the rebuild. To use the extension without a rebuild, start Pi with:

```sh
pi -e ~/.dotfiles/config/pi/agent/extensions/simplify/index.ts
```

Run `/simplify` in an idle interactive or RPC session. Print and JSON modes refuse the command, because Pi can stop before the apply turn is complete.

| Command                           | Scope                                             |
| --------------------------------- | ------------------------------------------------- |
| `/simplify`                       | All files under the current directory             |
| `/simplify src/`                  | All files under a path                            |
| `/simplify src/ lib/utils.ts`     | Several paths                                     |
| `/simplify "path with spaces.ts"` | A path with spaces                                |
| `/simplify cancel`                | Cancel the active review before the apply handoff |

- Paths are relative to the current directory.
- Quotes follow the [`/diff` argument rules](../diff/README.md#the-diff-command).
- If a path does not exist, the command stops before any reviewer starts.
- To review a file with the name `cancel`, use `/simplify ./cancel`.

The review does not need version control. It reviews the files as they are on disk, also uncommitted and untracked work. Outside a Jujutsu or Git repository, `/simplify` warns that you cannot revert the fixes with version control. Then it continues. In a repository, it shows no warning.

## Reviewers

Each reviewer uses the model and thinking level that are selected when the review starts. If Pi gives no thinking level for that model, the extension does not pass `--thinking`. Then the child uses its default.

The child processes use the installed `pi` executable, with its configured credentials and models.

The children get:

- The normal context files.
- The `--offline` flag.
- The tool allowlist `read,bash`.

The children do not get:

- The conversation history.
- Provider registrations that exist only in the session.
- Extension tools.
- Discovery of extensions, skills, prompt templates, and themes.

All reviewers get the same paths. Each reviewer gets one review angle. The reviewers:

- Survey the code with `rg` and `fd` through `bash`.
- Read the relevant files with `read`.
- Skip generated, vendored, and dependency code.
- Report a few high-impact findings with good evidence. They do not report a complete list.

The instructions tell the reviewers not to change files, not to run project code, and not to use network services. This is only an instruction. It is not a filesystem sandbox, because `bash` is available.

The efficiency reviewer reports retained closure data only when it can name the data and its lifetime. It does not think that a closure is a memory leak by itself.

### Failures

All four reviews must be successful. Each review stops after 15 minutes. On a large codebase, give narrower paths. Do not review everything at one time.

These problems stop the apply handoff:

- A failed reviewer.
- An incomplete response.
- A malformed JSON stream.
- Diagnostics on stderr.

There is one exception: the Pi warning `No models match pattern`. The reviewers use your settings, and Pi prints this warning for each `enabledModels` entry that is not in its catalog. If the model of the reviewer is missing, the reviewer still fails.

When you cancel, or the session stops, the extension stops the subprocesses.

## Apply

The parent agent:

1. Reads all reports.
2. Removes duplicate findings.
3. Checks each finding against the current code and the repository instructions.
4. Applies the smallest fixes.

The parent checks the files as they are when it applies the fixes. Thus edits that you make while the reviewers run do not cause old fixes. The parent skips false positives, behavior changes, and fixes that go far outside the reviewed paths. The prompt does not ask for a branch checkout or a history rewrite.

After the apply turn starts, use the normal Pi abort controls. Do not use `/simplify cancel`.

## Report files

The extension keeps the reports in a private `pi-simplify-*` temporary directory. The files have mode 0600.

- When a run fails or you cancel it, the extension deletes the directory.
- When a run is successful, the extension keeps the directory, so the parent can read the reports. The handoff message shows their paths. You can delete them after the apply turn.

## Tests

Requirements: Node 24 or later, Git, Jujutsu, and `pi` on `PATH`. Run from the repository root:

```sh
node --test config/pi/agent/extensions/simplify/simplify.test.ts
PI_E2E_MODEL=anthropic/claude-haiku-4-5 node --test config/pi/agent/extensions/simplify/simplify.e2e.test.ts
nix build .#checks.aarch64-darwin.pi-simplify
```

### `simplify.test.ts`

This suite runs offline.

The unit tests cover:

- Path parsing and validation.
- Parsing of reviewer output.
- The reviewer and apply prompts.
- Version-control detection in real Git, Jujutsu, and plain directories.
- Four reviewers at the same time, with the model and thinking level of the parent.
- Each failure mode, and the ignored missing-model warnings.
- Cancellation.
- The command lifecycle: the warning only outside version control, busy and headless sessions, `/simplify cancel`, and a silent shutdown.

The substitutes for the subprocesses are only in the unit tests.

The integration tests run the real `pi` CLI over RPC with an isolated agent directory. Its only model is a loopback endpoint, which the reviewer subprocesses also use. The tests:

- Run `/simplify` through the apply turn in a plain directory, with the warning.
- Do the same in a Git repository with path arguments, and in a Jujutsu repository, both without the warning.
- Pass when the settings name a model that is not in the catalog.
- Reject a missing path before any model request.
- Stop when the request of one reviewer fails.
- Cancel reviewers that wait on an endpoint that does not answer. Then they check that the connections close and that no report directory stays.

### `simplify.e2e.test.ts`

This suite runs `/simplify` through RPC with real reviewer subprocesses and a real model. It uses the credentials in your agent directory. It uses the default model, unless `PI_E2E_MODEL` names a different model.

The fixture is a plain directory without version control. In it, two call sites do the same work as an existing `slugify` helper. The parent must:

- Replace both call sites with the helper.
- Keep the behavior check of the fixture passing.
- Not make a repository.

This suite costs model usage. It does not run in the sandboxed Nix check. A failed run keeps its fixture and its RPC events for diagnosis.
