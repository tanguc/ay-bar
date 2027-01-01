---
description: What an account's card in the popover says, the same for every provider - its plan, limits, week, today, state and how old the numbers are. Use when a card shows a badge or a warning you don't know.
---

# Account cards

Every provider's page has one card per account, made of the same parts. A provider that lacks something, such as a plan or a weekly limit, leaves that part out.

| Part | What it says |
|---|---|
| Name line | A dot for how it is, the name, the plan, and a badge: *In use*, *Limit reached*, *Signed out*, *Plan ended* or *Needs verification* |
| Limits | What is left or used, whether it lasts, and when it resets |
| Week and today | When the weekly window began, and what the account used today |
| Instead of limits | Why there are none, with the one thing to do about it |

## Week and today

- **The week** begins one window length before the weekly limit resets. Without a weekly limit, or without its reset time, the line leaves it out.
- **Today** is what ay-gateway counted for this account, or the tool's own log. It is missing when ay-bar's gateway key sees only its own requests, see [daily usage](../../usage-history/daily-usage/README.md#usage-from-the-gateway).

## Limit reached

The badge appears when the 5-hour or the weekly limit is used up, because then the whole account stops. A used-up limit of one model doesn't count, and neither does a limit that bought credits still cover.

## Old numbers

*Updated 14:02* at the bottom becomes *Not updated since 14:02*, with a warning sign, once the numbers are older than two refreshes. When only some accounts are that old, it says from when the oldest numbers are, and the card of such an account says it too. On battery ay-bar waits longer between refreshes, and the warning waits with it. With background refresh off there is no warning.
