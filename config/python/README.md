# Python startup

The `python` feature sets `PYTHONSTARTUP` to `.pythonrc.py`. Python runs this file when an interactive shell starts.

## Features

| Feature         | Details                                                                                    |
| --------------- | ------------------------------------------------------------------------------------------ |
| Colored prompts | Only in terminals that the file knows. Other terminals get no color codes.                 |
| Tab completion  | Uses readline.                                                                             |
| Pretty-printing | Prints each result with `pprint`.                                                          |
| History         | Keeps up to 1,000 entries in `$XDG_CACHE_HOME/.pyhistory`.                                 |
| `\e`            | Opens the previous input in `$EDITOR`. Python runs the edited text when the editor closes. |

`XDG_CACHE_HOME` must name a directory that exists and that you can write to.

Pretty-printing stores the last result that is not `None` in Python's `builtins` namespace. Thus `_` also works when the startup code runs with a dictionary namespace.

## Editor

- `EDITOR` defaults to `vi`.
- `shlex` splits `EDITOR` into the executable and its quoted arguments. Python starts the editor without a shell.
- The path of the temporary buffer stays one argument, also when it contains spaces.
- An editor failure shows as an error. The temporary buffer is deleted after success and after failure.
- Python does not interpret shell pipelines or redirections in `EDITOR`. Put them in an executable wrapper script, and set `EDITOR` to that script.

## Lint and type checks

Ruff and ty check this file together with the tests. Their target is the flake's Python 3.14. For the commands, see [Python tooling and startup tests](../../tests/README.md#python-tooling).
