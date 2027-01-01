---
description: Track Antigravity's Gemini and Claude-and-others quota pools (5-hour and weekly) through ay-gateway, or from the app or `agy` on this Mac. Use when setting up Antigravity or when it shows an error.
---

# Antigravity

Shows Google Antigravity's shared quota pools: **Gemini**, **Claude & others** (every model that isn't Gemini), and **Gemini 4 Argon** when Antigravity reports it as a separate weekly pool. The Gemini and Claude pools each have a 5-hour and a weekly window; Argon has a weekly window (`Argon Weekly`). The Claude pool's windows are named "Claude 5h" and "Claude 7d", so you can tell which is which when several quotas sit side by side. Older Antigravity builds that don't report pools show a quota for each model instead.

## Setup

### Ask your agent

> Check whether ay-bar can read my Antigravity plan and limits from ay-gateway without a login on this Mac. Tell me what its card says for each account.

### By hand with ay-gateway

Sign in to Antigravity on ay-gateway, and turn the provider on in Settings → Providers. With gateway account discovery configured, ay-bar finds each account and reads its plan, its state and its limits from `/v1/antigravity/usage`. You need neither the app nor `agy` on this Mac, and ay-bar reads no login of theirs.

| The card says | What it means |
|---|---|
| *Needs verification* | Google refuses the account until you confirm it. **Verify** opens Google's page when the gateway has its address |
| *Plan ended* | The paid plan is over. The last numbers go |
| *Limit reached* | The 5-hour or weekly Gemini limit is used up. The card says when it is back |
| *Limits not reported* | The gateway has the account and tells no limits of it, as an older gateway does |

While the gateway has accounts, the login of the app on this Mac has no card: nobody can tell which of them it is.

### Without ay-gateway

1. Install [Antigravity](https://antigravity.google) (the desktop app or the `agy` CLI) and sign in.
2. Settings → Providers → Antigravity: turn it on (it is on by default). There are no other settings.

## How it reads your quota

Accounts ay-gateway holds are read there and nowhere else. Without one, ay-bar picks a source automatically on each refresh:

| Source | Used when | Needs |
|---|---|---|
| Local language server | The Antigravity app or `agy` is running | Nothing. ay-bar finds the process and calls its local API on `127.0.0.1` |
| Google Cloud Code | Nothing is running | The sign-in Antigravity / `agy` saved in your Keychain, while it's still valid |

## Permissions

- **Keychain.** When Antigravity isn't running, ay-bar reads its saved Google sign-in (Keychain item `gemini`, account `antigravity`) through `/usr/bin/security`. It never writes this item itself; when the saved sign-in has expired, it runs `agy models` once so `agy` renews it. If macOS asks whether to allow access, allow it, or the quota won't show while the app is closed.

## Gotchas

- **"Session expired. Sign in to Antigravity or run `agy` again."** The saved sign-in lasts about an hour. When it has expired, ay-bar runs `agy models` once to renew it; this message means Google refused the renewed one too, so sign in again. Before this fix, it showed whenever nothing had run Antigravity for an hour, though you were signed in ([#541](https://github.com/tanguc/ay-bar/issues/541)).
- **"Authentication required" with the app closed** means the saved sign-in expired and `agy` isn't on your login shell's `PATH` to renew it. Open Antigravity or run `agy` once, then refresh.
- **"Command did not complete within the timeout" with the app closed** was a bug in 0.4.92 and earlier ([#301](https://github.com/tanguc/ay-bar/issues/301)): ay-bar treated "no Antigravity process" as a failure and never tried the Cloud Code fallback.
- **The Claude pool shows as "Claude 5h" and "Claude 7d" cards, and the Gemini pool as Session and Weekly.** The cards are no longer grouped under "Gemini" / "Claude & others".
- **"Authentication required" while Antigravity is running** means none of the Antigravity processes ay-bar found (the app's language server, or `agy`) was started with a `--csrf_token`. Restart Antigravity.
- **"Could not connect to Antigravity API"** means the process was found but none of its local ports answered. This usually happens while the app is still starting. Try again shortly.
- **Gemini CLI quota is separate.** The [Gemini](../gemini/README.md) provider tracks Gemini Code Assist quota from the `gemini` CLI's sign-in.

## See also

[design.md](design.md) · [troubleshooting](../../troubleshooting.md) · [Gemini](../gemini/README.md)
