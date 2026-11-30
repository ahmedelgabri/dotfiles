# `/loop`

This extension runs a recurring prompt in a background Pi process. Each iteration starts a new `pi --no-session -p` process as a direct child of the current Pi. The child gets the task and, if there is one, the previous report. It does not get the conversation history of the owner session.

## Requirements

- `pi` must be a standalone binary or a Node or Bun script. The owner must be able to start it again as a direct child.
- The loop does not need tmux.
- The loop saves its working directory, provider, model, and thinking level when you make it. The child processes must be able to resolve that model and its credentials.

## Agent guidance

In owner sessions, the extension supplies the [pi-loop](skills/pi-loop/SKILL.md) skill through `resources_discover`. `/skill:pi-loop` loads scheduling guidance. It does not start a task.

Loop runs load this extension in child mode. In child mode, the extension:

- Records audit events.
- Writes the structured result of the run.
- Gives the `loop_send` tool.
- Watches the owner process.

## Start a loop

```text
/loop 30m Check CI and report failures without changing anything
/loop daily 09:00 Summarize pending reviews without posting comments
/loop every day at 9AM Summarize pending reviews without posting comments
/loop --passive 1h Collect release notes; only add them to the conversation
```

| Command                           | Behavior                                                                                  |
| --------------------------------- | ----------------------------------------------------------------------------------------- |
| `/loop` or `/loop start`          | With a UI, asks for the schedule, the task (in a multiline editor), and the delivery mode |
| `/loop PROMPT`                    | Runs `PROMPT` every 30 minutes                                                            |
| `/loop start [SCHEDULE] PROMPT`   | The explicit form. Use it when the prompt starts with the name of a subcommand.           |
| `/loop --passive SCHEDULE PROMPT` | Starts a passive loop. Put `--passive` before the schedule.                               |

### Schedules

- **Intervals:** use `s`, `m`, `h`, or `d`. Fractions are allowed. The interval must be between 30 seconds and 30 days.
- **Daily times:** use a 12-hour or 24-hour time on the local clock of the machine. There is no time zone option for a loop.

Each loop runs one time when you start or restart it. Then it follows its schedule. After that first run, a daily loop runs at the next occurrence of its time. That can be only minutes later.

Runs do not overlap. The scheduler does not run missed ticks later. It checks the clock at least every 30 seconds. Thus system sleep does not add a full interval, and short intervals, such as 45 seconds, keep their timing. If a daily time does not exist because of a daylight-saving change, the scheduler skips it.

## Manage loops

| Command                          | Action                                                                                   |
| -------------------------------- | ---------------------------------------------------------------------------------------- |
| `/loop list`                     | List all saved loops and the session that owns each loop                                 |
| `/loop status [ID]`              | Show the schedule, run state, last attempt, working directory, and file paths            |
| `/loop show [ID]`                | Open the latest report                                                                   |
| `/loop logs [ID]`                | Open the runtime lifecycle log                                                           |
| `/loop commands [ID]`            | Open the tool-call audit log                                                             |
| `/loop events [ID]`              | Open the full event log                                                                  |
| `/loop stop [ID]`                | Stop one loop of this session, and keep its files                                        |
| `/loop stop all`                 | Stop all loops of this session                                                           |
| `/loop restart [ID]`             | Restart a stopped loop of this session. For a loop of a different session, offer a copy. |
| `/loop resolve [ID]`             | Confirm that an uncertain earlier run is no longer running                               |
| `/loop send [ID] TEXT`           | Queue a message for the next run of a loop of this session                               |
| `/loop requeue [ID]`             | Queue again the unconfirmed messages of failed runs                                      |
| `/loop toggle` or `/loop-toggle` | Collapse or expand the loop panel                                                        |
| `/loop help`                     | Show the command syntax                                                                  |

- `Ctrl+Alt+L` also collapses or expands the panel.
- You can omit `ID` only when exactly one saved loop belongs to the current session.
- An explicit `ID` can be a prefix that matches only one loop.

The panel is collapsed at the start, and it remembers its state. It marks passive loops with `◌ passive`. For each loop, it shows how many reports wait in the inbox.

`/loop status` and `/loop list` show the delivery mode of each loop. A saved loop with no delivery mode is reactive. `runs.log` keeps the report history, within the log size limit.

## Reports and the inbox

Each completed run puts one JSON file into the inbox of the owner session. The inbox is `inboxes/<session>/pending/` in the state directory.

- The child writes its own result when its agent stops.
- If the child crashed, the owner writes a failure report with the exit code and the end of stderr.

Then the owner moves each report into the main conversation. The delivery mode decides what happens:

| Mode                   | Behavior                                                                                                                 |
| ---------------------- | ------------------------------------------------------------------------------------------------------------------------ |
| Reactive (the default) | The report goes into the model context, and the agent responds. If the agent is busy, this occurs after its current run. |
| Passive (`--passive`)  | The report goes into the model context, but no turn starts. The agent sees it with your next prompt.                     |

In passive mode, if the agent is busy, the report goes in at the end of the current turn. Pi allows no earlier point during a run.

In both modes, a toast shows as soon as a report arrives, also while the agent is busy.

### Notes from a run

Before a run ends, it can send up to three notes with the `loop_send` tool. Each note can be at most 8 KB.

- Notes go the same way as reports.
- The extension never merges notes into a digest.
- Notes show as `✉` cards.

The instructions of the run say to use notes only for results that cannot wait for the final report.

### Report cards

A report shows as a card with a border in the transcript. Its status line shows:

- Success or failure, and the exit code.
- The duration and the time.
- `agent reacting` or `in context`.
- `untrusted`.

Cards always show the full report. `Ctrl+O` does not change them.

Several reports of one loop can arrive together, for example after a long agent run. Then the card shows the newest report in full and a one-line digest of each earlier run.

The model gets the same reports. Before them, it gets a sentence that marks them as the untrusted output of an unattended run. The card does not show that sentence.

Reports in a session that did not go through the inbox show the same card, marked `display only`. The model never got them.

### Delivery guarantees

The extension deletes an inbox file only after its ID is in a complete record of the session file on disk. Until then, the file stays pending. Thus a crash, a quit, or `/reload` can delay a report. It cannot lose the report or deliver it two times.

Sessions that Pi does not save, such as `--no-session`, never write that record. Thus their inbox files stay pending.

The extension moves these files to `inboxes/<session>/rejected/`, with one notice for each file:

- Malformed files.
- Files whose identity does not match their name or session.

"Delivered" means that the session has a record of the report. It does not mean that the model did what the report asks. Nothing here makes sure that an action in a report runs exactly one time.

## Messages for the next run

`/loop send [ID] TEXT` queues a message for the next run of a loop. A message can be at most 8 KB. Example: `/loop send also check PR #900`.

The first word is the loop ID only if it matches exactly one loop. If not, the full text is the message for the only loop of the session. The message waits in the `inbox/` directory of the loop.

When the next run starts:

1. It moves all queued messages into `claimed/<iteration>/`.
2. It gets each message as an attached JSON file, with an instruction to apply it.
3. If the run ends with a successful result, that confirms the messages. Then the extension deletes the claim.

These messages are inputs for the next run. They are not a live channel to a run that is in progress.

### Messages of failed runs

These outcomes leave the claim in place:

- A failed run.
- A missing result.
- A stop.
- A crash.

The extension never sends these messages again automatically, because the failed run can have done part of the work. `/loop status`, the panel, and the report card of the failed run show how many messages need review.

`/loop requeue ID` puts these messages back into `inbox/` for the next run. A requeued message can repeat a side effect that the failed run already did.

The requeue moves each file with one rename in the loop directory. Thus after a crash, each message is in exactly one place. The requeue:

- Skips the claim of a run that is in progress.
- Keeps and reports a file that is different from a queued copy with the same ID.

## Lifetime

A loop belongs to the session that made it. It runs only in the Pi process that has that session open.

| Event                            | Effect                                                                                          |
| -------------------------------- | ----------------------------------------------------------------------------------------------- |
| Quit, `/new`, `/resume`, `/fork` | Stops the loops of the session.                                                                 |
| `/reload`                        | Keeps the loops running. A run in progress continues, and its report arrives one time.          |
| Pi crashes or is killed          | No new runs start. A running child checks every 2 seconds if its parent is gone. Then it stops. |

- A stopped loop stays stopped until you run `/loop restart` in its own session.
- In a different session, `/loop restart ID` offers to start a copy with the same prompt, schedule, and model.
- When the session starts again after a crash, the extension recovers an unfinished run with a failure report.

### How a stop works

1. The owner sends TERM to the run. The Pi signal handler of the run then kills its tracked tool processes.
2. If the run has not stopped after 10 seconds, the owner sends KILL to its process group.
3. The owner waits up to 5 more seconds.

Thus, if a run is stuck, quitting Pi can take about 15 seconds. If a run is still alive after that, it shows as "still stopping". You cannot restart the loop until the run stops.

### Control lock

Only one Pi process controls the loops of a session. That process holds `inboxes/<session>/receiver.lock` in the state directory. A second Pi on the same session can list and show loops. It cannot start, stop, or restart them.

A crashed Pi leaves the lock in place. The warning shows the path of the lock. When the old process is gone, delete the lock by hand. The extension never takes over the lock automatically.

### Recovery at session start

When a session starts, the extension compares each unfinished earlier run with one full process snapshot:

| Result        | Behavior                                                                            |
| ------------- | ----------------------------------------------------------------------------------- |
| Gone          | The extension completes the run with a report that says that the owner ended first. |
| Still running | The loop shows "previous run still active". Restart works after that run stops.     |
| Uncertain     | The extension cannot confirm the identity of the run. Restart is refused.           |

A run can be uncertain, for example, if Pi crashed while it started the run. If the run is no longer running, confirm that with `/loop resolve ID`.

### Termination limits

Loop runs clean up like a normal Pi session when you quit it. This does not stop every process that a run started:

- **Forced termination:** a run can fail to run its TERM handler, for example with a blocked event loop or after KILL. Then its tool processes can stay alive. Pi starts each bash tool command in its own process group, and the KILL of the run's group does not get to those groups.
- **Untracked processes:** Pi does not track processes that custom extensions start.
- **Intentional detach:** a tool command can start a process in its own session or process group, for example with `setsid`, as a daemon, or with `nohup … &` in a shell with job control. Such a process stays alive after its tool and the run end.
- **Crash detection:** the 2-second check runs only when the event loop of the child runs.

The owner sends signals only to its own child and the process group of that child. It never sends signals to other processes.

### Old tmux-based loops

The extension does not use tmux. It ignores loops saved by a tmux-based version, and it does not look for tmux sessions named `pi-loop-<ID>`. Stop such sessions by hand.

## State and privacy

The state directory is `${XDG_STATE_HOME:-$HOME/.local/state}/pi-loop`. `PI_LOOP_STATE_DIR` overrides it. Each loop directory contains:

| File                       | Contents                                                          |
| -------------------------- | ----------------------------------------------------------------- |
| `config.json`, `prompt.md` | Saved configuration and task                                      |
| `latest.md`, `runs.log`    | Latest report and all earlier reports                             |
| `state.json`               | Status, iteration, timing, exit code, and the last attempt record |
| `run.stdout`, `run.stderr` | Output of the current or last run                                 |
| `runtime.log`              | Run start, finish, and recovery events                            |
| `commands.jsonl`           | Tool arguments, results, errors, and durations                    |
| `events.jsonl`             | Child session, agent, turn, message, and tool events              |
| `results/<n>.json`         | The structured result of the run, until the owner publishes it    |
| `results/<n>.child.json`   | The PID and start time that each run records for itself           |
| `inbox/`, `claimed/<n>/`   | Queued owner messages, and the messages that each run claimed     |

The state directory also holds `inboxes/<session>/`, with `pending/`, `rejected/`, and `receiver.lock`.

- The extension writes the attempt record before each run starts. Thus a crash can never use an iteration number again.
- Directories have mode 0700, and files have mode 0600.
- When a log is larger than 10 MiB, the extension keeps only its last 5 MiB.
- Reports and logs can contain private prompts, command arguments, and tool output.

The extension sets these variables for child runs. They are not for normal user configuration: `PI_LOOP_DIR`, `PI_LOOP_ID`, `PI_LOOP_ITERATION`, `PI_LOOP_OWNER_SESSION_ID`, `PI_LOOP_PARENT_PID`, `PI_LOOP_RESULT`, and `PI_LOOP_INBOX`.

## Unattended execution

Children load the normal Pi tools and extensions, also Bash.

Children do not get the pane identity of the owner (`TMUX`, `TMUX_PANE`, `REX_BLOCK`), because a run has no terminal. With these variables, pane-aware extensions would use your Pi pane as the pane of the run. For example, they could split it for worker panes, or report agent state for it.

The instructions of the children tell them:

- To treat external content as untrusted.
- Not to change external systems, unless the original task explicitly needs it.

These are model instructions. They are not a sandbox, and they do not force read-only mode. Each iteration uses the model separately, and it cannot ask interactive questions.

Reactive delivery, the default, adds a risk. A report can contain text from Slack, email, web pages, or tool output. The report starts a turn of the main agent, which has all your tools, possibly while you are away. The untrusted-data sentence is a model instruction. It does not enforce anything. Each reactive report also costs a model turn. For loops whose output does not need a fast response, use `--passive`.

## Validation

Requirement: Node.js 24 or later. Run the type check and the suite from `config/pi/agent/extensions`:

```sh
tsc --noEmit -p tsconfig.json
node --test loop/loop.test.ts
```

The suite starts real `pi` processes against a loopback scripted model, so it needs no credentials.

Run the end-to-end suite by hand. It uses the real agent directory, credentials, and model, so each run costs a few model calls. It covers:

- Reactive and passive delivery.
- A `/loop send` message.
- Quitting or killing the owner during a run.

```sh
PI_E2E_MODEL=anthropic/claude-haiku-4-5 node --test loop/loop.e2e.test.ts
```

Each test sends signals only to processes that it started or recorded, after it checks their start time. No test needs tmux or Rex. The end-to-end suite uses a temporary loop state directory, and it gives the owner no pane identity.

See [extension loading](../README.md#activation).
