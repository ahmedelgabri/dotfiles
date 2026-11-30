# My flakes templates

Use these templates in a project, or use them to start a new project.

```bash
nix flake init --template 'github:ahmedelgabri/dotfiles#<template name>'
```

To make the project in a new directory, add its path:

```bash
nix flake init --template 'github:ahmedelgabri/dotfiles#<template name>' ./my-project
```

You can use `-t` as a short form of `--template`.

`default.nix` maps each template name to its directory. These templates are available:

- `default` (an empty flake in `plain/`)
- `node`
- `deno`
- `bun`
- `python`
- `python-script`
- `go`
- `rust`

The [root README](../README.md#flake-templates) describes each template.
