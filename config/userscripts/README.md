# Userscripts and userstyles

This folder has custom userscripts for Violentmonkey and custom userstyles for Stylus. A launchd agent runs static-web-server and serves the folder on <http://127.0.0.1:7337/>. [`nix/parts/modules/darwin/userscripts.nix`](../../nix/parts/modules/darwin/userscripts.nix) defines the agent.

| Path                | Contents                                           |
| ------------------- | -------------------------------------------------- |
| `scripts/*.user.js` | Userscripts, with a `==UserScript==` block         |
| `styles/*.user.css` | Userstyles (UserCSS), with a `==UserStyle==` block |
| `index.html`        | The page that lists the files in both folders      |

The server reads this folder from the checkout, not from the Nix store. Thus a saved edit is live at once.

You can add or remove a file without a rebuild. `index.html` reads the JSON listing of each folder and the metadata of each file:

| Metadata                            | Read from          |
| ----------------------------------- | ------------------ |
| `@name`, `@version`, `@description` | Scripts and styles |
| `@match`, `@include`                | Scripts            |
| `@-moz-document` rules              | Styles             |

Only a change to the agent itself needs `nixsw`.

## Install

1. Open <http://127.0.0.1:7337/>.
2. Click the install link of a file. Violentmonkey opens its install page for a `.user.js` URL. Stylus opens its install page for a `.user.css` URL.

To let the extensions get your later edits on their update check, set the update URL to this server:

```js
// @downloadURL http://127.0.0.1:7337/scripts/example.user.js
```

```text
@updateURL http://127.0.0.1:7337/styles/example.user.css
```

The server sends no cache headers, so each update check gets the current file. Both extensions install an update only when `@version` increases. Increase `@version` with each edit that the extensions must get.

Two styles come from third parties: [`modern-hacker-news.user.css`](styles/modern-hacker-news.user.css) and [`nixos-wiki-catppuccin.user.css`](styles/nixos-wiki-catppuccin.user.css). They keep their userstyles.world `@updateURL`, so Stylus updates them from userstyles.world. The files in this folder are the installed copies. They can be older than the upstream versions.

## Writing userstyles

Each style in this folder is UserCSS. It starts with a `==UserStyle==` block that has `@name`, `@namespace` and `@version`. Then `@-moz-document` rules select the sites.

Stylus has per-style exclusions, but UserCSS has no syntax for them. Thus [`pragmatapro-everywhere.user.css`](styles/pragmatapro-everywhere.user.css) writes its exclusions as a `regexp()` with a negative lookahead:

- Stylus compares `regexp()` with the full URL.
- `(?!(?:a|b)$).*` matches all URLs except `a` and `b`.
- Write each backslash in a `regexp()` string two times.

## Notes

- The server listens on `127.0.0.1` only. It does not serve hidden files.
- Logs: `~/Library/Logs/userscripts-output.log` and `userscripts-error.log`.
- A request for a folder that does not exist logs a 404 warning. For that folder, the page shows "No `.user.js` files in `scripts/` yet." (or the styles equivalent). It shows the same text for an empty folder.
- To restart the agent, run `launchctl kickstart -k gui/$(id -u)/org.nixos.userscripts`.
