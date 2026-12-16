# AyBar

A macOS menu bar app that shows usage, quotas, reset times and cost for your AI subscriptions. It covers several providers and several accounts per provider, side by side.

## The AyStack
- [ay-gateway](https://github.com/tanguc/ay-gateway): one local endpoint for all your AI providers
- [AyBar](https://github.com/tanguc/aybar): menu bar usage and quotas across every account
- [ay-logbook](https://github.com/tanguc/ay-logbook): durable archive of every request and response
- [ay-bulkhead](https://github.com/tanguc/ay-bulkhead): keeps one set of accounts sealed off from another inside a gateway

## What it shows

Each provider gets a tab in the popover. A tab lists the provider's windows (5-hour session, weekly, monthly, credits or balance), how much is left in each, and when each one resets. Under the countdown, a forecast says whether the window lasts until its reset at the current pace.

Other parts of the app:

- **All providers**: the tightest quota of every provider on one page.
- **Menu bar**: up to three providers or accounts as a percentage and a reset countdown, or a status icon.
- **Daily usage**: today's tokens and cost next to yesterday's, a 30-day chart, and a weekly recap. Shown for providers whose usage can be read per request (see below).
- **Alerts**: a notification when a quota reaches warning, critical or depleted. Optional webhooks (Slack or a URL of yours).
- **Claude Code sessions**: hooks report sessions as they start, wait for you and finish. They show in the popover and in the MacBook notch.
- **Local API**: quotas over HTTP on `127.0.0.1` and as an MCP server, plus `~/.aybar/status.json` for scripts and Touch Bar tools.
- **Your own providers**: add an API provider from Settings, or write an extension (a manifest and a script) in `~/.aybar/extensions/`.
- **URL scheme**: `aybar://open`, `aybar://refresh`, `aybar://settings`.

## Providers

34 providers are built in. Each one is a JSON definition in [`Modules/Providers/Resources/Providers/`](Modules/Providers/Resources/Providers), and its setup is in [`docs/providers/`](docs/providers).

| Provider | What it shows | Reads from |
|---|---|---|
| Claude | 5-hour and weekly limits, per-model limits, extra usage, the plan's monthly API credit | `claude` CLI, OAuth usage API, ay-gateway |
| Codex | 5-hour and weekly limits, credits | `codex app-server`, API, `codex` CLI |
| Gemini | Code Assist quota per model | API, with the `gemini` CLI's login |
| Antigravity | Gemini and Claude pools, 5-hour and weekly | the local language server, cloud API |
| Z.ai | GLM Coding Plan 5-hour, weekly, monthly and MCP usage | API |
| Copilot | Monthly AI credits | GitHub billing API, Copilot API |
| AWS Bedrock | Today's spend and tokens per model, optional daily budget | CloudWatch |
| Amp | Free allowance and credit balance | `amp` CLI |
| Kimi | 5-hour and weekly limits | `kimi` CLI, API |
| Kiro | Monthly plan credits and bonus credits | `kiro-cli acp`, `kiro-cli` |
| Cursor | Included monthly usage, on-demand and team credits | API, with Cursor's local sign-in |
| MiniMax | Coding Plan requests per model | API |
| DeepSeek | Balance, paid and granted | API |
| OpenRouter | Credit balance | API |
| NanoGPT | Subscription input-token and image quotas, balance | API |
| OpenUncensored | Prepaid credit left, balance, pending usage | API |
| Vercel Gateway | AI Gateway credit balance | API |
| Alibaba | Coding Plan 5-hour, weekly and monthly quota | API, or a browser cookie |
| Mistral | Today's Mistral Vibe spend and tokens | Vibe session logs, web |
| OpenCode Go | 5-hour, weekly and monthly windows | API, opencode's local database |
| Oh My Pi | Every rate-limit window `omp` reports, per account | `omp` CLI |
| Grok | xAI credits per billing period, plan and prepaid balance | API |
| Command Code | 5-hour and weekly windows, credit balance | API |
| Cline | 5-hour, weekly and monthly plan limits | API |
| Warp | Monthly AI credits and add-on credits | API |
| Devin | Daily and weekly organization quota | web, with your browser sign-in |
| Windsurf | Daily and weekly quota, or message and flow-action allowances | Windsurf's local database |
| JetBrains AI | Monthly AI credits | the IDE's local files |
| OpenAI API | Organization spend over the last 30 days | API |
| Claude API credits | A Max, Ultra or Team plan's monthly API credit against spend | Admin API |
| Cloudflare AI | Workers AI neurons, Workers AI and AI Gateway tokens, overage, last invoice | API |
| Runcrate | Credit balance | API |
| UberLLM | Prepaid balance, less what running requests hold | API |
| Muse Code | Session and weekly allowances | `muse` CLI |

## How it reads data

AyBar has three kinds of source:

- **Provider APIs.** The key comes from the provider's own CLI login, an environment variable, a browser sign-in, or a key you save in the app.
- **Local CLIs and files.** Some providers are read through their CLI (for example `claude`, `codex app-server`, `kiro-cli acp`), run in a dedicated folder, `~/Library/Application Support/AyBar/Probe`. Others are read from files and databases the tools keep on disk: Codex and Oh My Pi session logs, Mistral Vibe logs, opencode's database, Windsurf's and JetBrains' local state.
- **ay-gateway.** Requests that go through the gateway are written one line each to its usage file, by default in `~/.local/share/llm-archive/usage/*.jsonl` (override with `LLM_ARCHIVE_USAGE`). Claude, Copilot, NanoGPT and OpenUncensored read their daily usage and cost there, per gateway account. A Claude login can also show its plan's monthly API credit from the gateway's `GET /v1/claude/credits` (address `http://127.0.0.1:8317` and key file `~/.config/aybar/gateway.json` by default).

A provider can have several sources. You pick one in Settings, and some fall back to the next when it fails.

## Several logins per provider

Claude and Codex can watch more than one login: a personal and a work account, or two workspaces under one email. Each login lives in its own folder (`CLAUDE_CONFIG_DIR` or `CODEX_HOME`). Add one from **Settings → Providers → Claude → Accounts**, either by signing in from the app or by choosing a folder that already holds a login.

DeepSeek and any API provider you add yourself take one API key per account.

Each account refreshes, pauses and raises alerts on its own. In the popover, a provider's accounts share one tab. Up to three accounts or providers can be pinned to the menu bar.

## Build from source

You need macOS 15 or later, Xcode with Swift 6.2 or later (built here with Xcode 27.2), and [Tuist](https://tuist.io) 4.209 or later.

```bash
brew install tuist
git clone git@github.com:tanguc/aybar.git
cd aybar
tuist install
tuist generate --no-open
xcodebuild build \
  -workspace AyBar.xcworkspace \
  -scheme AyBar \
  -configuration Release \
  -destination 'platform=macOS' \
  -derivedDataPath build/dd
```

The app is at `build/dd/Build/Products/Release/AyBar.app`, signed ad hoc. If `xcode-select` points at the Command Line Tools, prefix the Tuist and `xcodebuild` commands with `DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer`.

Run the tests:

```bash
xcodebuild test \
  -workspace AyBar.xcworkspace \
  -scheme AyBar \
  -destination 'platform=macOS' \
  -derivedDataPath build/dd
```

`swift test` doesn't work for the whole package (a SwiftTerm Metal shader fails to build), so use `xcodebuild`. Run `tuist generate` again after adding or renaming source files. More in [CONTRIBUTING.md](CONTRIBUTING.md).

## Configuration

| Path | Holds |
|---|---|
| `~/.aybar/settings.json` | Every setting, written by the app ([reference](docs/settings.md)) |
| `~/.aybar/credentials.json` | Keys you save in the app, mode 0600 |
| `~/.aybar/accounts/` | Folders of logins added from the app |
| `~/.aybar/providers/`, `~/.aybar/extensions/` | API providers you added, and extensions |
| `~/.aybar/usage-history/` | Cached daily usage |
| `~/.config/aybar/gateway.json` | The ay-gateway client key, at `$.api_key` |
| `~/.config/aybar/nanogpt.json` | The NanoGPT key, at `$.api_key` |
| `~/.config/aybar/openuncensored.json` | The OpenUncensored key, at `$.api_key` |
| `~/Library/Logs/AyBar/AyBar.log` | The log, rotated at 5 MB |

The bundle id is `com.tanguc.aybar`.

AyBar was called TosunBar. At its first launch it moves `~/.tosun-bar` to `~/.aybar` and `~/.config/tosun-bar` to `~/.config/aybar` when the new folder doesn't exist yet, and leaves a link at each old path for scripts that still read it. It never writes over a folder that's already there.

Troubleshooting is in [docs/troubleshooting.md](docs/troubleshooting.md), and every doc is listed in [docs/README.md](docs/README.md).

## Versioning

AyBar follows [Semantic Versioning](https://semver.org), starting at 0.1.0. The version is set in `Sources/App/Info.plist` (`CFBundleShortVersionString`, with the build number in `CFBundleVersion`). Changes are listed in [CHANGELOG.md](CHANGELOG.md).

## License

Apache License 2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
