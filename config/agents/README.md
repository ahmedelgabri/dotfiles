# Agent skills

Put skills for all agent harnesses in [skills/](./skills/). Home Manager links them into two directories:

- `~/.agents/skills`. Pi, Codex, and Antigravity read this directory.
- `~/.claude/skills`. Claude Code does not read `~/.agents/skills`, so it needs this second link.

Antigravity does not show the model a skill with `disable-model-invocation: true`, the same as Claude Code. You can still call such a skill by name.

## Skills for one harness

Put a skill that only one harness must see in the `skills` directory of that harness:

| Source                   | Target                                                      |
| ------------------------ | ----------------------------------------------------------- |
| `config/agents/skills`   | `~/.agents/skills`, `~/.claude/skills`                      |
| `config/claude/skills`   | `~/.claude/skills`                                          |
| `config/pi/agent/skills` | `~/.config/pi/agent/skills` (`$PI_CODING_AGENT_DIR/skills`) |
| `config/codex/skills`    | `~/.config/codex/skills` (`$CODEX_HOME/skills`)             |

A harness directory can be missing. Git does not track empty directories, and the Nix module skips a directory that does not exist.

A Pi extension can also supply its own skills from a `skills/` directory next to its `index.ts`. It uses the Pi `resources_discover` event, as [loop](../pi/agent/extensions/loop/README.md) does. Only Pi gets these skills.

## Links and rebuilds

Each skill directory is one symlink into the checkout:

- A new, changed, or deleted file inside a skill applies without a rebuild.
- A new or deleted skill needs a rebuild.

The `skills` targets themselves are real directories, not links: `rex skill setup` and Claude Code write their own skills there, and these must not land in the checkout.

Pi-only skills are the exception. The `config/pi/agent` tree links them file by file, as it does the Pi extensions, so a new or deleted file needs a rebuild.

## Name collisions

A harness skill and a shared skill can have the same name. Then the harness skill replaces the shared skill as a whole. Thus give a harness-only skill its own name.

## Add a harness

1. Add an entry to `agentConfigLinks` in [nix/parts/modules/shared/ai.nix](../../nix/parts/modules/shared/ai.nix), with its source directory and target paths. Set `perEntry = true` for a skills directory.
2. If the harness does not read `~/.agents/skills`, add its skills path to the `targets` of the `agents/skills` entry.

## The `rex` skill

The `rex` skill is not in this repository. To install it, run `rex skill setup` from the Rex app. The command writes the skill to `~/.agents/skills/rex` and `~/.claude/skills/rex`.

The `SessionStart` hooks of the skill are already in `config/claude/settings.json` and `config/codex/hooks.json`, with session naming off. Thus the setup adds only the skill.

Pi has no command hooks. The [`rex-session-start`](../pi/agent/extensions/rex-session-start/README.md) Pi extension adds the same context.
