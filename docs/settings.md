---
description: What's in ~/.aybar/settings.json, one example per namespace, and where tokens and API keys are stored instead (the app's credential file). Use when editing settings by hand or adding a setting.
---

# Settings File

The Settings window lists the options that apply right now. A hidden one keeps its value, and a search for it opens the option that brings it back. Everything you set is saved to one JSON file:

```
~/.aybar/settings.json
```

Secrets are the exception: API keys and tokens never go in this file. See [where secrets live](#where-secrets-live).

## Format

Keys are written with dots in code (`app.themeMode`), and each dot is one level of nesting in the file:

```json
{
  "app": { "themeMode": "ay" },
  "providers": { "claude": { "isEnabled": true } }
}
```

A key that's missing means "use the default", so a fresh install starts with an almost empty file. Keys ay-bar doesn't recognize are kept when it saves.

## Namespaces

| Namespace | Holds | Example |
|---|---|---|
| `app.*` | App-wide preferences: theme, menu bar readout, refresh, the run-out warning, status colors, notch, Touch Bar. `app.burnRateWarningEnabled` is *When the pace says a quota runs out before its reset*, in Notify: `true` colours and alerts by the forecast ([status colors](features/quota/status-colors/README.md)). `app.burnRateThreshold` is retired and ignored if present. `app.adaptiveRefreshEnabled` is *Refresh faster while a quota moves* (default `false`, [adaptive refresh](features/monitoring/adaptive-refresh/README.md)). `app.notchWhenIdle` is the notch's *When nothing is happening*: `"showQuota"` (the default, also for an unknown value) or `"hide"` ([notch](features/activity/notch/README.md)). `app.claudeMemEnabled` is the claude-mem switch (default `true`): `false` hides the Apps tab and stops reading the worker ([claude-mem](features/alerting/claude-mem/README.md)) | `"app": { "burnRateWarningEnabled": true }` |
| `providers.<id>.*` | Per-provider switches, keyed by the provider id | `"providers": { "gemini": { "isEnabled": false } }` |
| `providers.order` | Your provider display order — the popover pills, the All page and ⌘1–⌘9 follow it; unset means registration order | `"providers": { "order": ["codex", "claude"] }` |
| `providers.<id>.cliPath` | The *CLI location* a person chose for a provider that runs a CLI; absent means "find it as usual" (#210) | `"providers": { "claude": { "cliPath": "/opt/tools/bin/claude" } }` |
| `providers.<id>.hiddenQuotaKeys` | Quotas a person stopped watching for a product, by quota key (`model:gemini-2.0-flash`); shared by its accounts. A key no longer reported is ignored, and hiding every quota hides none (#140) | `"providers": { "gemini": { "hiddenQuotaKeys": ["model:gemini-2.0-flash"] } }` |
| `providers.<id>.restWhenEmpty` | [Rest when empty](features/monitoring/rest-when-empty/README.md): absent until turned on in Settings → Providers; then where the product is, written by ay-bar after each refresh: `{"state": "watching"}`, `{"state": "resting", "since": <seconds since 1970>}` or `{"state": "shownAnyway"}`. Never touches `isEnabled` | `"providers": { "claude": { "restWhenEmpty": { "state": "watching" } } }` |
| `claude.gatewayAuth`, `claude.gatewayAuthFound`, `claude.gatewayName`, `claude.gatewayPerson`, `claude.gatewayRemoved` | The [ay-gateway account](providers/claude/README.md#through-the-gateway) your own Claude login is read with: its file name, written by you or by ay-bar. ay-bar wrote it when `gatewayAuthFound` holds the same value, and takes it back when the account is gone; a value only you wrote is never touched. `gatewayName` is its name there, `gatewayPerson` a hash of who was signed in when ay-bar wrote it, `gatewayRemoved` the accounts you removed here | `"claude": { "gatewayAuth": "claude-work.json" }` |
| `<provider>.gatewayURL2`, `gatewayKeyFile2`, `gatewayAuth2`, up to `9` | [Another gateway](features/usage-history/daily-usage/README.md#a-login-used-through-two-gateways) the default login is used through: address, key file, and its file name there if it differs. An added account has the same values in its `probeConfig`. `gatewaysOf-<account>` holds them while the first gateway doesn't have the account | `"claude": { "gatewayURL2": "http://127.0.0.1:8320", "gatewayKeyFile2": "~/.config/aybar/gateway-2.json" }` |
| `<provider>.*` | A provider's own settings, each named in its definition's `settings` (`<id>.<setting>`), and its data source choice (`<id>.probeMode`) | `"kimi": { "probeMode": "api", "region": "international" }` |
| `hook.*` | [Session hooks](features/activity/session-hooks/README.md) | `"hook": { "enabled": true }` |
| `api.*` | [Local API](features/alerting/local-api/README.md) and MCP server: `api.enabled` is the one switch (default `false`). The port is 19848, or whatever the server took if it was busy — read `~/.aybar/api-port`, never a setting | `"api": { "enabled": true }` |
| `alerts.thresholds` | [Quota alerts](features/alerting/quota-alerts/README.md): the percentages you chose | `"alerts": { "thresholds": [60, 35] }` |
| `alerts.depleted`, `alerts.loginBroken`, `alerts.loginWorksAgain`, `alerts.sessionWaiting` | Which notifications Notify sends: a quota at 0%, a gateway login that breaks, one that works again (all `true` by default) and a Claude Code session that waits for you (`false` by default). They only stop the notification on this Mac, not the webhooks. `alerts.brokenLogins` is the app's own note of the logins last seen broken: only a change from it is told, and never what the first report finds | `"alerts": { "sessionWaiting": true }` |
| `alerts.webhooks` | [Webhooks](features/alerting/webhooks/README.md): each webhook's id, name, channel (`slack` · `json`), scope (`provider`, `null` for every login), what it sends and whether it is on. Never its URL | `"alerts": { "webhooks": [{ "id": "9F2C…", "name": "#ai-quota", "channel": "slack", "provider": null, "quotaAlerts": true, "statusAlerts": false, "recap": false, "isOn": true }] }` |
| `alerts.recapSentAt` | [Recap alerts](features/alerting/recap-alerts/README.md): when the last weekly recap went out, as seconds since 1970, so a relaunch inside the week sends again never | `"alerts": { "recapSentAt": 1793670500 }` |
| `notify.*` | [Notify!](features/alerting/notify/README.md) device link and surfaces | `"notify": { "enabled": true, "widgetEnabled": true }` |
| `ext-<extension-id>.*` | A user [extension](features/providers/extensions/README.md)'s non-secret config fields, as provider settings. Values an older version kept under `extensions.<extension-id>.*` move here once | `"ext-my-api": { "baseURL": "https://…" }` |

Provider ids are the folder names under [providers/](providers/) (`claude`, `codex`, `zai`, `opencode-go`…). A provider's settings are listed in its definition, `Modules/Providers/Resources/Providers/<id>.json`; an added account's own values are kept with that account. A value an older version saved under another key, or as a number or a list, is still read, and moves to `<id>.<setting>` the first time it's saved.

A few `app.*` keys worth knowing:

| Key | Values |
|---|---|
| `app.backgroundSyncEnabled`, `app.backgroundSyncInterval` | *Refresh every*: on or off, and the seconds between two refreshes. With neither stored, ay-bar refreshes every 300 seconds. `false` is Manual |
| `app.themeMode` | `ay` (default), `ink`, `graphite`, `mono`, `system`, `light`, `dark`, `cli`, or `imported-<name>` |
| `app.usageDisplayMode` | `remaining` (default), `used`, `pace` |
| `app.menuBarProviderLogoEnabled` | `false` (default) shows a single readout without a logo; `true` starts it with the provider's logo. Several providers or accounts always show logos |
| `app.menuBarAccountLabelsEnabled` | `true` (default) shows names when the same provider has multiple enabled accounts; `false` hides those names. Single accounts never show an account name in either mode |
| `app.hideAccountEmail` | Absent (default): an account's email line is masked as `s***@g***.com`, and an account without a name is called by the part before the `@`, with the domain only when two would read the same. `false` shows emails in full. `true` (Settings → **General** → **Hide account emails**) also hides them in lists and the menu bar, where such an account becomes *Claude 1*, *Claude 2*. **Show emails** in Settings → Providers and the eye in an account's detail switch between the first two ([#375](https://github.com/tanguc/ay-bar/issues/375)) |
| `app.popoverTitle` | `""` (default) shows **ay-bar** at the top of the popover; any other text shows there instead, on one line, at most 24 characters ([popover title](features/app/popover-title/README.md)) |
| `app.popoverOpensOn` | `whereILeftIt` (default) keeps the page the popover was on; `all` opens it on the All page every time. Unset with the old `app.overviewModeEnabled` on reads `all` ([all providers](features/monitoring/all-providers/README.md)) |
| `app.allPageStyle` | `accounts` (default) gives each provider a card with a row per account; `rings` reads each provider as a card led by its tightest quota; `bars` gives each provider a row with a bar per quota, shortest window first ([all providers](features/monitoring/all-providers/README.md)) |
| `app.usageSections.<section>` | Which usage sections the popover shows under the quotas (Settings → **General** → **In the popover**), each `true` or `false`: `today` (the Cost, Tokens and Working Time cards, and other apps' cards), `lastThirtyDays` (the chart on the Models tab) and `weeklyRecap` (the All page's recap) are shown by default; `lastYear` (the heatmap) and `modelMix` are hidden by default, and the year's logs are read only while one of them is shown ([insights](features/usage-history/insights/README.md)) |
| `app.showDailyUsageCards` | Read only for compatibility: when `false` (the one switch that came before the sections), every section with no `app.usageSections` value of its own reads hidden. `true` or absent leaves each section's default |
| `app.popoverTextSize` | `medium` (default), `large`, `extraLarge` — scales the popover's text up to 1.4× and widens the window to fit. No smaller step is offered: the popover's smallest labels are already 8pt |
| `app.menuBarShows` | `tightest` (default on a new Mac) shows the limit closest to running out; `chosen` shows the accounts you picked; `lastViewed` shows the account you last opened in the popover. After an update from 0.4.1 or earlier with the percentage or the reset time on, ay-bar writes `chosen`, so the 5-hour limit you saw stays |
| `app.lastViewedAccountId` | The account you last opened in the popover, such as `codex.work`. The popover opens on it after a relaunch, and `lastViewed` shows it. It stays stored while the account is paused or gone |
| `app.menuBarProviderSettings` | Per-provider menu bar choices: `{ "codex": { "primaryQuotaKey": "session", "secondaryQuotaKey": "weekly", "stacked": false, "stackedSize": "small" } }` |
| `app.nativeMenuBarIconsEnabled` | `false` (default) keeps brand colors; `true` uses monochrome provider marks for every menu bar account, adapting to the bar’s appearance |
| `app.statusColorOverrides` | `{ "warning": "#F2BF33" }`; only the levels you set |

The full list is the code: app-wide keys are read and written in [`JSONSettingsRepository.swift`](../Sources/Infrastructure/Settings/Storage/JSONSettingsRepository.swift), and provider keys, extensions' included, come from each definition's `settings` (an extension's config is read as one in [`Extensions.swift`](../Modules/Providers/Sources/Extensions.swift)).

## Editing by hand

1. **Quit ay-bar first.** It loads app-wide settings once at launch and writes them back when they change, so an edit made while it runs can be lost or ignored.
2. Keep the file valid JSON. **If it doesn't parse, ay-bar treats it as empty**, and the next setting you change rewrites the file with only that one key. Keep a copy before editing.
3. Relaunch.

Deleting the file resets every setting to its default. Secrets stay where they are.

## Where secrets live

This fork keeps every secret ay-bar stores in one file, `~/.aybar/credentials.json`, a JSON object created with mode 0600 inside a 0700 folder. It replaced the Keychain because a Keychain item is tied to the app's signature, and a locally built (ad hoc signed) ay-bar was asked for the login password on every read after a rebuild.

| Secret | Stored in |
|---|---|
| Provider keys you paste into ay-bar: API keys, tokens, session cookies, for the default login and every added account | `~/.aybar/credentials.json` |
| Notify! device token | `~/.aybar/credentials.json` |
| The gateway's management key ([gateway plugins](features/settings/gateway-plugins/README.md), [gateway accounts](features/settings/gateway-accounts/README.md)), under `gateway-management-key` | `~/.aybar/credentials.json` |
| [Webhook](features/alerting/webhooks/README.md) URLs (a Slack URL carries a token), under `webhook-url-<id>` | `~/.aybar/credentials.json` |
| Secret fields of user extensions | `~/.aybar/credentials.json` |
| Your provider sign-ins (Claude Code, Codex, Gemini, Grok, Cursor...) | Where that provider's own CLI or app keeps them. ay-bar reads them there; see each [provider doc](providers/) |

- **The credential file** is not encrypted beyond your account's file protection. Delete a key in Settings and it leaves the file.
- **Older keys** that a previous version kept in the app's macOS preferences (`defaults read com.tanguc.aybar`, keys starting `com.tanguc.aybar.credentials.`) or in the Keychain under the service `com.tanguc.aybar.credentials` move into the file the first time they are read. The preferences copy is the fallback if the file cannot be written.
- **Environment variables**: some providers take a key from an env var instead (`zai.glmAuthEnvVar`, `copilot.authEnvVar`, `minimax.authEnvVar`...). The settings file stores only the variable's *name*, never its value.
- **Another tool's login** (the GitHub CLI's, Antigravity's, Claude Code's) is read from that tool's own Keychain item or file and never written by ay-bar, except where the provider's doc says it renews a token there.

## See also

[Troubleshooting](troubleshooting.md) · [ENGINE_DESIGN §2.2](architecture/ENGINE_DESIGN.md#22--settings-one-form-two-scopes) for how a provider's settings form is read and kept


## Additional Codex accounts

`providers.codex.accounts` stores `ProviderAccountConfig` entries: an opaque local
`accountId`, empty `label`, login `email`, and `probeConfig.folder` plus
`probeConfig.accountId` (who is signed in to that folder). Tokens remain in that
Codex home's `auth.json`. Accounts saved before #577 as `codexHome` /
`chatgptAccountId` (Claude: `configDirectory` / `loginEmail`) are read under the
new names through `JSONSettingsRepository.renamedAccountValues`.
Instances use `codex.<accountId>` for enabled state and menu bar selection/settings;
the original account keeps `codex`. `codex.probeMode` remains shared.
Removing an account deletes its entry and menu bar selection, not its Codex files.
