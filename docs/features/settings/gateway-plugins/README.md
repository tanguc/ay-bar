---
description: Switch ay-gateway's plugins (archive, account-scope, tellme and whatever else it reports) on and off from Settings, Gateway, with the gateway's management key. Use when a plugin switch is missing, greyed out, or the pane shows an error.
---

# Gateway plugins

Settings → **Gateway** lists the plugins ay-gateway reports, with an on/off switch each. A switch saves `plugins.configs.<id>.enabled` in the gateway's config and the gateway reloads without a restart. ay-bar only shows the gateway's state and sends the change; which plugins start off on a fresh install is the gateway's and its installer's choice (the archive plugin is optional and starts off).

## Set it up

1. On the gateway, set `remote-management.secret-key` in its config. Without it the gateway serves no management API at all.
2. In ay-bar, Settings → **Gateway**, paste that secret into **Management key** and press **Save Key**. It is not the client key ay-bar reads usage with: the gateway keeps the two apart.

The key is kept in `~/.aybar/credentials.json` (mode 0600) under `gateway-management-key`, like every other secret typed into the app. **Clear Key** removes it. The address is the one Settings → Providers → Claude → *ay-gateway* holds (default `http://127.0.0.1:8317`). The gateway only accepts management calls from the machine it runs on unless it sets `remote-management.allow-remote: true`.

## What you see

One row per plugin: its name, its version and id, and where it stands.

- **on**: enabled and loaded.
- **off**: switched off. A plugin that is off is not loaded, so it is not "registered" either; the switch turns it on and the gateway loads it.
- **on, not loaded yet**: enabled but the gateway has not loaded it, because it is still loading, failed to load (the gateway log says why), or plugin loading is off for the whole gateway (`plugins.enabled: false`, shown as a warning above the list).
- **unavailable**: the config names the plugin but no plugin file exists. The switch is off and disabled.
- **required by the gateway**: a plugin in `plugins.require` (account-scope, on a gateway that has its accounts split by key) has a disabled switch. The gateway refuses to serve without it. ay-bar reads `plugins.require` from the gateway's `/v0/management/config`, and only that field. If the gateway will not say, switching **account-scope** off asks for confirmation first.

## When it fails

| The pane says | Cause |
|---|---|
| Enter the gateway's management key | No key saved. Nothing is sent. |
| The gateway rejected the management key | HTTP 401. ay-bar stops asking until you save a key again. |
| The gateway banned this address | HTTP 403. The gateway bans an address for 30 minutes after 5 failed attempts. |
| The gateway only allows management from the machine it runs on | HTTP 403 from a non-local address. Use the local address or set `remote-management.allow-remote`. |
| The gateway has no management API | HTTP 404. No `remote-management.secret-key` is set. |
| Cannot reach the gateway | Down, wrong address or port, or a timeout. |

## Gotchas

- **ay-bar asks only when you do.** It lists plugins when the pane opens, on **Refresh**, and after a switch, never on a timer. An empty or wrong key counts as a failed attempt at the gateway, so ay-bar sends nothing without a key and nothing more after a 401.
- **A switch can lag a second.** The gateway answers once the config is saved and loads the plugin in the background. ay-bar reads the list again, and once more a second later while an enabled plugin is not loaded.
