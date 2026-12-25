---
description: claude-mem on the popover's Apps tab: its model usage and worker health, green, amber or red. Shown when claude-mem is installed and its switch is on. Use when Apps has a dot or never shows, or a number is missing.
---

# claude-mem

[claude-mem](https://github.com/thedotmack/claude-mem) runs a local worker
that calls a model for every observation it saves. When that worker stops,
falls back to a slower endpoint or builds up a queue, nothing else on the Mac
says so. The **Apps** tab does.

It is for people who run claude-mem. ay-bar looks for
`~/.claude-mem/settings.json`, the file the worker's address is read from.
Without it there is no Apps tab and nothing else happens: no request, not even to
localhost. It looks again every ten minutes and when Settings, General opens.

With the file, and the claude-mem switch in Settings, General on (the
default), ay-bar reads, once a minute:

- the worker's `/api/llm-usage?window=1h` and `?window=24h`: requests,
  errors, latency, tokens, by model, purpose and endpoint
- the worker's `/api/metrics?window=1h`: uptime, queue, Chroma and the p95 of
  each kind of operation. A worker without that endpoint answers 404, and the
  page leaves those lines out

Every five minutes it also asks ay-gateway for claude-mem's share of today's
requests, with the address and the key on Claude's settings page. The gateway
knows claude-mem by the name of its client key. ay-bar's own key needs usage
access `all` for this; without it the line says *Not available*.

The worker's address comes from `CLAUDE_MEM_WORKER_HOST` and
`CLAUDE_MEM_WORKER_PORT` in `~/.claude-mem/settings.json`, `127.0.0.1:37777`
otherwise. Nothing else in that file is read, and no Keychain.

## What you see

The popover has a third tab beside Quotas and Models, **Apps**. It says
*Working*, or what is wrong in words, and shows:

- **Errors, Fallback, Average time, Held** over the last hour, with the 24-hour
  value below. *Held* is what the queue still keeps.
- **Models it uses**: requests by model over 24 hours.
- **Details**: purposes, errors by outcome, tokens, Chroma, the p95 of other
  operations, and claude-mem's part of the gateway's requests today.

The worker doesn't say which account a request ran on, so the page has no
accounts. A number the worker doesn't send is left out.

When something is over its threshold, a dot in the colour of the problem sits
on **Apps**, so you see it from Quotas and Models too. The footer says when the
worker last answered, and the refresh button (⌘R) asks it again at once.

There is no Apps tab when `~/.claude-mem/settings.json` does not exist, or when the
claude-mem switch in Settings, General is off. Off, the worker is not read at
all.

## Status rules

| Colour | When |
|---|---|
| Red | the worker does not answer; Chroma is disconnected (a Chroma in `disabled` mode is not); more than 20% of the last hour's model calls failed |
| Amber | more than 10% of the last hour's model calls failed; more than 200 observations queued; the oldest queued for more than 30 minutes; keyword search stood in for semantic search in the last hour; a fallback endpoint served more than 10% of the last hour; semantic search p95 above 3 seconds |

The thresholds live in one place, `ClaudeMemThresholds`.

## Gotchas

- **No Apps tab, claude-mem installed**: check that `~/.claude-mem/settings.json`
  exists and that the switch in Settings, General is on. Opening Settings
  looks again at once; otherwise the next look is within ten minutes.
- **Red after a restart**: the page says *Not answering* until the
  worker is back, then turns at the next minute.
- **No gateway line**: the gateway writes the `client` field only after it
  restarts on a plugin that knows it; older lines are not counted.
