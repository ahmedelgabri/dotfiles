# Atuin history

`nix build .#atuin` uses the standard Atuin CLI from nixpkgs. Automatic sync and update checks are off. Set the intended server address before enabling sync or logging in. Without an address Atuin defaults to its hosted service.

## Threads

The Atuin daemon captures conversations from supported coding agents, including Claude Code, Codex and Pi. By default, it keeps tool inputs, outputs and file diffs. Resuming an older session can capture the entire conversation. Use `atuin threads search` to find conversations and `atuin resume` to continue one.

## Command history

Zsh still keeps `$ZDOTDIR/.zsh_history` for arrow keys, substring search and inline suggestions. Agent commands go only to Atuin. The [Ctrl-R widget](../zsh.d/zsh/config/extras.zsh) uses fzf for matching. Enter puts the selected command on the prompt without running it.

| Key | Action |
| --- | --- |
| Ctrl-R | Open or return to all history |
| Ctrl-U | Only interactive commands |
| Ctrl-A | Cycle through all agents, Claude, Codex and Pi |
| Ctrl-D | Agent commands in this workspace, or under the current directory outside a repository |
| Ctrl-X | Forget all agent runs of the selected agent command, across scopes. User commands are not deleted. |
| Ctrl-Y | Copy the command |
| Alt-M | Toggle time, author and directory |
| `?` | Toggle the command preview |

For Claude and Codex, [atuin-agent](../zsh.d/zsh/bin/atuin-agent) uses `atuin history start` and `end` after the tool runs. It records the author, session, working directory and optional intent. The exit code is unknown. The [Pi extension](../pi/agent/extensions/agent-history/README.md) pairs start and end events directly and reports the exit code. The filters reduce accidental credential capture but cannot detect every secret.

For an existing installation, back up the data directory including the key and record store before importing. `atuin store verify` checks local decryption. Do not run `atuin import zsh` over an already merged history. See [tests](../../tests/README.md#atuin).
