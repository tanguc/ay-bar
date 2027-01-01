# Changelog

All notable changes to ay-bar (called TosunBar until 0.1.0, then AyBar until 0.4.1) are recorded here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versions follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html), starting at 0.1.0.

## [Unreleased]

### Removed
- ay-bar's own price list and the reading of ay-logbook's usage files, with `LLM_ARCHIVE_USAGE`. To keep the days from before, add the files to the gateway once: `ay-gateway usage import --fill-cost FILES`. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/usage-history/daily-usage/README.md#usage-from-the-gateway)

### Changed
- *Updated 14:02* turns into a warning, *Not updated since 14:02*, when two refreshes brought nothing new. So does the card of a single account. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/account-cards/README.md)
- **Update ay-gateway to 0.9 or newer first**: Claude, Copilot, NanoGPT and OpenUncensored now show the usage and costs it counted. With an older one they show no usage, and ay-bar says so. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/usage-history/daily-usage/README.md#usage-from-the-gateway)
- **Give ay-bar's gateway key usage access `all`** to see every account's usage: `ay-gateway usage access NAME all`, where NAME is the key's name in the gateway. Without it ay-bar sees only what that key itself used, and says so. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/usage-history/daily-usage/README.md#usage-from-the-gateway)
- A total over several accounts is added up by ay-gateway, and Models says whether its numbers come from the gateway, the tools' own logs or both. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/usage-history/models/README.md)
- Copilot, NanoGPT and OpenUncensored with a gateway address of their own need a key file of their own too, set on the provider's page in Settings. A key is only sent to the address it was set for. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/usage-history/daily-usage/README.md#usage-from-the-gateway)
- A provider whose usage can't be read is named on the recap, which shows the others. A webhook gets the weekly recap only once every provider is in it; until then Settings says which one it waits for. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/usage-history/recap/README.md#how-the-numbers-are-worked-out)
- claude-mem's share of the gateway's requests comes from ay-gateway, and needs usage access `all` too. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/alerting/claude-mem/README.md)

### Fixed
- *Back office* opens the gateway's own web address when ay-bar reaches the gateway through a tunnel, so you are still signed in there.
- Codex's daily usage leaves out requests that went to a model provider other than OpenAI, so those ay-gateway counts aren't counted twice. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/providers/codex/README.md#daily-usage)
- With the popover closed, no usage log is read any more, except once a week for a recap that a webhook wants. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/alerting/recap-alerts/README.md)
- Opening the popover, and new numbers in it, take less work: only the part that changed is drawn again. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/usage-history/daily-usage/README.md)
- The settings file is parsed again only after it changed; an edit by hand still counts at once. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/settings.md)
- After a relaunch the popover opens on the provider whose account you last picked, no longer on the first one. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/app/menu-bar/README.md#last-viewed)
- A Claude account that is turned off in ay-gateway says *Turned off* with its last numbers, no longer *Signed out*. *Turn on* switches it on in the gateway. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/providers/claude/README.md#an-account-that-is-turned-off)
- *Sign in again* on a gateway account opens that account's sign-in page at once, without a list of providers, and says so when you signed in as somebody else. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/settings/gateway-accounts/README.md#signing-in-to-an-account-again)
- A Claude account that Anthropic refuses because its plan ended says *Plan ended* with the time of the next try, no longer its old numbers, and isn't called a broken gateway login. It needs an ay-gateway newer than 0.18.0. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/providers/claude/README.md#a-plan-that-ended)
- Signing in to a gateway account works in this Mac's browser also when ay-gateway runs on another machine or behind an SSH tunnel. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/settings/gateway-accounts/README.md#a-gateway-on-another-machine)

### Added
- **Antigravity through ay-gateway**: every account the gateway holds, with its plan and limits, and no login on this Mac. The card says so when Google wants you to verify the account, and *Limits not reported* when the gateway doesn't tell them. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/providers/antigravity/README.md)
- An account's card says when its week began and what it used today. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/account-cards/README.md)
- *Limit reached* beside an account whose 5-hour or weekly limit is used up. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/account-cards/README.md)
- **Back office** beside *Dashboard* (was *Open dashboard*) opens the page of your ay-gateway for keys, accounts and limits (⌘B). Only shown when an account reads through a gateway. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/settings/gateway-accounts/README.md)
- **Venice**: the prepaid credit left in dollars, and what ay-gateway counted for it. Off until you turn it on. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/providers/venice/README.md)
- Today's numbers and Right now in Models move a moment after a request ends, over one connection that is open only while they are on screen. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/usage-history/daily-usage/README.md#usage-from-the-gateway)
- When ay-gateway doesn't answer, refuses the key or is too old, the last numbers stay, dimmed, with their time and the reason. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/usage-history/daily-usage/README.md#usage-from-the-gateway)
- A cost without a known price is a dash instead of `$0.00`, and Today and Models say how many requests a total leaves out. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/usage-history/daily-usage/README.md#how-the-numbers-are-worked-out)
- A login used through two gateways can name the other one in its settings, with its own key file. Today, Stats and recap add up both, and name a gateway that doesn't answer. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/usage-history/daily-usage/README.md#a-login-used-through-two-gateways)
- *Last viewed* in Settings, Menu bar, Show: the menu bar shows the account you last opened in the popover. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/app/menu-bar/README.md#last-viewed)

---

## [0.6.2] - 2026-12-25

### Fixed
- Opening ay-bar after midnight no longer makes it quit when several accounts count their usage and some were last read the day before. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/all-providers/README.md)

---

## [0.6.1] - 2026-12-24

### Fixed
- Codex without a sign-in says *Not signed in* and has a *Sign in* button, which opens its sign-in in Settings. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/providers/codex/README.md)
- In Models, Stats, the largest model has the brightest color and is at the bottom of every bar. A model keeps its color from days to hours, and the first bar of 30 days has a date. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/usage-history/models/README.md)
- With numbers in the menu bar, a low quota is amber as in the popover. Orange now means almost empty. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/quota/status-colors/README.md)
- Bars on All has pace marks in one quiet color, resets such as *2h 00m*, and *Running low* or *Almost empty* in place of words in capitals. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/all-providers/README.md)
- Rings on All shows the whole time until a reset, such as *2h 15m*, and no longer cuts it off. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/all-providers/README.md)
- An account without numbers says why in the words of its own page in Bars and Rings too, such as *Not signed in* for Codex, no longer *Not set up*. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/all-providers/README.md)

---

## [0.6.0] - 2026-12-24

### Changed
- claude-mem has moved from Quotas to a tab of its own, Apps, which is there when claude-mem is installed and its switch is on. A dot on Apps tells you from every tab that something is wrong. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/alerting/claude-mem/README.md)

### Fixed
- After a start you see the numbers each account had last, dimmed and with their time, until the new ones arrive. Before, it stayed empty until ay-gateway answered. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/all-providers/README.md)
- One slow account no longer holds back today's usage and the weekly recap. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/all-providers/README.md)
- The refresh button turns while ay-bar reads, or says *Loading* with Reduce motion on, and accounts on All show empty blocks until their first numbers. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/all-providers/README.md)
- A busy ay-gateway gets 30 seconds, no longer 8, to say which accounts it has. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/all-providers/README.md)

## Older releases

[0.5](docs/changelog/0.5.md) · [0.1](docs/changelog/0.1.md)
