---
description: Sign an account in to ay-gateway from ay-bar, no terminal, through the gateway's own OAuth login, and list its accounts. Use when Add Account offers no provider, a login never finishes, or the gateway runs on another machine.
---

# Gateway accounts

Settings → **Gateway** → **Accounts** lists the logins ay-gateway holds, and **Add Account** signs a new one in. The person icon in the dropdown's bottom bar opens the same thing. The gateway runs the OAuth login and keeps the credential; ay-bar opens the sign-in page and waits for the gateway to say it's done. ay-bar never sees a token.

It uses the gateway's management key, the one [gateway plugins](../gateway-plugins/README.md) use. Save it first.

## Adding an account

1. **Add Account** asks the gateway which login routes it has and shows the providers it can sign in to.
2. Pick one. ay-bar asks the gateway for the sign-in page and opens it in your default browser.
3. Sign in there. ay-bar checks with the gateway every 2 seconds. **Cancel** stops the login on the gateway too, and **Open Again** reopens the page if you closed it.
4. On success the card says *Signed in as \<email\>* and the account list reloads. The email comes from the gateway's credential list, masked when *Hide account emails* is on.

The gateway now serves the account, and a Claude account shows up in ay-bar with its limits, [on its own](../../../providers/claude/README.md#through-the-gateway). ay-bar does not set up the `ay` CLI's per-account pin key or its profile: if you use the CLI, `ay login` does that for a Claude account, and `ay-claude-<name>` starts Claude Code on it.

## Signing in to an account again

**Sign in again** on a Claude account that is read through the gateway starts that account's sign-in at once: the provider's page opens in the browser, and Settings shows who it is for, with **Cancel**. **Sign in** on a Claude card nobody signed in to does the same for a new account.

- The gateway renews the account's own credential, so nothing is there twice. If it was turned off, it stays off, and the card says so.
- If you sign in as somebody else, the gateway refuses it, saves nothing, and the card says so. When the gateway no longer holds the account you asked for, or has no v8 routes, it can't refuse: it keeps the other account, and the card names it.
- One sign-in runs at a time. Asking for another account meanwhile says to finish or cancel the first.
- **Try again** repeats one that failed, timed out or was cancelled, for the same account.

## Turning an account on

An account that is off in the gateway says *turned off* in the list. **Turn on** is on its card, see [Claude](../../../providers/claude/README.md#an-account-that-is-turned-off).

## Providers offered

| Provider | Sign-in | Offered when |
|---|---|---|
| Claude | browser | always |
| ChatGPT / Codex | browser | always |
| GitHub Copilot | device code | the gateway has the v8 management routes |
| Gemini (Antigravity) | browser | always |
| A plugin's login | browser | the gateway has v8 routes and the plugin is loaded and reports an OAuth provider |

These are the logins the `ay login` CLI knows. The gateway has a few more built in (Kimi, xAI, Meta, Devin); ay-bar leaves them out. Copilot signs in to github.com only; a GitHub Enterprise tenant still needs the gateway's `-copilot-login -copilot-host`.

A device-code login shows the code to type on the provider's page, with a **Copy Code** button.

## A gateway on another machine

A browser login ends with the provider sending the browser to `localhost`, on port 54545 for Claude and 1455 for Codex. ay-bar listens there while the sign-in runs, on this Mac's loopback addresses only, and hands the address the browser came back to, with its one-time code, to the gateway. So the sign-in finishes in this Mac's browser wherever the gateway runs, also behind an SSH tunnel.

- It takes the one page this sign-in waits for, once, and writes the code nowhere. The port is free again when the sign-in ends, is cancelled or times out.
- A gateway on this Mac has the port itself and takes the answer without ay-bar.
- When another program has the port and the gateway is on another machine, ay-bar says so and doesn't open the page: use **Copy link** in a browser on the gateway's machine.

A device-code login (Copilot) comes back nowhere and works from any browser.

## Routes used

ay-bar asks `GET /v8/management/oauth/status` with no state once, which starts nothing, to tell a v8 gateway from an older one.

| Step | v8 | v0 |
|---|---|---|
| Start | `GET /v8/management/oauth/auth-url?provider=<id>&is_webui=true` | `GET /v0/management/<provider>-auth-url?is_webui=true` |
| Status | `GET /v8/management/oauth/status?state=<state>` | `GET /v0/management/get-auth-status?state=<state>` |
| Hand in the browser's answer | `POST /v8/management/oauth/callback` with `provider` and `redirect_url` in the body | `POST /v0/management/oauth-callback`, same body |
| Cancel | `DELETE /v8/management/oauth/session?state=<state>` | `DELETE /v0/management/oauth-session?state=<state>` |
| Accounts | `GET /v0/management/auth-files` | same |
| Turn one on | `PATCH /v0/management/auth-files/status` with its id and `disabled: false` | same |
| Their names | `GET /v8/management/config/plugins/configs/account-scope/pins` | none |

A sign-in for an account the gateway holds adds `&target_auth_id=<its id>` to the v8 start route.

`is_webui=true` makes the gateway open the callback listener itself, as its web UI needs. The status answers `wait`, `ok` or `error`. ay-bar reads only the id, provider, email, label, status, timestamps and on or off of each credential, never its tokens.

## When it stops

| The card says | Cause |
|---|---|
| Save the gateway's management key above first | No key saved. Nothing is sent. |
| The gateway rejected the management key | HTTP 401. Nothing more is sent until you save a key again, for accounts and plugins alike. |
| The gateway has no login for this provider | HTTP 404 on the start route: an older gateway. |
| The gateway could not finish the login: ... | The gateway's own reason, such as a state mismatch or a failed token exchange. |
| The gateway stopped waiting for the provider | The gateway gives a browser login 5 minutes. |
| No sign-in came back within N minutes | ay-bar's own limit: 5.5 minutes for a browser login, the device code's lifetime for a device login. ay-bar cancels the login on the gateway. |
| The gateway answered HTTP 500: failed to start callback server | Another login holds the callback port on the gateway's machine, often a CLI login still running. |

Three failed status checks in a row end the login. A 401 ends it at once.

## Gotchas

- **A taken port behind a tunnel.** With an SSH tunnel to a gateway on another machine, its address is this Mac's, so ay-bar can't tell that a program holding port 54545 isn't the gateway. The sign-in then times out: quit that program and try again.
- **One login at a time.** The buttons stay off while one runs.
- **No email in the result.** A Claude login that writes over an existing credential with the same timestamp can't be told apart; the card then says the account is in the list.
- **No secrets in the log.** ay-bar logs the provider id and the outcome. The key, the page link, the state, the device code and the email stay out of `~/Library/Logs/AyBar/AyBar.log`.
