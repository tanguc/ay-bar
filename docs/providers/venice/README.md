---
description: Show your Venice prepaid credit in dollars, using a Venice API key from an environment variable, a key file or the Keychain. Use when setting up Venice or when the connection test fails.
---

# Venice

Shows the [Venice](https://venice.ai) prepaid credit you can still spend, as a dollar balance ("Credits"). It is for API credit billed per token, so there is no quota window or reset time, only the balance.

## Setup

1. Create an API key in your [Venice API settings](https://venice.ai/settings/api). An inference key is enough, no admin key is needed.
2. Settings → Providers → Venice → turn it on. It is **off by default**.
3. Give ay-bar the key in one of three ways, checked in this order:
   - **Environment variable:** the one named in **Environment variable** (default `VENICE_API_KEY`).
   - **Key file:** the JSON file named in **Key file** (default `~/.config/aybar/venice.json`), with the key at `$.api_key`: `{"api_key": "..."}`. Keep it readable by you only (`chmod 600`).
   - **API key:** paste the key into **API key** and press **Save**. It is stored in the macOS Keychain.
4. Check it with **Test Connection** in **Venice Configuration**.
5. A second Venice account: **Accounts → Add Account** asks for that account's own API key.

## What it shows

- **Credits:** the credit left, in dollars.
- **Daily usage and cost:** today's tokens and cost, counted by ay-gateway for the requests it sent to `api.venice.ai`. ay-bar does not read a usage history from Venice, so only requests that go through the gateway are counted ([more](../../features/usage-history/daily-usage/README.md#usage-from-the-gateway)).

## Permissions

- The key is sent only to `api.venice.ai`.
- An added account uses only its own saved key, never the environment variable or the key file.

## Gotchas

- **The balance never changes the status color.** There is no total to measure it against, so the card always counts as healthy and no low-balance notification fires. Keep an eye on the number itself.
- **"Authentication required"** means Venice answered 401 or 403, or no key was found. Check the key and where you put it.
- **The environment variable must be in ay-bar's environment**, not only your shell profile. A variable exported in `~/.zshrc` isn't seen when the app starts from Finder or at login. Use the key file or paste the key instead.
- **DIEM and bundled credits are not shown.** Only the dollar balance is. If you pay with DIEM alone, the card says $0.

## See also

[design.md](design.md) · [troubleshooting](../../troubleshooting.md) · [Venice API settings](https://venice.ai/settings/api)
