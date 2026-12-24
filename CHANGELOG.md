# Changelog

All notable changes to ay-bar (called TosunBar until 0.1.0, then AyBar until 0.4.1) are recorded here.

The format follows [Keep a Changelog](https://keepachangelog.com/en/1.1.0/). Versions follow [Semantic Versioning](https://semver.org/spec/v2.0.0.html), starting at 0.1.0.

## [Unreleased]

### Changed
- claude-mem has moved from Quotas to a tab of its own, Apps, which is there when claude-mem is installed and its switch is on. A dot on Apps tells you from every tab that something is wrong. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/alerting/claude-mem/README.md)

### Fixed
- After a start you see the numbers each account had last, dimmed and with their time, until the new ones arrive. Before, it stayed empty until ay-gateway answered. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/all-providers/README.md)
- One slow account no longer holds back today's usage and the weekly recap. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/all-providers/README.md)
- The refresh button turns while ay-bar reads, or says *Loading* with Reduce motion on, and accounts on All show empty blocks until their first numbers. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/all-providers/README.md)
- A busy ay-gateway gets 30 seconds, no longer 8, to say which accounts it has. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/all-providers/README.md)
- Codex without a sign-in says *Not signed in* and has a *Sign in* button, which opens its sign-in in Settings. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/providers/codex/README.md)
- In Models, Stats, the largest model has the brightest color and is at the bottom of every bar. A model keeps its color from days to hours, and the first bar of 30 days has a date. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/usage-history/models/README.md)
- With numbers in the menu bar, a low quota is amber as in the popover. Orange now means almost empty. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/quota/status-colors/README.md)
- Bars on All has pace marks in one quiet color, resets such as *2h 00m*, and *Running low* or *Almost empty* in place of words in capitals. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/all-providers/README.md)
- Rings on All shows the whole time until a reset, such as *2h 15m*, and no longer cuts it off. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/all-providers/README.md)
- An account without numbers says why in the words of its own page in Bars and Rings too, such as *Not signed in* for Codex, no longer *Not set up*. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/all-providers/README.md)

## [0.5.2] - 2026-12-24

### Fixed
- With Bars or Rings on All, the only account of a provider shows the name you gave it in ay-gateway, as on its own page. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/all-providers/README.md)
- An account without numbers says why in the same words on All and on its provider's page, also while ay-bar tries again. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/all-providers/README.md)
- After an update from 0.4.1, the menu bar keeps showing the 5-hour limit when you never chose an account. A new Mac still shows the tightest limit. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/settings.md)
- A provider you never set up says *Not set up* in Settings, Providers, as it does in the popover, no longer *Login broken* in red. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/settings.md)
- Tab goes through Settings in the order you see: the list of pages or providers is one stop, where the arrow keys choose, and a provider's details follow from top to bottom. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/settings.md)
- Tab in Settings scrolls to the switch, button or field it moves to, so you always see what Space changes. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/settings.md)
- The color fields in Settings, Appearance show the focus ring when you move to them with Tab. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/settings.md)
- Settings, Updates says how new versions arrive, and lists what changed in the version you have. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/settings.md)

## [0.5.1] - 2026-12-23

### Changed
- Settings has a sidebar with one page per subject and a search that finds every setting. Everything you set before is kept. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/settings.md)
- Providers has the list on the left and the accounts on the right. A new account is added in place. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/providers/multi-account/README.md)
- Moved in Settings: your own alert percentages and the pace warning to Notify, refresh to General, Notify! for iPhone to Webhooks and iPhone, native icons to Menu bar. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/settings.md)
- AyBar is now ay-bar everywhere you see it: the app is `ay-bar.app`. Settings, accounts and hooks stay, Launch at Login moves to the new app at its first launch, and a running AyBar is quit so only one copy runs. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/install.md#update-from-aybar)
- The local API's MCP server now says its name is `ay-bar`. A client you added as `aybar` keeps working. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/alerting/local-api/README.md)
- TosunBar is now AyBar: the app, its bundle id (`com.tanguc.aybar`), its URL scheme (`aybar://`), its folders (`~/.aybar`, `~/.config/aybar`, `~/Library/Logs/AyBar`) and the `AYBAR_*` variables. The app icon and logo are still the bull. → [docs](https://github.com/tanguc/ay-bar/blob/main/README.md#configuration)
- At its first launch AyBar moves `~/.tosun-bar` and `~/.config/tosun-bar` to the new folders and leaves a link at each old path. It never writes over a folder that's already there.
- For this release only, AyBar still opens `tosun-bar://` links, hands extensions their settings under the `TOSUN_BAR_*` names as well, replaces a Claude Code hook or shell block installed under the old name, and reads the gateway logins from `tosun-auth-watch` while `ay-watch` hasn't written its file yet.
- macOS sees a new app: allow its notifications and terminal automation again, and turn on launch at login again.
- Ay is the default theme for everyone who never picked one. A theme you chose stays. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/app/themes/README.md)
- A quota is low under 25% left and almost empty under 10%, no longer 50% and 20%. Change both in Settings, Notify. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/quota/status-colors/README.md)
- The popover has Quotas and Models. All lists every account under its provider; rings and bars stay as choices. Click an account for its detail. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/all-providers/README.md)
- Account emails are masked unless you turned that off. Accounts without a name show the part before the @. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/settings.md)
- ay-bar refreshes every 5 minutes unless you chose something else in Settings, General. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/app/menu-bar/README.md)
- Settings shows only the options that apply right now. The others keep their value, and the search still leads to them. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/settings.md)
- *Pause* is now *Pause updates*, in the right-click menu and the account's detail. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/providers/multi-account/README.md)
- The 30-day chart and the year's cards moved from under the quotas to Models, Stats. Their switches in Settings stay. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/usage-history/models/README.md)
- claude-mem is one line in Quotas now, and grows into a card when something is wrong. Click it for its page. It turns amber above 10% errors. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/alerting/claude-mem/README.md)
- Low and critical text is readable in the Light theme. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/app/themes/README.md)
- A read that times out or loses its connection is asked once more before the provider shows *Couldn't connect*. A write is never sent twice.

### Fixed
- Opening Settings with Command-comma puts the focus ring on the selected page only, no longer on every page in the sidebar. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/settings.md)
- Signing in with `ay login` is enough: ay-bar finds the Claude accounts ay-gateway holds and shows each one's limits, with nothing to set up. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/providers/claude/README.md#through-the-gateway)
- Claude Code 2.1.357's *Estimated cost* screen no longer ends in an error: ay-bar says how to sign in. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/providers/claude/README.md#gotchas)
- An account the gateway no longer has says *Signed out*, not *HTTP error: 404*. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/providers/claude/README.md#gotchas)
- Bars on the All page say in full when a limit resets, and *critical* everywhere, no longer *low* in one place. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/all-providers/README.md)
- While ay-gateway doesn't answer, accounts keep their last color, dimmed, and only the banner is red. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/troubleshooting.md)
- Opening ay-bar the first time shows your numbers at once. macOS asks about notifications when there is one to show. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/install.md#permissions)
- A provider that isn't set up says what it takes, Claude Code without a login says *Not signed in*, and an account whose login is gone says *Signed out*. None loads forever. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/troubleshooting.md)
- What is low already when ay-bar starts is no longer notified. After that an account gets one notification per event, under the short name the popover shows. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/alerting/status-alerts/README.md)
- Bars on the All page show every account, not only the healthiest. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/monitoring/all-providers/README.md)
- A refresh that comes too soon says when the next read is possible. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/providers/claude/README.md)
- Percentages or reset times you had in the menu bar stay after the update, as the Numbers style. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/app/menu-bar/README.md)
- Showing what is used, a limit that is full draws a full row of blocks in the menu bar, no longer a faint one. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/app/menu-bar/README.md)
- Account names in a light menu bar are dark while the app is in dark mode. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/app/menu-bar/README.md)
- Turning on *Last year* or *Model mix* no longer empties the days whose logs a tool has deleted since. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/usage-history/daily-usage/README.md)

### Added
- **Models tab, Live**: each model's requests and tokens a minute with its accounts, which model has room now, and the model of each Claude Code session. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/usage-history/models/README.md)
- **Models tab, Stats**: today, 7 or 30 days by model with cost and cost per request. Click a day for its hours and an hour for its minutes. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/usage-history/models/README.md)
- **Ink, Graphite and Mono themes**, beside Ay. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/app/themes/README.md)
- **More notifications**: when a gateway login breaks or works again, and, if you ask for it, when a Claude Code session waits for you. Each has its switch in Settings, Notify. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/settings.md)
- **Logs, Updates and diagnostics in Settings**: read and filter ay-bar's log, see what changed in this version, and copy a report with emails masked. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/troubleshooting.md)
- **Claude through the gateway**: a Gateway mode reads each login's 5-hour and weekly limits from ay-gateway's `/v1/claude/usage` with the gateway's own login, so AyBar has no Claude token to renew. AyBar's own login is the fallback when the gateway can't answer. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/providers/claude/README.md#through-the-gateway)
- **OpenUncensored**: the prepaid credit left in dollars, with the balance and the usage not yet charged, read from its credits API with a key from an environment variable, a key file or the Keychain. Off until turned on. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/providers/openuncensored/README.md)
- **Gateway accounts**: Add Account, in Settings, Gateway and the dropdown, signs an account in to ay-gateway through the gateway's own OAuth login, no terminal, then shows *Signed in as <email>*. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/settings/gateway-accounts/README.md)
- **Gateway plugins**: Settings, Gateway lists ay-gateway's plugins (archive, account-scope, tellme and the rest) with an on/off switch each, using the gateway's management key. A plugin the gateway requires cannot be switched off. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/settings/gateway-plugins/README.md)
- **Gateway logins**: a red dot in the menu bar and a red card at the top of the dropdown when an ay-gateway login is broken, with the reason and the command that fixes it, read from the login watcher's status file. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/alerting/gateway-logins/README.md)
- **claude-mem**: a dropdown card with claude-mem's model usage, queue, Chroma link and latencies, and its share of the gateway's requests, turning amber or red when the worker drifts, read from its local worker once a minute. It shows only when `~/.claude-mem/settings.json` exists, there is a switch in Settings, General, and with the switch off the worker is not read. Without claude-mem, AyBar looks for the file every ten minutes and contacts nothing. → [docs](https://github.com/tanguc/ay-bar/blob/main/docs/features/alerting/claude-mem/README.md)

## [0.1.0] - 2026-12-05

First release of TosunBar, a macOS menu bar app for AI subscription usage and quotas.

### Added
- **33 built-in providers**: Claude, Codex, Gemini, Antigravity, Z.ai, Copilot, AWS Bedrock, Amp, Kimi, Kiro, Cursor, MiniMax, DeepSeek, OpenRouter, NanoGPT, Vercel Gateway, Alibaba, Mistral, OpenCode Go, Oh My Pi, Grok, Command Code, Cline, Warp, Devin, Windsurf, JetBrains AI, OpenAI API, Claude API credits, Cloudflare AI, Runcrate, UberLLM and Muse Code.
- **Quotas and resets**: each provider's windows (session, weekly, monthly, credits or balance) with the time left until they reset, and a forecast of whether a window lasts at its current pace.
- **Several logins per provider**: Claude and Codex can watch more than one login, each in its own folder, signed in from the app or picked from disk. DeepSeek and any API provider you add yourself hold one key per account. Each account refreshes, pauses and alerts on its own.
- **Data sources**: provider APIs, the provider's own CLI (run in a dedicated folder), local files and databases the tools write, and the usage file written for requests that go through tosun-gateway.
- **tosun-gateway**: a Claude login can show its plan's monthly API credit, read from the gateway's `/v1/claude/credits`. Claude, Copilot and NanoGPT can show daily usage and cost from the gateway's usage file, per gateway account.
- **Daily usage**: today's tokens and cost next to yesterday's, a 30-day chart, and a weekly recap.
- **All providers page**: the tightest quota of every provider on one page.
- **Menu bar**: up to three providers or accounts as a percentage and a reset countdown, or a status icon.
- **Alerts**: notifications at warning, critical and depleted levels, webhooks (Slack or your own URL), Claude Code session notifications through hooks, and status in the MacBook notch and Touch Bar.
- **Local API**: quotas over HTTP on localhost and as an MCP server, and `~/.tosun-bar/status.json` for scripts.
- **Your own providers**: add an API provider from Settings, or write an extension with a manifest and a script in `~/.tosun-bar/extensions/`.
- **Themes**: Dark, Light, CLI, or your terminal's `.itermcolors`.
- **Settings in files**: `~/.tosun-bar/settings.json` for settings, `~/.tosun-bar/credentials.json` (mode 0600) for keys you save in the app.
