---
description: Track your Codex plan, remaining quota and reset times through ay-gateway or a local Codex login.
---

# Codex

The card shows your plan and the time until each limit resets. If your plan only has a weekly limit, you won't see a five-hour session row. Separate limits for preview models appear below the main rows.

**Usage limit resets** counts your saved resets. **Credits** shows your balance in the same units as `codex`'s `/status`, or *Unlimited*. The price per credit depends on your plan.

## Setup

### Ask your agent

> Check whether ay-bar can read my Codex plan and remaining quota from ay-gateway without a second ChatGPT login. Tell me which data source the card uses.

### By hand with ay-gateway

Sign in to Codex on ay-gateway. With gateway account discovery configured, ay-bar finds the login and reads its plan and limits from `/v1/codex/usage`. The management key lists accounts. The client key reads only the limits it can see. You don't need a local Codex installation or a second ChatGPT sign-in.

Look for **via Gateway** on the card. If the gateway can't answer, ay-bar reports the failure instead of switching to a local login. Check that the gateway supports the route and that the account is enabled. The RPC and API choice applies only to standalone logins.

### Without ay-gateway

1. Install the [Codex CLI](https://github.com/openai/codex) and run `codex` once to sign in with your ChatGPT account.
2. Settings → Providers → Codex: turn it on (it is on by default).
3. Optional: in the same pane, **Codex Configuration → Data fetching method** picks RPC or API.

Not signed in yet? The Codex card says so. **Sign in** opens **Add account** in Settings, where your browser signs you in. ay-bar keeps that login in a folder of its own. `codex login` in a terminal signs in the usual one.

## Multiple accounts

Use **Accounts → Add Account** in the provider settings to add another ChatGPT login: sign in with your browser, or choose a Codex folder that's already signed in. Accounts are told apart by their ChatGPT account, so two workspaces under one email are two accounts. Each can be named and pinned separately in the menu bar. See [multiple accounts](../../features/providers/multi-account/README.md) for setup and reconnect instructions.

## Data sources

| Mode | Needs | When it applies |
|---|---|---|
| Gateway (automatic) | Gateway account discovery and a client key with access to the limits | The account is linked to ay-gateway |
| RPC (standalone default) | A local `codex` executable | You signed in locally |
| API | A ChatGPT sign-in saved in `~/.codex/auth.json` | You'd rather not start a `codex` process on every refresh |

RPC mode starts `codex app-server` for each refresh and asks it for your rate limits. If that fails it runs `codex` with `/status` and reads the screen instead. API mode calls the ChatGPT usage endpoint directly and refreshes the token in `~/.codex/auth.json` when it's more than 8 days old. Neither mode falls back to the other, so if one keeps failing, switch modes.

## CLI location

With only the Codex desktop app installed, ay-bar runs the `codex` inside it (`/Applications` or `~/Applications`); no separate CLI install is needed. A `codex` on your `PATH` comes first.

If ay-bar can't find the `codex` program, or finds a different one than you use, set **Settings → Providers → Codex → Configuration → CLI location**. Use **Choose…** to pick the program, or type its full path and press Return. The change takes effect immediately, for every account and for Add Account's sign-in. **Reset** goes back to finding `codex` on its own.

A shell alias or function (`alias c=…`) can't be used: ay-bar starts a program, not a shell. Run `which c` (or `type c`) in a terminal to see what the alias runs, and choose that. An alias that only points `codex` at another config folder is a second account, not a different program: add that folder in **Accounts → Add Account**.

## Daily usage

- **Read from** Codex's session logs in `~/.codex/sessions`, tokens only and no cost.
- **Only requests to OpenAI count.** A session log names its model provider, and a session can change it. What went to another provider, such as an ay-gateway you set up as one, isn't on this ChatGPT account, and ay-gateway counts its own requests. A log that names no provider counts.
- **Days read before this rule stay as they were.** Closed days are kept and not read again, so logs Codex has since removed aren't lost.
- **A changed OpenAI address isn't seen.** If you point Codex's own `openai` provider at a gateway, its logs still say `openai`, and the requests count here and at the gateway. Give the gateway a provider entry of its own in Codex's config.

## Gotchas

- **Codex login kept in the Keychain** (`cli_auth_credentials_store = "keyring"`): RPC mode works; click Refresh once after starting ay-bar. API mode needs `~/.codex/auth.json`, so it can't read a Keychain login ([#525](https://github.com/tanguc/ay-bar/issues/525)).
- **Sign in with ChatGPT, not an API key.** API mode reads only the OAuth tokens in `~/.codex/auth.json`. `OPENAI_API_KEY` isn't used. If the pane says "No OAuth credentials found", run `codex` and sign in.
- **"No rate limits available yet - make some API calls first"** means Codex hasn't reported a window for this account yet. Use Codex once, then refresh. Free plans without limits show 100% with "Free plan".
- **No countdown after a fallback.** When `app-server` fails and ay-bar reads the `/status` screen instead, it gets percentages but no reset times. Check the log for "Codex RPC failed".
- **Only a Weekly card on Pro.** Pro plans have no 5-hour limit, so Codex reports one window, a week long. ay-bar calls it Weekly; through 0.5.24 it was labelled Session. If you pinned or hid that Session quota, pin or hide Weekly instead.
- **Usage limit resets** is how many saved resets Codex says your account has. ay-bar only shows the count; you use a reset in Codex. No card means Codex didn't send a count.
- **"Could not find usage limits in Codex output" on ay-bar before 0.4.84.** Newer Codex CLIs removed the `untrusted` approval policy that older ay-bar versions passed, so both paths failed ([#259](https://github.com/tanguc/ay-bar/issues/259)). Update ay-bar.
- **"Session expired. Run `codex` in terminal to log in again."** (API mode) means the refresh token was expired, reused or revoked. Sign in again with `codex`.

## See also

[design.md](design.md) · [troubleshooting](../../troubleshooting.md)
