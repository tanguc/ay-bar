---
description: The Models tab shows what each model does right now and what it used today, over 7 or 30 days, by day, hour and minute, with a hint on which model has room. Use when a model, a price or the live numbers are missing or look off.
---

# Models

The popover's **Models** tab answers two questions: what is running now, and where did the tokens go. On **All** it shows every account together; on a provider's tab, that provider's.

## Live

| Section | Shows | Read from |
|---|---|---|
| **Right now** | Requests and tokens a minute for each model over the last 5 minutes, its share of the tokens, and the accounts it ran on. A model you used today stays listed as *Idle*, and says when its own limit is empty | ay-gateway's stream, and the end of the other tools' logs |
| **Which model to use now** | One account and model for a hard problem, everyday coding and quick edits, and what to avoid | the limits already on the Quotas tab |
| **Live sessions by model** | Each Claude Code session, its folder and the model that answered last. *Live sessions* while no model is known | the [session hooks](../../activity/session-hooks/README.md) and the session's transcript |

*Right now* moves a moment after a request ends, and only while the popover is open. Tools with their own logs are read every 5 seconds; a round reads the lines added since the last one.

## Stats

Pick **Today**, **7 days** or **30 days**, then **Tokens**, **Cost** or **Cache**. Hover a bar for its numbers. Click a day for its hours, an hour for its minutes, and **Back** to return.

The largest model of the range has the theme's first color, the next one the second, and it keeps that color in the range's days and hours. Every bar is stacked in the table's order, the largest at the bottom.

The table has each model's share, tokens, cost and cost per request for what the chart shows. **What this tells you** adds a sentence when the numbers support one:

- one model costs at least 1.5 times as much per request as your most used one (both with 20 requests or more)
- a model handles 10% or more of the requests for a third of that share of the cost, or less
- an account's week is low, and one model used at least half of that account's tokens
- reading from the prompt cache saved $1 or more

The **Last year**, **Model mix** and **Projects** cards sit at the bottom once you turn them on ([insights](../insights/README.md)).

With more than five models, lists show the four largest and add up the rest as **Other**. **Show all models** lists every one, **Show fewer** goes back.

## Which model to use now

It's a fixed rule on your limits, not a judgement of the models:

1. A hard problem tries Mythos, then Fable, then Opus. Everyday coding tries Opus, then Sonnet. Quick edits try Haiku, then Sonnet.
2. An account counts when it used the model in the last 30 days or reports a limit for it.
3. Its room is the tightest of its 5-hour limit, its week and the model's own limit. At the critical level it's out.
4. An account that lasts until its reset comes before one that doesn't. After that, the one with more left.

*1/20 of Opus cost* compares what your own requests cost over the last 30 days.

## Gotchas

- **Tokens include the cache.** Most of a coding session's tokens are cache reads, so totals are higher than input plus output.
- **Cost is an estimate** at list prices, not your bill ([how it's worked out](../daily-usage/README.md#how-the-numbers-are-worked-out)).
- **No request count**: the log doesn't say when one request ends, so the request numbers and the cost per request are left out.
- **Right now says the log can't be read live**: the tool keeps its usage in a database or behind a command. Stats still work.
- **No "Which model to use now"**: it covers Claude models only, and needs an account with limits.
- **Where the numbers come from** is written under the chart: *From ay-gateway*, *From the tools' own logs*, or both. Claude, Copilot, NanoGPT, OpenUncensored and Venice come from ay-gateway.
- **An older day has no hours, an older hour no minutes**: the gateway keeps hours for 8 days and minutes for 3 hours. After a restart it has no minutes from before.
- **Dimmed numbers** are the last ones ay-bar got. The line below says why, also when only the hours or minutes on show couldn't be read again ([what to do](../daily-usage/README.md#usage-from-the-gateway)).
- **A `-` for a cost** means ay-gateway knows no price for the model. The line under the chart says how many requests the total leaves out.
- **Other apps** such as Claude Desktop show in Live under their own name and aren't added to Stats.

## See also

[Daily usage](../daily-usage/README.md) · [insights](../insights/README.md) · [data sources](../../../data-sources.md)
