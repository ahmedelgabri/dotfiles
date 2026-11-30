# Userscripts and userstyles

Custom userscripts for Violentmonkey and userstyles for Stylus, served on <http://127.0.0.1:7337/> by a static-web-server launchd agent ([`nix/parts/modules/darwin/userscripts.nix`](../../nix/parts/modules/darwin/userscripts.nix)).

| Path                | What goes there                                    |
| ------------------- | -------------------------------------------------- |
| `scripts/*.user.js` | Userscripts, with a `==UserScript==` block         |
| `styles/*.user.css` | Userstyles (UserCSS), with a `==UserStyle==` block |
| `index.html`        | The page that lists both folders                   |

The server reads this folder from the checkout, not from the Nix store, so a saved edit is live at once. Adding or removing a file needs no rebuild either: `index.html` reads the folders' JSON listings and each file's metadata (`@name`, `@version`, `@description`, `@match`/`@include` for scripts, `@-moz-document` rules for styles). Only a change to the agent itself needs `nixsw`.

## Install

Open <http://127.0.0.1:7337/> and click a file's install link. Violentmonkey opens its install page for a `.user.js` URL, and Stylus does the same for a `.user.css` URL.

To have the extensions pick up later edits on their update check, point the update URL at this server:

```js
// @downloadURL http://127.0.0.1:7337/scripts/example.user.js
```

```text
@updateURL http://127.0.0.1:7337/styles/example.user.css
```

The server sends no cache headers, so an update check always gets the current file. Both extensions install an update only when `@version` goes up, so bump it with each edit you want them to pick up.

The third-party styles, [`modern-hacker-news.user.css`](styles/modern-hacker-news.user.css) and [`nixos-wiki-catppuccin.user.css`](styles/nixos-wiki-catppuccin.user.css), keep their userstyles.world `@updateURL`, so Stylus updates them from there. The files here are the installed copy and can fall behind upstream.

## Writing userstyles

Every file here is UserCSS: a `==UserStyle==` block with `@name`, `@namespace` and `@version`, then `@-moz-document` rules for the sites. Stylus's per-style exclusions have no UserCSS form, so [`pragmatapro-everywhere.user.css`](styles/pragmatapro-everywhere.user.css) keeps its exclusions as a `regexp()` with a negative lookahead. Stylus matches `regexp()` against the whole URL, so `(?!(?:a|b)$).*` applies everywhere except `a` and `b`. Backslashes in `regexp()` strings must be doubled.

## Notes

- The server listens on `127.0.0.1` only. Hidden files are not served.
- Logs: `~/Library/Logs/userscripts-output.log` and `userscripts-error.log`. A request for a folder that does not exist logs a 404 warning; the page shows "No `.user.js` files in `scripts/` yet." (or the styles equivalent) for it, as it does for an empty folder.
- Restart the agent: `launchctl kickstart -k gui/$(id -u)/org.nixos.userscripts`.
