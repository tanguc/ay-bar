---
description: Drive Tosun Bar from Raycast, Alfred, Shortcuts, BetterTouchTool or a terminal with tosun-bar://open, tosun-bar://refresh, tosun-bar://settings, tosun-bar://use and tosun-bar://show-anyway. Use when scripting Tosun Bar.
---

# URL Schemes

Tosun Bar registers the `tosun-bar://` URL scheme, so anything that can open a URL can trigger it.

| URL | Does | From a terminal |
|---|---|---|
| `tosun-bar://open` | Opens the popover and brings Tosun Bar to the front | `open tosun-bar://open` |
| `tosun-bar://refresh` | Refreshes every enabled provider now | `open tosun-bar://refresh` |
| `tosun-bar://settings` | Opens the Settings window | `open tosun-bar://settings` |
| `tosun-bar://use?provider=<id>&account=<name>` | New terminal sessions of that provider start on that login ([In use](../../in-use/README.md)). `account` is its name, its email or `default` | `open "tosun-bar://use?provider=claude&account=work"` |
| `tosun-bar://show-anyway?provider=<id>` | Draws a resting provider as usual until it has room again, the button in its notification ([Rest when empty](../../monitoring/rest-when-empty/README.md)) | `open "tosun-bar://show-anyway?provider=claude"` |

There are no other actions, and only `use` and `show-anyway` take parameters: exactly the documented ones, each once. Anything else, such as `tosun-bar://foo`, `tosun-bar://open/` or `tosun-bar://refresh?now=1`, is ignored and logged as "Received unhandled URL" in the [log](../../../troubleshooting.md).

## Examples

- **Raycast / Alfred**: add a quicklink or web search pointing at `tosun-bar://refresh`.
- **Shortcuts**: an *Open URLs* action with `tosun-bar://open`.
- **BetterTouchTool / MTMR**: set a widget's tap action to `tosun-bar://open`. The [Touch Bar](../../alerting/touch-bar/README.md) guide has full widget configs.
- **Shell or cron**: `open tosun-bar://refresh`.

## Gotchas

- `tosun-bar://open` only opens the popover. It doesn't toggle it, so running it again while the popover is open doesn't close it.
- Tosun Bar must be installed where macOS can find it (normally `/Applications`). If the URL opens nothing, launch Tosun Bar once by hand so macOS registers the scheme.
- The action can also be given as a path: `tosun-bar:///refresh` works the same as `tosun-bar://refresh`.
- `refresh` is a full refresh, the same as opening the popover: it covers every enabled provider, not only the menu bar ones, and includes the daily usage cards.

## See also

[Touch Bar](../../alerting/touch-bar/README.md) · [menu bar](../menu-bar/README.md) · [troubleshooting](../../../troubleshooting.md)
