---
description: Daily usage cards in the popover show today's cost, tokens and working time against yesterday, counted by ay-gateway or read from a tool's own logs. Use when the cards are missing, dimmed, or the numbers look off.
---

# Daily Usage

On a provider's page, **Today** compares what you've used so far with all of **yesterday**:

| Row | Shows |
|---|---|
| **Cost** | Estimated spend at API list prices, in USD; shown only when a day holds a cost |
| **Tokens** | Input, output and cache tokens |
| **Working time** | Time you were active, shown only when there is some |

Each has one block for every tenth of yesterday, and says it in words: *76% of yesterday*, *124% of yesterday*, or *nothing yesterday*.

The last 30 days, by day, hour and model, are on the [Models](../models/README.md) tab.

## Quick start

The cards and the chart are **on by default**. Turn each off or on in Settings → **General** → **In the popover**: **Today** is the cards, **Last 30 days** the chart on the Models tab.

They appear for accounts whose requests ay-gateway counts, and for tools that keep their own logs:

| Provider | Reads |
|---|---|
| Claude | ay-gateway, for the login's gateway account. Your usual login also gets a **Claude Desktop · Token Usage** card from `Claude/buddy-tokens.json` under app-data (`~/Library/Application Support` on Mac, `%APPDATA%` on Windows), with tokens only and no cost |
| Copilot | ay-gateway, for the login's gateway account |
| NanoGPT, OpenUncensored, Venice | ay-gateway, for the requests it sent to the provider's host, whatever key served them |
| Codex | Codex's session logs in `~/.codex/sessions/`, with tokens only and no cost |
| Mistral | Vibe session metadata in `~/.vibe/logs/session/` |
| Oh My Pi | omp's session logs in `~/.omp/agent/sessions/**/*.jsonl` (or `$PI_CODING_AGENT_DIR/sessions`), subagents included; every account omp drives adds up under Oh My Pi. See [Oh My Pi](../../../providers/omp/README.md#daily-usage) |
| OpenCode | opencode's own database (`~/.local/share/opencode/opencode.db`), read directly: every assistant message of the last 30 days, whatever provider opencode drove, as one total. OpenCode 1 and 2 both work. See [OpenCode Go](../../../providers/opencode-go/README.md#daily-usage) |
| Extensions | Whatever the extension's `dailyUsage` section returns; see [extensions](../../providers/extensions/README.md) |

The logs are only read; nothing in them is sent anywhere.

## Usage from the gateway

ay-gateway counts each request, prices it and works out the working time. ay-bar asks for the numbers and shows them. It keeps no copy, no price list and no rules for a day of its own.

Two things have to be right at the gateway:

1. It is ay-gateway 0.9 or newer.
2. ay-bar's client key has usage access `all`, or ay-bar sees only what that key itself used. With the key's name in the gateway: `ay-gateway usage access NAME all`. A key without a name is given by its fingerprint, see `ay-gateway usage --help`.

Days from before the gateway counted are empty. `ay-gateway usage import --fill-cost FILES` adds them from ay-logbook's usage files.

- **Address and key** are the `gatewayURL` and `gatewayKeyFile` settings of the provider. Copilot, NanoGPT, OpenUncensored and Venice use the ones on Claude's page unless you give them their own, for accounts on a second gateway. The two go together: with an address of its own, a provider needs a key file of its own too, and ay-bar never sends Claude's key there. With only a key file of its own, the address is `http://127.0.0.1:8317`.
- **A login used through two gateways** can name the other one, see [below](#a-login-used-through-two-gateways).
- **Today is live.** While the popover is open, or the notch panel, one stream per gateway brings each request a moment after it ends. With nothing open there is no stream. When you open the popover, the numbers from last time are dimmed until the first answer. A gateway that goes silent is noticed after 40 seconds.
- **Several accounts** are added up by the gateway in one answer. ay-bar adds only what comes from two places, such as two gateways, or the gateway and Codex's logs. The Models tab says which places are in its numbers.
- **The account named in ay-bar** is sent as a hash, never as its file name.

When the numbers can't be read, the last ones stay, dimmed, with the time they are from:

| It says | What to do |
|---|---|
| *ay-gateway doesn't answer* | Start the gateway, or check the address in Settings. ay-bar tries again by itself, with longer waits each time, and at once when the Mac wakes or changes network |
| *ay-gateway refused the key* | Check the key in the gateway key file |
| *This ay-gateway is too old to count usage* | Update ay-gateway to 0.9 or newer |
| *This gateway key sees only its own usage* | Give the key usage access `all`, as above. It takes the gateway's management key |
| *ay-gateway doesn't count usage now* | Turn on the gateway's `account-scope` plugin. Requests made without it are not counted later |
| *ay-gateway has no live connection left* | Close other programs that follow the gateway's usage. A key can have 10 connections. ay-bar tries again by itself |
| *No gateway key to ask for usage with* | Set the gateway key file on the provider's page in Settings, or on Claude's page if the provider has no gateway of its own |

### A login used through two gateways

A second gateway that has its own copy of a login counts what goes through it, and the first one doesn't know. Name it on the login: Settings → **Providers** → the provider → **Edit** on the account → **Add a gateway it is also used through**. Give its address, a key file for it, and the account's file name there when it is another than here. The key needs usage access `all` on that gateway too.

In `~/.aybar/settings.json` these are three values with a number, from 2 to 9, in the account's `probeConfig`. Quit ay-bar before you edit the file: it reads them when it starts.

```json
"probeConfig": {
  "gatewayAuth": "claude-acme.json",
  "gatewayURL2": "http://127.0.0.1:8320",
  "gatewayKeyFile2": "~/.config/aybar/gateway-2.json",
  "gatewayAuth2": "claude-acme-sso.json"
}
```

For the provider's default login they stand beside its `gatewayAuth`, as in `"claude": { "gatewayURL2": "…" }`. Without `gatewayAuth2` the login's own `gatewayAuth` is used.

- Today, the live numbers, Stats, the year and the recap add up the answers of these gateways. The Models tab and the recap say which ones are in the total. Limits come from the provider's own gateway, as before.
- Each key is sent to its own address only. Without a key file, ay-bar says so and asks nothing there.
- When one gateway doesn't answer, the numbers of the others stay, and ay-bar names the missing one: *127.0.0.1:8320: it doesn't answer. Its usage is not in these numbers.* When it answered before, its last numbers stay in the total, with their time. The recap leaves its part out and names it, and a webhook waits for it.
- An address that is named twice, or is the provider's own, counts once.
- When somebody else signs in to the login, the file names for the other gateways are cleared.

## How the numbers are worked out

- **Days** are calendar days in your time zone. The gateway keeps hours for 8 days; for a range that goes further back, it may answer in its own time zone, and the Models tab says so.
- **Cost from the gateway** is what the API would charge at list prices, fixed when the request was counted. It isn't your subscription bill, which is flat. A model without a known price shows `-`, never `$0.00`. A total that such requests are missing from is shown with how many there are, in Today and on the Models tab.
- **Hours** of the gateway begin on the hour in UTC. In a zone that is half an hour off, such as India's, a day's first bar begins at 23:30 the evening before, and its last ends at 23:30. The tools' logs are read by the same hours there.
- **Days from a tool's logs** are summed once, an hour after they end, and kept in `~/.aybar/usage-history/`; after that only today's logs are read, and of those only what was added since the last read, even after a relaunch. Tools delete their old logs, so for older days that folder is the only record: a new read never replaces a kept day with a smaller one, and deleting the folder loses those days.
- **Oh My Pi** cost is what omp recorded for each model call; its tokens are omp's own counts per call.
- **Mistral** cost and tokens are the totals Vibe itself records for each session.
- **Duplicates in logs are removed.** ay-bar keeps one entry per message where the log names it. [design.md](design.md) has the details.
- **Working time** adds up the stretches between your first and last message, and starts a new stretch after a gap of more than 30 minutes. The gateway counts two accounts at work at the same time once.

## Gotchas

- **A long answer shows up at its end.** Tokens and cost are known when a request finishes.
- **Cards from logs update when you open the popover**, not in the background, because scanning logs costs more than a quota check.
- **No cards at all**: nothing was used today or yesterday, the toggle is off, or nothing counts that provider's usage (Gemini and others). A Claude login that isn't on a gateway has no cards.
- **Cost looks high on a subscription**: that's expected. It's the API list-price value of your usage, not what you paid.
- **No Cost card, and the chart opens on Tokens**: that login's log prices nothing — a free plan (OpenCode Go), or a log that records a cost of zero for every message. Rather than a `$0.00` that means nothing, the Cost card is left out and the chart counts tokens; Cache is still offered.
- **Requests that don't go through the gateway** aren't in the gateway's numbers, and requests of other machines that do are. A tool's own logs hold only this Mac.
- **The first chart of a tool with logs takes a moment**: the first time, thirty days of logs are read; after that the closed days are kept and only today is read.

## See also

[Models](../models/README.md) · [design.md](design.md) — how a login's logs become days · [dedup.md](dedup.md) — how duplicates are found and why totals used to be ~4× too high · [extensions](../../providers/extensions/README.md) · [Claude](../../../providers/claude/README.md)
