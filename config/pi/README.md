# Pi configuration

This repository sets `PI_CODING_AGENT_DIR` to `~/.config/pi/agent`. Home Manager makes these links in that directory:

| Link                                 | Source                                                             |
| ------------------------------------ | ------------------------------------------------------------------ |
| `$PI_CODING_AGENT_DIR/settings.json` | [`settings.json`](settings.json)                                   |
| `$PI_CODING_AGENT_DIR/AGENTS.md`     | [`config/claude/CLAUDE-template.md`](../claude/CLAUDE-template.md) |
| `$PI_CODING_AGENT_DIR/mcp.json`      | [`agent/mcp.json`](agent/mcp.json)                                 |

`AGENTS.md` gives Pi the same global instructions as Claude Code and Codex.

Pi writes some changes directly into the checked-in `settings.json`:

- Changes that you make with `/settings` or `/model`.
- The changelog marker, `lastChangelogVersion`.

Review these changes in the working copy, then keep or revert them.

## Tools and display

| Setting                       | Effect                                                                                                   |
| ----------------------------- | -------------------------------------------------------------------------------------------------------- |
| `defaultTools: ["+codemode"]` | Adds JavaScript tool orchestration. `read`, `bash`, `edit`, `write`, and extension tools stay available. |
| `tuiMode: "fullscreen"`       | Selects fullscreen mode, not terminal-owned scrollback.                                                  |
| `quietStartup: "header"`      | Shows the version and key hints, but not the list of loaded resources.                                   |
| `theme: "system"`             | Takes colors from the terminal. Follows the light and dark appearance changes that the terminal reports. |

Codemode keeps its default `on` mode, so the agent can also call tools directly.

To check the system theme, change the terminal between light and dark appearance inside your usual tmux session. Automatic switching works only when the terminal and tmux report the change.

## Native MCP servers

[`agent/mcp.json`](agent/mcp.json) contains no credentials. All three servers use native HTTP MCP with codemode exposure. Pi finds their tools when it needs them, and does not declare all of them on every request.

| Server       | URL                                              | Notes                                                                                      |
| ------------ | ------------------------------------------------ | ------------------------------------------------------------------------------------------ |
| Exa          | `https://mcp.exa.ai/mcp`                         | Uses the default tools of the hosted service, with no API key. Pi sends query text to Exa. |
| Linear       | `https://mcp.linear.app/mcp`                     | The normal endpoint, with no read-only exposure overrides. Pi sends issue data to Linear.  |
| superlogical | `https://www.superlogical.com/rex/community-mcp` | Documentation for the Rex app. No credentials.                                             |

### Linear

The Linear server can expose write operations. The permissions of the credential decide which operations succeed. If you send issue data to a classifier, that data also goes to the provider of the classifier.

Pi gets the Linear `Authorization` header when it connects. It runs `${XDG_CONFIG_HOME:-$HOME/.config}/zsh/bin/secret get linear-api-token`:

- If the helper fails or returns an empty token, the command fails and sends no bearer header.
- Pi stops credential commands after ten seconds. Unlock the keychain first if necessary.
- Nix does not read the token, and the token is not in the Nix store.

To keep or change the credential:

1. Run `secret set linear-api-token`. It prompts for the value, so the value does not go into shell history.
2. Give the key the permissions you want in Linear. This setup does not change the permissions of a key.
3. Reconnect Linear with `/mcp`, or restart Pi.

Do not use `/mcp login linear`. This setup sets an explicit `Authorization` header.

### Check and change the servers

1. Rebuild Home Manager, then start a new Pi session.
2. Run `pi mcp list` to check the connections.
3. Run `/mcp` to see the tools of each server.

Run `/reload` after you change the linked MCP file. Changes that you make with `/mcp` can also change the checked-in file.

The MCP configuration and codemode do not ask for approval before each write. Unattended `/loop` tasks also get these servers and their permissions.

## Model setup

You set these values by hand in `settings.json`: the OpenAI Codex provider, the default model, the thinking level, and the model scope. You also manage OpenAI authentication and model changes. If you change to `/login openai`, also update `defaultProvider`, `defaultModel`, and `enabledModels`.

You also manage Jev credentials and provider selection. Classifiers are not chat models, so `/model` does not show them. Codemode can find the configured classifiers with `models.getAvailableOfType("classifier")`.

When you use classifiers:

- Start with issue classification on request. Look at the labels before you let them make decisions automatically.
- Hosted classification sends the content that you give it to that provider.
- A recorded cost of zero can mean that the catalog has no price for the model. It does not always mean that the service is free.

## Deferred experiments

These are proposals. They are not enabled features.

- Run Jev model-routing recommendations in observation mode before Pi changes models automatically. Compare the decisions with real tasks, latency, total cost, and cache misses. A first file edit does not show that the hard reasoning is complete.
- For `/loop`, find identical reports with a deterministic check before you add classification. Show the labels and the uncertain results before you think about suppressing notifications.
- For `/simplify`, add up the usage of the child reviewers first. Grouping with a classifier can come later. The parent must still check each finding against the code.
- Think about an explicit `/illustrate` command, with a selected image provider and an output directory for visual assets. Keep technical diagrams in Mermaid.
