# AGENTS.md

This repository holds personal dotfiles, built with a Nix flake. The main target is macOS on Apple Silicon. A NixOS host is experimental. The repository manages system configuration, packages, shell, editor, terminal, mail, and development tools.

The repository uses the Jujutsu version control system. For details, see the `/jj-version-control` skill.

## How things work

| Part               | Where                                         | What to know                                                                                                      |
| ------------------ | --------------------------------------------- | ----------------------------------------------------------------------------------------------------------------- |
| Hosts              | `nix/parts/hosts/`                            | One file per host. Each host file supplies only the settings of that host.                                        |
| Features           | `commonFeatures` in `nix/parts/flake/lib.nix` | Every host enables this list (for example `shell`, `git`, `vim`, `mail`, `ai`). Darwin hosts also get `defaults`. |
| Feature modules    | `nix/parts/modules/`                          | The flake adds the matching system and Home Manager modules for each feature.                                     |
| Module imports     | `nix/parts/flake/default.nix`                 | Import each new feature module here too.                                                                          |
| App configs        | `config/`                                     | The files are in the repository. Home Manager makes symlinks to them.                                             |
| Checks             | `nix run .#lint`                              | Run it from the repository root. It runs every check that CI runs (see `nix/parts/outputs/README.md`).            |
| Single test suites | `tests/README.md`                             | Lists the command for each suite.                                                                                 |

## Key conventions

- Make the smallest reasonable change. Do not refactor unrelated code.
- Match the style of the surrounding code, even if it is different from standard guides.
- Do not remove code comments unless they are provably false.
- Do not add temporal references in comments (for example, "recently added").
- Do not leave trailing whitespace, also on blank lines.
- Write comments that tell "why", not "what".

## Version control

Use [Jujutsu](https://jj-vcs.github.io/) (`jj`), not `git`, for version control. Commit frequently. Keep each commit small and focused.

Before you report revisions as ready to push, run `nix run .#lint`. Checks of single files (tests, formatters) do not replace it: CI runs the full lint, and it includes checks such as typos that read every file.

### Commit message format

Use the [Conventional Commits](https://www.conventionalcommits.org/) format:

- Start the subject line with a type prefix: `docs:`, `fix:`, `chore:`, `test:`, `refactor:`, `feat:`, and so on.
- You can add a scope to the prefix (for example, `refactor(nix):` or `fix(neovim):`). If the change affects one aspect, use the name of that aspect as the scope.
- After the prefix, start the subject with a verb in the imperative, for example "add", "teach", or "fix".
- Keep subject lines shorter than 72 columns.
- Hard-wrap the commit body at 80 columns.
- Use Markdown for _bold_, _italics_, `code`, and fenced code blocks.
- Tell _what_ changed in as few words as possible. If it fits, put it all in the subject. If it does not fit, continue briefly in the body.
- In the body, tell why you made the change and why you chose this approach. Include the alternatives you considered and why you did not choose them.

## Markdown

Do not hard-wrap long lines in Markdown.

## Secrets

Keep truly sensitive credentials in `pass`. Use `agenix` only for lower-risk private files that must stay out of the public repository. Never commit secrets or tokens.

## Update docs

When you make a change, update all related docs (`README.md` and others) as necessary.
