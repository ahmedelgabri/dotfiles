# My flakes templates

To quickly use inside projects or use to start new ones.

```bash
nix flake init --template 'github:ahmedelgabri/dotfiles#<template name>'
```

or

```bash
nix flake init --template 'github:ahmedelgabri/dotfiles#<template name>' ./my-project
```

`-t` can be used as a shorthand for `--template` too.

`default.nix` maps each template name to its directory. The available templates are `default` (an empty flake in `plain/`), `node`, `deno`, `bun`, `python`, `python-script`, `go`, and `rust`; the [root README](../README.md#flake-templates) describes each one.
