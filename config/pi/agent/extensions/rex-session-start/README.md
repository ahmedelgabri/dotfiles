# Rex session start

`rex skill setup` gives Claude Code and Codex a `SessionStart` hook. The hook tells the agent that it runs in a Rex terminal, and gives its `REX_BLOCK`. It also points the agent to the `rex` CLI and skill. Pi has no command hooks, so the setup skips Pi ([open feature request](https://discord.com/channels/1546797889009881158/1573184846656700426)). This extension gives Pi the same context. It has no commands or settings.

## Behavior

The extension runs the same command as the hooks:

```sh
rex __internal session-start --agent pi --feature-session-naming=false
```

The flags match the hooks in [`config/claude/settings.json`](../../../../claude/settings.json) and [`config/codex/hooks.json`](../../../../codex/hooks.json).

The extension runs the command each time a session starts: at startup, and after `/reload`, `/new`, `/resume`, and `/fork`. It adds the output to the system prompt as a `<rex>` section.

The prompt gets no section in these cases:

- Pi does not run in a Rex pane. Then the command prints nothing.
- `rex` is missing or fails. The hooks of the other agents act the same way, because they end in `|| true`.

The extension adds the section through `systemPromptOptions.sections`. It does not return a `systemPrompt`. [headless](../headless/README.md) does the same, and tells why.

## Tests

Run the tests from `config/pi/agent/extensions`:

```sh
node --test rex-session-start/rex-session-start.test.ts
```

The suite starts real Pi in RPC mode against a loopback model, with the real `rex` on `PATH`. It checks the system prompt with `REX_BLOCK` set and without it.
