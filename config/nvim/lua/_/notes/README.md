# Notes setup

This directory holds the Neovim part of the notes setup. The setup has three parts:

- `zk` creates all notes.
- `markdown_oxide` is the LSP for Markdown and wiki links.
- Lua code in this directory normalizes the frontmatter. It does not need Obsidian.nvim.

## Goals

- Create notes in the same way from the CLI and from Neovim.
- Keep note files compatible with the Obsidian desktop app. The notes use plain Markdown, YAML frontmatter, and Obsidian-style wiki links.
- Let `markdown_oxide` supply the Markdown LSP features that need the whole workspace, such as hover, definitions, diagnostics, and missing-link actions.
- Keep the frontmatter fallback independent of Obsidian.nvim.

## Files

| File              | Purpose                                                                                                                                                        |
| ----------------- | -------------------------------------------------------------------------------------------------------------------------------------------------------------- |
| `init.lua`        | Defines the Neovim commands, such as `:Note`, `:N`, `:NoteWork`, and `:NoteFrontmatter`. It calls `zk-nvim` to create a note, then normalizes the frontmatter. |
| `frontmatter.lua` | The frontmatter normalization code that the Neovim commands use.                                                                                               |
| `README.md`       | This document.                                                                                                                                                 |

Related files outside this directory:

| File                                            | Purpose                                                                                                        |
| ----------------------------------------------- | -------------------------------------------------------------------------------------------------------------- |
| `config/nvim/plugin/markdown.lua`               | Loads the Markdown plugins, sets up `zk-nvim` with its LSP turned off, and calls `require('_.notes').setup()`. |
| `config/nvim/plugin/lsp.lua`                    | Enables `markdown_oxide` as the Markdown LSP. Makes navic use it first for Markdown symbols.                   |
| `config/zk/config.toml`                         | Defines the CLI note aliases, the filename templates, the group rules, and the default templates.              |
| `config/zk/templates/`                          | Holds the note content templates that `zk` uses for notes from the CLI and from Neovim.                        |
| `nix/parts/modules/shared/zk.nix`               | Installs `zk` and links the `zk` config and templates.                                                         |
| `nix/parts/modules/shared/vim.nix`              | Installs `markdown-oxide` and other Neovim tools.                                                              |
| `nix/pkgs/markdown-oxide-follow-symlinks.patch` | Makes `markdown-oxide` index notes in symlinked folders. `nix/parts/outputs/overlays.nix` applies it.          |
| `nix/pkgs/zk-follow-symlinks.patch`             | Makes `zk index` index notes in symlinked folders. `nix/parts/outputs/overlays.nix` applies it.                |

## Creation model

`zk` is the only tool that creates notes. These come from `config/zk/config.toml` and `config/zk/templates/`:

- the filename
- the template content
- the behavior of each group
- the default frontmatter

The Neovim commands call the `zk-nvim` API, which calls `zk`. The Lua code does not render templates. It only selects the `zk` options. After `zk` creates the file, the Lua code normalizes the frontmatter.

The notebook directory is `$ZK_NOTEBOOK_DIR`. When that variable is unset or empty, it is `$NOTES_DIR`. This document calls the notebook directory `$NOTES_DIR`. If the directory does not exist, `:Note` shows an error and creates nothing.

To create a note interactively, use `:Note` or `:N`, not `:ZkNew`. `zk-nvim` still supplies `:ZkNew`. `:Note` adds the target parsing, the completion, and the frontmatter normalization of this repository, and `zk` still creates the note.

## Neovim commands

### `:Note` and `:N`

`:Note` is the real command. `:N` is a command-line abbreviation for it, because `:N` is already a built-in Ex command.

Examples:

```vim
:Note My root note
:N My root note
:Note work Planning note
:N personal Private note
:Note til Something I learned
:Note { dir = 'work', template = 'system-design.md', title = 'Queues' }
```

By default, the note goes in the root of `$NOTES_DIR`:

```vim
:N My root note
```

The first word can be a target. A target is a known alias or a top-level subdirectory that exists. When the first word is a target, the note goes there, and the other words become the title:

```vim
:N work Team design note
:N projects Side project note
```

The aliases are:

| Alias           | Directory  | Template           |
| --------------- | ---------- | ------------------ |
| `work`, `w`     | `work`     | the group default  |
| `personal`, `p` | `personal` | the group default  |
| `journal`, `j`  | `journal`  | the group default  |
| `til`           | `til`      | the group default  |
| `rfc`           | `work`     | `rfc.md`           |
| `sd`            | `work`     | `system-design.md` |
| `lc`            | `work`     | `live-coding.md`   |
| `interview`     | `work`     | `interview.md`     |
| `year`, `y`     | `personal` | `year.md`          |
| `decade`, `d`   | `personal` | `decade.md`        |

These aliases are the same as the `zk` CLI aliases in `config/zk/config.toml`.

If you give no title, `:Note` asks for one. Journal notes are the exception.

Completion for the first word shows the aliases and the top-level subdirectories of `$NOTES_DIR`. It does not show hidden directories or `assets`.

To create the note without opening it, use the bang form:

```vim
:N! Inbox note
```

### Convenience commands

Each of these commands calls `:Note` with one alias:

```vim
:NoteWork <title>
:NotePersonal <title>
:NoteTil <title>
:NoteJournal
:NoteRfc <title>
```

They are there for muscle memory and to make the aliases easy to find. The main command is `:Note`/`:N`, which accepts all targets.

### `:NoteFrontmatter`

- `:NoteFrontmatter` normalizes the frontmatter in the current buffer. It does not write the file.
- `:NoteFrontmatter!` normalizes the frontmatter and writes the file.

Use this command for existing notes, for notes that other tools created without `zk`, or to clean up a note by hand.

## Frontmatter normalization

`frontmatter.lua` normalizes the frontmatter. It does not use Obsidian.nvim. Like Obsidian, it accepts spaces and tabs after the closing `---`.

After normalization, these fields are always present:

- `id`
- `title`
- `aliases`

The normalizer keeps all other fields. When it writes the frontmatter again, it puts the keys in this order:

```text
id, title, date, aliases, tags, then all other keys in their existing order
```

### `id` fallback order

The normalizer gets `id` from the first of these that it finds:

1. A valid `id` that is already in the frontmatter.
2. A timestamp or date at the start of the filename.
3. The `date` field.
4. The current time, as `YYYYMMDDHHMM`.

It accepts these date formats:

```text
YYYYMMDDHHMM
YYYYMMDD
YYYY-MM-DDTHH:MM
YYYY-MM-DD HH:MM
YYYY-MM-DD
```

A date without a time gets midnight. For example, `2024-01-02` becomes `202401020000`.

### `title` fallback order

The normalizer gets `title` from the first of these that it finds:

1. The `title` field.
2. The first level-one Markdown heading.
3. The filename without its extension and without a timestamp or date at the start.

Examples:

```text
202606141200 My Note.md -> My Note
2024-01-02 My Note.md -> My Note
Plain Note.md -> Plain Note
```

### `aliases` fallback behavior

The normalizer reads the aliases that are already there, in inline or list form. If the title is not one of them, it adds the title.

The normalizer reads both of these forms:

```yaml
aliases: ['Existing']
```

```yaml
aliases:
  - Existing
```

It always writes the inline form:

```yaml
aliases: ['Existing', 'Title']
```

## When frontmatter normalization runs

Frontmatter normalization runs:

1. After `:Note`, `:N`, or a convenience command creates a note.
2. When Neovim opens or creates an empty Markdown file in `$NOTES_DIR`.
3. When you run `:NoteFrontmatter`.

Item 2 is important for `markdown_oxide`. Its missing-link code action creates an empty Markdown file. When you open that file in Neovim, the file gets the fallback frontmatter.

## LSP responsibilities

`markdown_oxide` is the Markdown LSP. It supplies the Markdown features that need the whole workspace:

- wiki-link resolution
- hover
- jump to document
- diagnostics for links that do not resolve
- code actions for linked files that do not exist

`zk-nvim` is installed, but its LSP does not attach automatically. The setup uses `zk-nvim` only for its commands and API: to create notes with `zk` and to open note pickers. It is not the Markdown LSP.

The setup does not use Obsidian.nvim. The notes work with the Obsidian app because of their file format: plain Markdown, YAML frontmatter, and wiki links.

## CLI behavior

`zk` and `config/zk/config.toml` control note creation from the CLI.

Examples:

```sh
zk p 'Personal note'
zk w 'Work note'
zk j
zk til 'Something I learned'
```

## Symlinked folders

The notebook can include folders from other places through directory symlinks, for example `main/foo -> ../foo`. The upstream tools do not follow these links. The Nix overlay patches both tools until the upstream fixes are released.

- `markdown-oxide` indexes the notes behind a link under the path of the link (`foo/note.md`).
  - It ignores links that point back to a parent folder.
  - A link to a folder that is already in the vault indexes the same notes two times. Two links to the same folder do the same.
  - Upstream PR: https://github.com/Feel-ix-343/markdown-oxide/pull/522
- `markdown-oxide` probably does not see edits to notes behind a link until it restarts, when the edits come from outside Neovim (Obsidian, iCloud sync, the `zk` CLI). Its file watcher does not follow symlinks. It sees edits in Neovim buffers.
- `zk` also indexes the notes behind a link under the path of the link.
  - It reads each folder one time. Link cycles, and links to a folder that is already in the notebook, do not index a note two times.
  - It skips folders that it cannot read.
  - Upstream PR: https://github.com/zk-org/zk/pull/769
- Run `zk` from the notebook, not from a linked folder. `zk` changes the working directory to the real folder (`<root>/foo`), which is outside the notebook. Thus `zk new .` in a linked folder uses `$ZK_NOTEBOOK_DIR` and creates the note in the notebook root. Instead, run `zk new foo` from the notebook, or use `:N foo ...`.
- `:N` completion shows only real folders, not linked folders. You can still type the name of a linked folder as the target.

## Troubleshooting

### `:N` does not appear as a normal user command

`:N` is an abbreviation for `:Note`, because `:N` is already a built-in Ex command. To use the command without the abbreviation, type `:Note`.

### A new note was created in the wrong directory

`:Note` uses the first word as a target only when it is a known alias or a top-level subdirectory of `$NOTES_DIR` that exists. In all other cases, all the words become the title, and the note goes in the root of `$NOTES_DIR`.

### Frontmatter was not added to a file created by another tool

Open the file in Neovim, or run `:NoteFrontmatter!` in the buffer.
