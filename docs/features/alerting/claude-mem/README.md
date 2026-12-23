---
description: The claude-mem line in Quotas and its page: its model usage and worker health, green, amber or red. Shown when claude-mem is installed and its switch is on. Use when the line is red or amber, never shows, or a number is missing.
---

# claude-mem

[claude-mem](https://github.com/thedotmack/claude-mem) runs a local worker
that calls a model for every observation it saves. When that worker stops,
falls back to a slower endpoint or builds up a queue, nothing else on the Mac
says so. This line does.

The card is for people who run claude-mem. ay-bar looks for
`~/.claude-mem/settings.json`, the file the worker's address is read from.
Without it there is no line and nothing else happens: no request, not even to
localhost. It looks again every ten minutes and when Settings, General opens.

With the file, and the claude-mem switch in Settings, General on (the
default), ay-bar reads, once a minute and only on this Mac:

- the worker's `/api/llm-usage?window=1h` and `?window=24h`: requests,
  errors, latency, tokens, by model, purpose and endpoint
- the worker's `/api/metrics?window=1h`: uptime, queue, Chroma and the p95 of
  each kind of operation. A worker without that endpoint answers 404, and the
  page leaves those lines out
- the gateway's usage file (`~/.local/share/llm-archive/usage/*.jsonl`, or
  `$LLM_ARCHIVE_USAGE`) for claude-mem's share of today's gateway requests

The worker's address comes from `CLAUDE_MEM_WORKER_HOST` and
`CLAUDE_MEM_WORKER_PORT` in `~/.claude-mem/settings.json`, `127.0.0.1:37777`
otherwise. Nothing else in that file is read. No Keychain, no credential.

## What you see

In **Quotas**, under the accounts, one line: *Working*, the last hour's
requests and errors. When something is over its threshold the line becomes a
card with errors, fallback, average time and requests, and the reason in words.
Click it for the page:

- **Errors, Fallback, Average time, Held** over the last hour, with the 24-hour
  value below. *Held* is what the queue still keeps.
- **Models it uses**: requests by model over 24 hours.
- **Details**: purposes, errors by outcome, tokens, Chroma, the p95 of other
  operations, and claude-mem's part of the gateway's requests today.

The worker doesn't say which account a request ran on, so the page has no
accounts. A number the worker doesn't send is left out.

Nothing shows when `~/.claude-mem/settings.json` does not exist, or when the
claude-mem switch in Settings, General is off. Off, the worker is not read at
all.

## Status rules

| Colour | When |
|---|---|
| Red | the worker does not answer; Chroma is disconnected (a Chroma in `disabled` mode is not); more than 20% of the last hour's model calls failed |
| Amber | more than 10% of the last hour's model calls failed; more than 200 observations queued; the oldest queued for more than 30 minutes; keyword search stood in for semantic search in the last hour; a fallback endpoint served more than 10% of the last hour; semantic search p95 above 3 seconds |

The thresholds live in one place, `ClaudeMemThresholds`.

## Gotchas

- **No line, claude-mem installed**: check that `~/.claude-mem/settings.json`
  exists and that the switch in Settings, General is on. Opening Settings
  looks again at once; otherwise the next look is within ten minutes.

- **Red after a restart**: the line says *Not answering* until the
  worker is back, then turns at the next minute.
- **No gateway line**: the gateway writes the `client` field only after it
  restarts on a plugin that knows it; older lines are not counted.
