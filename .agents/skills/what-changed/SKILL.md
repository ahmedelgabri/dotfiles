---
name: what-changed
description: Review what a `nixsw` (darwin-rebuild switch) run changed and suggest updates to the dotfiles. Diff the last two system generations, read the release notes of every top-level tool that changed version, and match them against this repo to find workarounds that upstream fixed, new features worth adopting, breaking changes, and new warnings or removed packages. Use after `nixsw` or `nixup`, or when the user asks "what changed after the rebuild", "anything to update after nixsw", "check the new versions", "do we still need X now that Y was updated", or wants to review a flake update.
---

# What changed

`nixsw` builds the flake in `$DOTFILES` and switches the system to a new generation. New versions often make parts of this repo out of date: a custom extension that the tool now does itself, a pin or patch for a bug that is fixed, an option that was renamed. This skill finds those places and writes suggestions. It changes nothing in the repo.

## Rules

- Do not edit the repo, commit, or rebuild. Write the report, give a summary, and wait. The user decides which suggestions to make.
- Every suggestion must point at a real file and line in this repo and at a real upstream source (release notes, changelog, docs, or the installed code). If you cannot find both, put the item under "Not checked" instead of guessing.
- Read the installed version, not only the latest docs on the web. The installed package is the truth for this system.

## Steps

1. Work from `$DOTFILES` and collect the facts with `scripts/changes`, which sits next to this file. The skill's real folder is `.agents/skills/what-changed`, which pi and Codex read. Claude Code reads it through the link `.claude/skills/what-changed`, so both paths reach the same script:

   ```sh
   cd "$DOTFILES"
   .agents/skills/what-changed/scripts/changes          # last switch
   .agents/skills/what-changed/scripts/changes 453 455  # or a chosen range
   ```

   It prints four sections:
   - **Generations**: numbers, dates, nixpkgs revisions, and the profile paths. The old generation's binaries stay in the store while it exists, so you can run both versions of a tool: `<old path>/sw/bin/<bin>` and `<new path>/sw/bin/<bin>` (user packages are under `etc/profiles/per-user/$USER/bin`). "Checkout at switch" is the Git commit of the jj working copy at that time; jj has usually rewritten it since, so use it only as a hint.
   - **Top-level package changes**: packages from the system and user profiles whose version changed, plus added (`∅ → x`) and removed (`x → ∅`) packages. Libraries and rebuilds with no version change are left out.
   - **Homebrew items**: casks and formulae that activation installed or upgraded.
   - **Warnings**: what evaluating the current checkout prints. This is the checkout now, which can differ from what was switched. To tell whether a warning is new, find what it depends on and compare the old and new revisions, for example `nix eval --raw github:nixos/nixpkgs/<rev>#lib.trivial.release`.

   The report goes to `~/.local/state/what-changed/<old>-<new>.md` (create the folder if needed). If that file exists, read it and ask whether to start again or only check what is new.

2. For each top-level change, find where this repo uses or works around the tool. Search before you read release notes, so you know what to look for:
   - `rg -n -i -w '<name>' config nix tests scripts README.md AGENTS.md` for configs, overlays, patches, pins, wrappers and tests. Use `-w`, because short names such as `pi`, `gh` or `bat` match inside other words. Leave out `PROMPTS.md`: it is a log of old prompts and gives only false hits.
   - Workarounds that wait for upstream: read the comments in `nix/parts/outputs/overlays.nix`, the `*.patch` files under `nix/pkgs/`, and pinned inputs in `flake.nix`. Their comments usually say what upstream change would remove them.
   - Custom code that may copy a feature: extensions, hooks, and scripts named after the tool (for example `config/pi/agent/extensions/`, `config/claude/hooks/`).
   - Agent memory notes for this repo, if your harness has them (Claude Code: `~/.claude/projects/-Users-ahmed--dotfiles/memory/`). They often record "until release X" decisions.

   A tool with no match is still worth a quick look at its notes for new problems (removed flags, changed defaults), but keep it to one line in the report.

3. Read the release notes for the whole range, not only the newest release. A jump from 1.5 to 1.7 means reading 1.6 too. Try these sources in order:
   - Files in the installed package: `fd -i 'changelog|news|release' "$(dirname "$(readlink -f "$(command -v <bin>)")")/.."` and the package's `docs/`.
   - The changelog link from Nix: `nix eval --raw --inputs-from "$DOTFILES" nixpkgs#<attr>.meta.changelog`. Use `llm-agents#<attr>` for agent tools such as pi, claude-code and codex. The attribute name can differ from the store name (`pandoc-cli` is `pandoc`), and many packages have no `meta.changelog`; then use `meta.homepage` or the source repo. Ignore the "Git tree is dirty" warning.
   - GitHub releases: `gh release list -R <owner>/<repo>` and `gh release view <tag> -R <owner>/<repo>`. For a changelog file over 1 MB, the contents API returns nothing; use `gh api -H 'Accept: application/vnd.github.raw' repos/<owner>/<repo>/contents/<path>`.
   - For `-unstable-<date>` versions there are no releases. Compare the source revisions instead: `nix eval --raw github:nixos/nixpkgs/<rev>#<attr>.src.rev` for the old and new nixpkgs revisions, then `gh api repos/<owner>/<repo>/compare/<old>...<new>`.
   - The web, only when the sources above have nothing.

   Long notes (hundreds or thousands of lines) are faster to filter than to read: `rg` them for the option names, flags and features that step 2 found in the repo, then read the matching entries in full.

4. Check each possible suggestion before you write it. Release notes are short and can mislead, and the repo may already contain the fix, so read the current file first. Then confirm the effect in the cheapest way that proves it:
   - Run the old and new binaries side by side on the same input, or run the repo's own check for that tool (for example `typos .` after a typos update). This also shows whether a failure is new or was there before.
   - Read the installed code or docs. Bundled JavaScript binaries such as pi are searchable with `rg -a` (for example `rg -a -n -A20 'function getResumeArgs' <path>/libexec/pi/pi`).
   - Look at runtime state when the change is about a running program: the environment of a server process (`ps -E -ww -p <pid>`), or what a terminal recorded (`rex block call program_resume_records`). Config that reads environment variables runs with the server's environment, not your shell's.

   A past example of the kind of finding this step is for: pi 1.7.0 began to report its own resume command to Rex. Reading pi's `main()` showed that it removes `OSC7577_TOKEN` before extensions load, so a custom extension that did the same job had become dead code.

5. Sort what you found into these kinds, in this order:
   - **Breaking**: a renamed or removed option, flag, or API that this repo uses, or a changed default it depends on.
   - **New problems**: warnings from the checkout evaluation, removed packages that something still calls, and tests that the new version may break.
   - **Workarounds to remove**: patches, overlays, pins, custom extensions, or comments that the new version makes unnecessary.
   - **Features to adopt**: something new that replaces custom code or fixes a known pain in the config. Skip features that only add something the user never asked for.

6. Write the report (template below), then reply in the terminal with the report path and a short list of the suggestions, highest kind first. Stop there.

## Report template

```markdown
# What changed: generation <old> → <new>

<date of new generation>, nixpkgs <old rev short> → <new rev short>

## Suggestions

### <Short imperative title, e.g. "Remove the rex-resume pi extension">

- **Kind**: Breaking | New problem | Workaround to remove | Feature to adopt
- **Package**: <name> <old> → <new>
- **Upstream**: <what changed, one or two sentences> (<link or installed file path>)
- **In this repo**: `<path>:<line>` and what it does now
- **Suggested change**: <the smallest change that fixes it, with file paths>
- **Checked**: <what you read to confirm it, e.g. "pi main() in the installed binary">

## No action needed

| Package | Change | Why no action |
| ------- | ------ | ------------- |

## Not checked

- <package>: <why, e.g. no release notes found>
```

Write in plain, short sentences. Keep each suggestion to what someone needs to decide; put long evidence behind a link or file path.
