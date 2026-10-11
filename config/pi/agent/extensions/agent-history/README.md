# Atuin history for Pi

This is the history part of [Atuin's Pi extension](https://github.com/atuinsh/atuin/blob/c25713e9ec7989a8ca4865cb1531d52198ff0cbb/crates/atuin-common/res/harnesstools/pi/atuin.ts). The local version uses Pi's installed SDK and passes the Pi session ID to Atuin. The Atuin daemon captures Threads separately. This extension omits the Hub session and desktop prompt hooks. Do not install a second copy with `atuin setup`.

The extension runs `atuin history start` for Bash tool calls and pairs each ID with `atuin history end` when the tool finishes. Parallel calls can finish in any order. If a later handler blocks a call, Atuin can record it as failed. User-shell commands (`!` and `!!`) are not Bash tool calls.

Atuin must be on `PATH`. Its failures do not block Pi. Run `atuin search --author pi` to see the records. See [history search](../../../../atuin/README.md) and [extension loading](../README.md#activation).
