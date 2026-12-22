# AyBar

A macOS menu bar app that shows usage, quotas, reset times and cost for your AI subscriptions. It covers several providers and several accounts per provider, side by side.

## AyStack

AyBar is one part of a small set of tools built around a local AI gateway:

- [ay-gateway](https://github.com/tanguc/ay-gateway): one local endpoint for all your AI providers. AyBar reads Claude limits and per-request usage through it.
- [ay-bulkhead](https://github.com/tanguc/ay-bulkhead): gateway plugin that keeps one set of accounts sealed off from another.
- [ay-logbook](https://github.com/tanguc/ay-logbook): gateway plugin and helpers that archive every request and response.
- [AyBar](https://github.com/tanguc/ay-bar) (this repo): menu bar usage and quotas across every account.
- `ay` CLI: starts Claude Code against the gateway with a named profile and manages the gateway's accounts. Not published yet, so no link.

AyBar works without the gateway. Most providers are read straight from their own APIs and CLIs; the gateway adds daily usage and cost for requests that go through it.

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
- **Gateway accounts**: sign an account in to ay-gateway from AyBar, no terminal needed. AyBar starts the gateway's own OAuth login, opens the page and waits for it, then shows who signed in. → [docs](docs/features/settings/gateway-accounts/README.md)
- **Gateway plugins**: switch ay-gateway's plugins (archive, account-scope and the rest) on and off from Settings, Gateway, with the gateway's management key. → [docs](docs/features/settings/gateway-plugins/README.md)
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

## Requirements

- macOS 15 or later (`MACOSX_DEPLOYMENT_TARGET` and `LSMinimumSystemVersion` are 15.0). Built and run here on macOS 26.7 with Apple silicon; Intel is not tested.
- Xcode with Swift 6.2 or later. Built here with Xcode 27.3 (Swift 6.3). The full Xcode app is needed, the Command Line Tools alone cannot build it.
- [Tuist](https://tuist.io) 4.209 or later (`brew install tuist`). The Xcode project is generated from `App/Project.swift` and `Workspace.swift`, and the generated files are not committed. Built here with Tuist 4.218.
- A network connection for the first build: `tuist install` fetches the Swift packages (about 35).
- About 8 GB of free disk (the package checkouts take 4 GB, a Release build 3 GB). A cold Release build took about 13 minutes here, including compiling the AWS SDK.

## Install on macOS

There are no release assets yet, so AyBar is built from source. The build is ad hoc signed, which needs no Apple developer account.

1. Clone and build:

   ```bash
   git clone git@github.com:tanguc/ay-bar.git
   cd ay-bar
   export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer   # skip if xcode-select -p already points at Xcode.app
   tuist install
   tuist generate --no-open
   xcodebuild build \
     -workspace AyBar.xcworkspace \
     -scheme AyBar \
     -configuration Release \
     -destination 'platform=macOS' \
     -derivedDataPath build/dd
   ```

   The app is `build/dd/Build/Products/Release/AyBar.app` (about 77 MB). `build/` is ignored by git. No `sudo` is needed at any step; `DEVELOPER_DIR` is the way to use Xcode when `xcode-select` points at the Command Line Tools and you would rather not change it.

2. Quit a running AyBar. Click the close (x) button at the bottom of the popover, press Command-Q with the popover open, or run:

   ```bash
   osascript -e 'tell application "AyBar" to quit'
   ```

3. Copy the app. Admin users can write to `/Applications`:

   ```bash
   ditto build/dd/Build/Products/Release/AyBar.app /Applications/AyBar.app
   ```

   If `/Applications` is not writable for your account (a standard, non-admin user), use your own Applications folder. macOS looks there too, and Launchpad and Spotlight list it:

   ```bash
   mkdir -p ~/Applications
   ditto build/dd/Build/Products/Release/AyBar.app ~/Applications/AyBar.app
   ```

   `ditto` replaces an older copy in place and keeps the signature intact. Do not copy over a copy that is running.

4. Open it: `open /Applications/AyBar.app` (or `~/Applications/AyBar.app`). AyBar has no Dock icon; look for it in the menu bar.

### Ad hoc signing, Gatekeeper and prompts

The build is signed with the ad hoc identity (`CODE_SIGN_IDENTITY` is `-`): the signature has no developer certificate and no team, only a hash of the app's contents.

- **Gatekeeper** only checks files that carry the quarantine flag, which a browser, AirDrop or Mail adds. A copy you built and copied with `ditto` has no flag and opens normally. If you carry the app to another Mac that way, macOS refuses it as from an unidentified developer: right-click it in Finder and choose **Open** once, or run `xattr -dr com.apple.quarantine /Applications/AyBar.app`.
- **Every rebuild is a new identity.** The hash changes with each build, so macOS may ask again for permissions you already granted (Notifications, Automation, Full Disk Access if you gave it) and treats the new copy as a different app for keychain access lists.
- **Keychain items cannot name an ad hoc app.** For that reason this fork keeps the secrets you type into AyBar in `~/.aybar/credentials.json` (mode 0600) instead of the Keychain. It still reads other tools' Keychain items (see [Permissions](#permissions-and-sudo)), which can ask for your password.

## Configure

AyBar needs no setup file: open the popover, pick a provider, and follow its card. Everything you change in **Settings** is saved for you.

| Path | Holds |
|---|---|
| `~/.aybar/settings.json` | Every setting, written by the app ([reference](docs/settings.md)). Quit AyBar before editing it by hand |
| `~/.aybar/credentials.json` | Keys you save in the app, mode 0600 |
| `~/.aybar/accounts/` | Folders of logins added from the app |
| `~/.aybar/providers/`, `~/.aybar/extensions/`, `~/.aybar/themes/` | API providers you added, extensions, imported themes |
| `~/.aybar/usage-history/`, `~/.aybar/in-use/` | Cached daily usage, and which login each CLI uses (see In use below) |
| `~/.aybar/status.json`, `~/.aybar/api-port` | Current quotas for scripts and Touch Bar tools; the port the local API listens on |
| `~/.config/aybar/gateway.json` | The ay-gateway client key, at `$.api_key` |
| `~/.config/aybar/nanogpt.json`, `openuncensored.json` | The NanoGPT and OpenUncensored keys, at `$.api_key` |
| `~/Library/Logs/AyBar/AyBar.log` | The log, rotated at 5 MB |
| `~/Library/Application Support/AyBar/Probe` | The working folder for provider CLIs |
| `~/Library/Preferences/com.tanguc.aybar.plist` | macOS preferences (window state, and a fallback credential store) |

The bundle id is `com.tanguc.aybar`. A Debug build uses `com.tanguc.aybar.debug`, so it never shares preferences or a running-app slot with the installed one.

**ay-gateway.** AyBar reads two things from the gateway, both optional:

- Usage. The gateway writes one line per request to a usage file, by default `~/.local/share/llm-archive/usage/*.jsonl` (override with the `LLM_ARCHIVE_USAGE` environment variable). Claude, Copilot, NanoGPT and OpenUncensored read daily usage and cost there.
- Claude limits and credit. AyBar calls the gateway on `http://127.0.0.1:8317` (change it in Settings, Providers, Claude) with the client key from `~/.config/aybar/gateway.json`, a JSON file such as `{"api_key": "..."}`. If the gateway is down, the Claude card falls back to AyBar's own login. Setup is in [docs/providers/claude](docs/providers/claude/README.md).

**Launch at login.** Settings, General, **Launch at Login**. It registers AyBar as a login item through macOS (`SMAppService`); macOS may show a "Background items added" notice. Turn it off from the same switch, or in System Settings, General, Login Items. A login item points at the path of the app you registered, so register it from the copy in `/Applications` or `~/Applications`.

**Optional features, all off until you turn them on:**

- Claude Code session hooks (Settings, Hooks): writes entries into `~/.claude/settings.json` and starts a server on `localhost:19847`.
- Local API and MCP server (Settings, Local API): listens on `127.0.0.1`, port 19848 or the next free one.
- In use (a shell setup sheet): adds a marked block to `~/.zshrc`, `~/.bash_profile` or a fish `conf.d` file so each CLI starts on the login you chose.

AyBar was called TosunBar. At its first launch it moves `~/.tosun-bar` to `~/.aybar` and `~/.config/tosun-bar` to `~/.config/aybar` when the new folder doesn't exist yet, and leaves a link at each old path for scripts that still read it. It never writes over a folder that's already there.

## Update

This build has no in-app updater (Sparkle is not compiled in, and the Updates pane says so). To update, rebuild and replace the app:

```bash
cd ay-bar
git pull
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer   # if needed, as above
tuist install
tuist generate --no-open
xcodebuild build -workspace AyBar.xcworkspace -scheme AyBar -configuration Release \
  -destination 'platform=macOS' -derivedDataPath build/dd
osascript -e 'tell application "AyBar" to quit'
ditto build/dd/Build/Products/Release/AyBar.app /Applications/AyBar.app
open /Applications/AyBar.app
```

Settings, accounts and keys stay where they are. Rebuilds are incremental after the first one. Run `tuist generate` again after files are added or renamed.

## Uninstall

AyBar writes outside its own folders only where listed here. Undo the optional ones first, from inside the app, while it still runs:

1. Settings, General: turn **Launch at Login** off. Settings, Hooks: turn the hooks off, which removes the entries from `~/.claude/settings.json`. In use: remove the shell lines from the setup sheet.
2. Quit AyBar and delete the app:

   ```bash
   osascript -e 'tell application "AyBar" to quit'
   rm -rf /Applications/AyBar.app ~/Applications/AyBar.app
   ```

3. Delete its data. This removes your settings, saved keys and cached history, and cannot be undone:

   ```bash
   rm -rf ~/.aybar ~/.config/aybar ~/Library/Logs/AyBar ~/Library/Application\ Support/AyBar
   rm -f ~/.claude/aybar-hook-port
   ```

   If you came from TosunBar, the old paths `~/.tosun-bar` and `~/.config/tosun-bar` are links to these folders; remove the links too if they are still there.

4. Delete the preferences domain:

   ```bash
   defaults delete com.tanguc.aybar
   defaults delete com.tanguc.aybar.debug   # only if you ever ran a Debug build
   ```

5. Keychain. AyBar creates no Keychain item in this fork: the keys you type are in the file from step 3. Items it only read, such as Claude Code's `Claude Code-credentials`, belong to those tools and stay. An older upstream build may have left items under the service `com.tanguc.aybar.credentials`; check with `security find-generic-password -s com.tanguc.aybar.credentials` (exit status 44 means none) and remove them with `security delete-generic-password -s com.tanguc.aybar.credentials`.

6. Claude Code hook, if the app is gone and the entries are still in `~/.claude/settings.json`. Hooks AyBar installs are commands containing `__aybar_hook` (`__tosun_bar_hook` for the pre-rename name). Remove them and keep your other hooks:

   ```bash
   cp ~/.claude/settings.json ~/.claude/settings.json.bak
   jq '
     def mine: [.hooks[]?.command] | any(test("__aybar_hook|__tosun_bar_hook"));
     if .hooks then
       .hooks |= (with_entries(.value |= map(select(mine | not))) | with_entries(select(.value | length > 0)))
       | if .hooks == {} then del(.hooks) else . end
     else . end' ~/.claude/settings.json.bak > ~/.claude/settings.json
   ```

7. Shell lines from In use: delete the block between `# >>> aybar in-use >>>` and `# <<< aybar in-use <<<` in `~/.zshrc` or `~/.bash_profile` (older ones say `tosun-bar`), and `~/.config/fish/conf.d/aybar-in-use.fish`.
8. Login item, if it is still listed in System Settings, General, Login Items: remove it there.
9. Permissions: System Settings, Privacy & Security lists AyBar under Notifications, Automation and Full Disk Access if you granted them. Remove the entries there.

## Permissions and sudo

AyBar never asks for `sudo` or an administrator password to install or run, and the instructions here use none. What macOS may ask for, and when:

| Prompt | When | Why |
|---|---|---|
| Notifications | First time the popover opens | Quota alerts and session notifications. Deny it and everything else still works |
| Keychain ("security wants to use ... in your keychain") | When a provider reads another tool's login | AyBar runs `/usr/bin/security` to read items such as `Claude Code-credentials`, `gh:github.com` or Antigravity's, and writes a renewed token back to the item it read it from. Choose Always Allow to stop the repeats; Deny leaves that provider on its other data sources |
| Keychain for a browser's "Safe Storage" | Only for providers set to read a browser cookie (Alibaba, Kimi API mode, Devin) | Decrypts the cookie of a Chromium browser. An API key avoids it |
| Full Disk Access | Same providers, with Safari | Safari's cookie file is protected. Needed only for the browser-cookie sources |
| Automation (Apple Events) | When you click a Claude Code session in the popover | Brings the iTerm2 tab or Ghostty terminal that runs the session to the front |
| Login Items notice | Turning on Launch at Login | macOS announces background items |
| Local network or firewall allow | Only if you turn on the Local API or hooks | The app listens on loopback ports 19847 and 19848. It can also accept connections on those ports from the firewall's point of view |

Network: the app makes HTTPS calls to each provider you enable, and to `127.0.0.1:8317` for the gateway. Notify! (off by default) talks to `push.getnotifyapp.com`, and webhooks go to the URL you gave. There is no analytics and no update check.

Files it reads in your home folder: provider tools' own folders (`~/.claude`, `~/.codex`, `~/.local/share/opencode`, Cursor, Windsurf and JetBrains state, Claude Desktop and others, per [provider docs](docs/providers)), and the gateway's usage files. Files it writes are listed under [Configure](#configure) and [Uninstall](#uninstall). It never writes inside another tool's folder except the renewed token in the Keychain item or file it read it from (`~/.claude/.credentials.json`, for instance), and the optional `~/.claude/settings.json` hooks.

## Troubleshooting

- **`xcode-select: error: tool 'xcodebuild' requires Xcode`**: the active developer directory is the Command Line Tools. Set `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` for the shell, as above.
- **Nothing appears after launching**: AyBar lives in the menu bar only. With a crowded menu bar the item can be hidden behind the notch or other items; `open aybar://open` opens the popover anyway.
- **A provider shows an error or an old number**: open Settings, Logs, Open Log File, or read `~/Library/Logs/AyBar/AyBar.log`. Messages and fixes are in [docs/troubleshooting.md](docs/troubleshooting.md).
- **Keychain asks for your password again and again**: each ad hoc rebuild looks like a new app. Choose Always Allow once per build, or re-sign the copy with a code-signing certificate of your own, which keeps the identity stable across builds: `codesign --force --deep --sign "<your identity>" --entitlements Sources/App/entitlements.plist /Applications/AyBar.app`.
- **Claude shows "Authentication required"**: sign in with `claude` once, or add the account in Settings, Providers, Claude, Accounts. With the gateway, check `~/.config/aybar/gateway.json` and that the gateway answers on `127.0.0.1:8317`.
- **A key you saved is not found after a rebuild**: keys are in `~/.aybar/credentials.json`, not in the app. Check that the file is still there and that you did not delete `~/.aybar`.
- **Local API port is busy**: it takes the next free port; read the real one from `~/.aybar/api-port`.
- **The build fails on a cold clone**: run `tuist install` again (it needs the network), then `tuist generate --no-open`. `swift test` stops at SwiftTerm's Metal shader until `xcodebuild -downloadComponent MetalToolchain` has been run; use `xcodebuild test` instead.
- **Other docs**: every doc is listed in [docs/README.md](docs/README.md).
- **Two copies run**: a Debug build uses a different bundle id and can run beside the installed app. Quit the one you do not want from its popover.

## Build and test

Tests use Swift Testing and run on the Debug configuration. The app's own tests run inside a copy of AyBar that starts nothing (no menu bar item, no keychain, no network), and the others use temporary folders, so a test run does not touch `~/.aybar`, `~/.config/aybar` or `~/.claude`. One test writes a throwaway item named `com.tanguc.aybar.tests.<uuid>` to your login keychain and deletes it again. Tests need no network and no signed-in accounts.

All of these pass on macOS 26.7, Apple silicon, Xcode 27.3 (about 4,200 tests, none skipped):

```bash
export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer   # if xcode-select points at the Command Line Tools
tuist install && tuist generate --no-open

# every target: modules, Domain, Infrastructure, App, Acceptance
xcodebuild test -workspace AyBar.xcworkspace -scheme AyBar \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath build/dd

# the same through Tuist (sets its own derived data unless you pass --derived-data-path)
tuist test --no-upload --no-selective-testing

# one scheme: Domain, Infrastructure, AppTests, AcceptanceTests, or a module
# (DataSources, AWSClients, Providers, Quotas, Diagnostics, Monitoring)
xcodebuild test -workspace AyBar.xcworkspace -scheme Providers \
  -destination 'platform=macOS,arch=arm64' -derivedDataPath build/dd
```

| Command | Result | Time |
|---|---|---|
| `xcodebuild test`, scheme `AyBar` | 4,234 tests in 10 runs, all passed | about 7 min from nothing built, under 3 min after |
| `tuist test --no-upload --no-selective-testing` | passed | 4 min, packages already built |
| `xcodebuild test`, scheme `Providers` | 1,293 tests passed | under 1 min once built |

`swift test` (the modules alone, from the root `Package.swift`) needs Xcode's Metal Toolchain to build SwiftTerm's shader. Install it once with `xcodebuild -downloadComponent MetalToolchain`, or use the commands above, which cover the same module tests and leave the shader out. Without the toolchain it stops with `CompileMetalFile ... Shaders.metal failed`.

`tuist test` skips targets it thinks are unchanged unless you pass `--no-selective-testing`. Run `tuist generate` again after adding or renaming source files. More in [CONTRIBUTING.md](CONTRIBUTING.md).

## Versioning

AyBar follows [Semantic Versioning](https://semver.org), starting at 0.1.0. The version is set in `Sources/App/Info.plist` (`CFBundleShortVersionString`, with the build number in `CFBundleVersion`). Changes are listed in [CHANGELOG.md](CHANGELOG.md).

## License

Apache License 2.0. See [LICENSE](LICENSE) and [NOTICE](NOTICE).
