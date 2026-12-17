# Scripts

`nix/parts/outputs/apps.nix` packages these shell scripts with `writeShellApplication`. That function runs shellcheck on each script when it builds it. Do not run the scripts directly.

| Script                                               | Flake app                | Purpose                                                                                                          |
| ---------------------------------------------------- | ------------------------ | ---------------------------------------------------------------------------------------------------------------- |
| `aarch64-darwin_bootstrap`, `x86_64-linux_bootstrap` | `default`                | First install of a host (see the root README)                                                                    |
| `utils`                                              | —                        | Shared helpers. The `default` app sources this file before it runs either bootstrap script. See [utils](#utils). |
| `doctor`                                             | `doctor`                 | A checklist of the setup that bootstrap cannot do                                                                |

## utils

| Helper                 | What it does                                                                                                                              |
| ---------------------- | ----------------------------------------------------------------------------------------------------------------------------------------- |
| `parse_bootstrap_args` | Parses the host and the `--without-pragmatapro` flag                                                                                      |
| Logging helpers        | Print banners and status lines                                                                                                            |
| `clone_dotfiles`       | Clones the repository into `~/.dotfiles`. If the directory exists, it keeps the clone as it is.                                           |
| `host_cache_options`   | Passes the binary caches of the host to the first switch. Without it, the caches get into `nix.conf` only after that switch applies them. |

## doctor

`nix run ~/.dotfiles#doctor` prints `[ok]` or `[!!]` for each item. While an item is missing, it exits with a non-zero status.

The `default` app puts the same `doctor` on its `PATH`. Both bootstrap scripts run it as the last step, and a failure does not stop bootstrap. Thus the output is also the to-do list after the install.

| Check             | Passes when                                                                                                                 |
| ----------------- | --------------------------------------------------------------------------------------------------------------------------- |
| dotfiles checkout | `~/.dotfiles/flake.nix` exists                                                                                              |
| system generation | `/run/current-system` exists                                                                                                |
| login shell       | The shell of the account is zsh. The check reads it from `dscl` (macOS) or `getent` (Linux), because `$SHELL` can be stale. |
| SSH key pair      | A `~/.ssh/*.pub` key has its private key next to it                                                                         |
| GPG secret key    | The keyring in `$GNUPGHOME` (default `~/.config/gnupg`) holds a secret key. Git signs commits with it.                      |
| pass store        | `.gpg-id` exists in `$PASSWORD_STORE_DIR` or `~/.password-store`                                                            |
| agenix            | `~/.npmrc` links into `/run/agenix` and is readable                                                                         |

The probes only read. They never print secrets, make files, or start agents.

- The GPG probe uses `--batch --no-autostart`. It runs only when a keyring exists, because a key listing in an empty home makes `pubring.kbx` and `trustdb.gpg`.
- On macOS, agenix decrypts from a launchd daemon. Thus the agenix check can fail for a short time immediately after activation.
