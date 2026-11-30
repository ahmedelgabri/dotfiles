# mx configuration

The `tmux` feature links each file in this folder into `~/.config/mx/`. An edit to a linked file applies at once. A new file needs a rebuild. [`nix/pkgs/mx/README.md`](../../nix/pkgs/mx/README.md) describes the file formats.

| File                       | Contents                                                                   |
| -------------------------- | -------------------------------------------------------------------------- |
| [`shared.lua`](shared.lua) | Windows that mx adds to every new session, after the session's own windows |
| `sessions/<name>.lua`      | Session definitions for all hosts. The repo has none.                      |

Put a session definition for one machine in `$HOST_CONFIGS/mx/sessions/`. When both folders have a file with the same name, mx uses the one in `$HOST_CONFIGS`.
