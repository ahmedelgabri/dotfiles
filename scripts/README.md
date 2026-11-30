# Scripts

`nix/parts/outputs/apps.nix` packages these shell scripts with `writeShellApplication`. That function runs shellcheck on each script when it builds it. Do not run the scripts directly.

| Script                                               | Flake app                | Purpose                                                                                                          |
| ---------------------------------------------------- | ------------------------ | ---------------------------------------------------------------------------------------------------------------- |
| `aarch64-darwin_bootstrap`, `x86_64-linux_bootstrap` | `default`                | First install of a host (see the root README)                                                                    |
| `utils`                                              | —                        | Shared helpers. The `default` app sources this file before it runs either bootstrap script. See [utils](#utils). |
| `doctor`                                             | `doctor`                 | A checklist of the setup that bootstrap cannot do                                                                |
| `test-bootstrap`                                     | `test-bootstrap` (macOS) | Runs bootstrap in a disposable Tart VM                                                                           |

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

## test-bootstrap

Bootstrap runs only on fresh machines, so it can break and nobody sees it. This app runs bootstrap in a disposable [Tart](https://tart.run) VM:

```sh
nix run .#test-bootstrap -- --host <host>
```

| Option            | Effect                                                                            |
| ----------------- | --------------------------------------------------------------------------------- |
| `--host <host>`   | The darwin host to bootstrap (default `alcantara`)                                |
| `--image <image>` | The Tart image to clone (default `ghcr.io/cirruslabs/macos-tahoe-vanilla:latest`) |
| `--keep`          | Keep the VM running after the test, so you can inspect it                         |

Requirements and cost:

- You need `tart` from Homebrew.
- You do not need a Pragmata Pro archive.
- The test is a full workstation install over the network, including every Homebrew cask. It takes a long time.

### What the test does

The guest has no `~/.dotfiles` directory. It runs `nix run github:ahmedelgabri/dotfiles -- <host> --without-pragmatapro`.

- The test uses the published repository, not local changes that you did not push.
- Publish the font flag and the matching host variants before you run the test.
- The test passes only when bootstrap exits with 0 and makes a Git checkout that contains `flake.nix`.
- `doctor` reports SSH, GPG, pass, and agenix as missing. This is expected: the test never copies production keys into the VM, and the host key of the VM is not an agenix recipient.
- The logs go to `~/.local/state/dotfiles-test-bootstrap/<vm>/`.

### Workarounds for a stock macOS image

A stock macOS image needs some workarounds before bootstrap can run:

| Problem                                                                                                    | Handling                                                                                                                                                                                                                     |
| ---------------------------------------------------------------------------------------------------------- | ---------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `xcode-select --install` needs a GUI click                                                                 | Install the Command Line Tools with `softwareupdate`, behind the on-demand marker file                                                                                                                                       |
| nix-darwin needs the GUI launchd session of the user                                                       | Make the user of the host with passwordless sudo, enable auto-login, and reboot. `sysadminctl -autologin set` fails with `SACSetAutoLoginPassword error:22` but exits with 0, so the script writes `/etc/kcpassword` itself. |
| A reboot can finish between two polls                                                                      | Compare `kern.boottime` before and after. Do not wait for the guest to go down.                                                                                                                                              |
| The boot container cannot grow: a recovery container follows it, and SIP does not let the script delete it | Add a separate APFS container in the extra disk space. Install Nix on it with `--root-disk`.                                                                                                                                 |
| A reboot changes the disk identifiers                                                                      | Make that container after the reboot, immediately before the Nix install                                                                                                                                                     |
| Nix treats an unreachable binary cache as a miss and builds everything from source                         | Wait until the guest can reach `cache.nixos.org`, then run bootstrap                                                                                                                                                         |
| `requireFile` needs Pragmata Pro                                                                           | Pass `--without-pragmatapro` for this run. The default configuration still needs the font.                                                                                                                                   |
| Bootstrap must make the checkout                                                                           | Do not make `~/.dotfiles`. Run the published bootstrap, then check its clone.                                                                                                                                                |
| No TTY or `TERM`                                                                                           | When `tput` fails, `utils` prints plain output. It does not stop under `set -e`.                                                                                                                                             |

### Isolation and cleanup

- SSH to the guest uses only command-line options: `-F /dev/null`, a known_hosts file for each run, no agent forwarding, and no public keys. Thus nothing from the SSH setup of your machine gets into the VM.
- Every wait has a timeout.
- The script sets the cleanup trap before it makes the VM.
- The script deletes the VM on every exit, unless you pass `--keep`.
