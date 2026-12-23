---
description: The notification ay-bar sends when a login's quota gets worse — running low, critically low, depleted — and how a webhook can send it too. Use when a status notification arrives twice, never, or under the wrong name.
---

# Status alerts

ay-bar tells you, once, when a login's quota gets worse: *running low* (below 25%), *critically low* (below 10%, both yours to change), *depleted* (empty). With *Warn when a quota will run out before it resets* on, *running low* means it runs out before it refills, whatever is left ([status colors](../../quota/status-colors/README.md)). These are the alerts the menu bar's colours come from; your own percentages are [quota alerts](../quota-alerts/README.md).

## When it tells you

- When a login's status **gets worse**: healthy → low, low → critical, critical → depleted. Not while it stays there, and not when it recovers.
- **Once per window**: a login that eases and turns critical again before its quota resets is not told twice. After the reset it can be told again. A quota with no reset time can be told again once it reads healthy.
- **Per login**, named as the popover names it: *Work Quota Alert*.
- Quotas you hid in the popover are left out.
- A **paused** login is never refreshed, so it is never told.

## Somewhere else

A [webhook](../webhooks/README.md) with **Status alerts** ticked sends the same moment to Slack or your own URL.

## Gotchas

- **Nothing arrives**: allow ay-bar in **System Settings → Notifications**.
- **Quiet after a start**: the first read after ay-bar starts is where changes start from. What is already low then is on the popover and not told.

## See also

[design.md](design.md) · [Quota alerts](../quota-alerts/README.md) · [Webhooks](../webhooks/README.md)
