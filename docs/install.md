# Install, permissions and removal

The [one-command installer](../README.md#quick-start) is the short way. This page covers installing the zip yourself, building from source, what macOS asks for, every file ay-bar keeps, and how to remove all of it.

## Install a release by hand

Needs macOS 15 or later, on Apple silicon or Intel (the app is universal; only Apple silicon is tested).

```bash
cd "$(mktemp -d)"
URL=https://github.com/tanguc/ay-bar/releases/latest/download
curl -fsSLO "$URL/checksums.txt"
FILE=$(awk '{print $2}' checksums.txt | grep '_darwin_universal.zip$')
curl -fsSLO "$URL/$FILE"
grep "$FILE" checksums.txt | shasum -a 256 -c -     # must say OK
ditto -x -k "$FILE" .
osascript -e 'tell application id "com.tanguc.aybar" to quit'     # if an older one is running
ditto ay-bar.app /Applications/ay-bar.app
open /Applications/ay-bar.app
```

If your account can't write to `/Applications`, use `~/Applications` (`mkdir -p ~/Applications` first). macOS finds apps there too.

### Update from AyBar

ay-bar.app is the new name of AyBar.app, with the same bundle id, so your settings, accounts and saved keys stay where they are. Put `ay-bar.app` next to it, open it once, then delete the old one:

```bash
rm -rf /Applications/AyBar.app ~/Applications/AyBar.app
```

At its first launch ay-bar quits a running AyBar, registers itself for Launch at Login if AyBar was, and rewrites the Claude Code hooks when they are on. If an old AyBar.app starts later, ay-bar quits it. macOS may ask again for permissions, as with any update.

## Build from source

### Requirements

- macOS 15 or later (`MACOSX_DEPLOYMENT_TARGET` and `LSMinimumSystemVersion` are 15.0). Built and run here on macOS 26.7 with Apple silicon; Intel is not tested.
- Xcode with Swift 6.2 or later. Built here with Xcode 27.3 (Swift 6.3). The full Xcode app is needed, the Command Line Tools alone cannot build it.
- [Tuist](https://tuist.io) 4.209 or later (`brew install tuist`). The Xcode project is generated from `App/Project.swift` and `Workspace.swift`, and the generated files are not committed. Built here with Tuist 4.218.
- A network connection for the first build: `tuist install` fetches the Swift packages (about 35).
- About 8 GB of free disk (the package checkouts take 4 GB, a Release build 3 GB). A cold Release build took about 13 minutes here, including compiling the AWS SDK.

### Steps

1. Clone and build:

   ```bash
   git clone https://github.com/tanguc/ay-bar.git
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

   The app is `build/dd/Build/Products/Release/ay-bar.app` (about 77 MB). `build/` is ignored by git. No `sudo` is needed at any step; `DEVELOPER_DIR` is the way to use Xcode when `xcode-select` points at the Command Line Tools and you would rather not change it.

2. Quit a running ay-bar. Click the close (x) button at the bottom of the popover, press Command-Q with the popover open, or run:

   ```bash
   osascript -e 'tell application id "com.tanguc.aybar" to quit'
   ```

3. Copy the app. Admin users can write to `/Applications`:

   ```bash
   ditto build/dd/Build/Products/Release/ay-bar.app /Applications/ay-bar.app
   ```

   If `/Applications` is not writable for your account (a standard, non-admin user), use your own Applications folder. macOS looks there too, and Launchpad and Spotlight list it:

   ```bash
   mkdir -p ~/Applications
   ditto build/dd/Build/Products/Release/ay-bar.app ~/Applications/ay-bar.app
   ```

   `ditto` replaces an older copy in place and keeps the signature intact. Do not copy over a copy that is running.

4. Open it: `open /Applications/ay-bar.app` (or `~/Applications/ay-bar.app`). ay-bar has no Dock icon; look for it in the menu bar.

If the build fails on a cold clone, run `tuist install` again (it needs the network), then `tuist generate --no-open`. `xcode-select: error: tool 'xcodebuild' requires Xcode` means the active developer directory is the Command Line Tools: set `DEVELOPER_DIR` as in step 1.

To update a source build, `git pull` and repeat the steps. Rebuilds are incremental. Tests are in [CONTRIBUTING.md](../CONTRIBUTING.md#build--test).

## Signing, Gatekeeper and prompts

The build is signed with the ad hoc identity (`CODE_SIGN_IDENTITY` is `-`): the signature has no developer certificate and no team, only a hash of the app's contents.

- **Gatekeeper** checks only files that carry the quarantine flag, which a browser, AirDrop or Mail adds. A copy you built, or downloaded with `curl` or the installer, has no flag and opens normally. A quarantined copy is stopped at its first launch ("Apple could not verify..."): click Done, open System Settings, Privacy & Security, scroll to Security, click **Open Anyway** next to ay-bar and confirm. Since macOS 15, Control-click and Open no longer skips this check. `xattr -dr com.apple.quarantine /Applications/ay-bar.app` does the same from a terminal.
- **Every version is a new identity.** The hash changes with each build and release, so macOS may ask again for permissions you already granted (Notifications, Automation, Full Disk Access if you gave it) and treats the new copy as a different app for keychain access lists.
- **Keychain items cannot name an ad hoc app.** For that reason this fork keeps the secrets you type into ay-bar in `~/.aybar/credentials.json` (mode 0600) instead of the Keychain. It still reads other tools' Keychain items (see [Permissions](#permissions)), which can ask for your password.

To keep one identity across versions, re-sign the installed copy with a code-signing certificate of your own: `codesign --force --deep --sign "<your identity>" --entitlements Sources/App/entitlements.plist /Applications/ay-bar.app`, from a source checkout.

## Files

| Path | Holds |
|---|---|
| `~/.aybar/settings.json` | Every setting, written by the app ([reference](settings.md)). Quit ay-bar before editing it by hand |
| `~/.aybar/credentials.json` | Keys you save in the app, mode 0600 |
| `~/.aybar/accounts/` | Folders of logins added from the app |
| `~/.aybar/providers/`, `~/.aybar/extensions/`, `~/.aybar/themes/` | API providers you added, extensions, imported themes |
| `~/.aybar/usage-history/`, `~/.aybar/in-use/` | Cached daily usage, and which login each CLI uses (see In use below) |
| `~/.aybar/last-numbers.json` | The limits each account last showed, with its email and plan, for the moment after a start. Mode 0600; safe to delete |
| `~/.aybar/status.json`, `~/.aybar/api-port` | Current quotas for scripts and Touch Bar tools; the port the local API listens on |
| `~/.config/aybar/gateway.json` | The ay-gateway client key, at `$.api_key` |
| `~/.config/aybar/nanogpt.json`, `openuncensored.json`, `venice.json` | The NanoGPT, OpenUncensored and Venice keys, at `$.api_key` |
| `~/Library/Logs/AyBar/AyBar.log` | The log, rotated at 5 MB |
| `~/Library/Application Support/AyBar/Probe` | The working folder for provider CLIs |
| `~/Library/Preferences/com.tanguc.aybar.plist` | macOS preferences (window state, and a fallback credential store) |

The bundle id is `com.tanguc.aybar`. A Debug build uses `com.tanguc.aybar.debug`, so it never shares preferences or a running-app slot with the installed one.

The app was called AyBar until 0.4.1. The bundle id and the paths above keep the old spelling, so nothing has to move.

It was TosunBar before that. At its first launch it moves `~/.tosun-bar` to `~/.aybar` and `~/.config/tosun-bar` to `~/.config/aybar` when the new folder doesn't exist yet, and leaves a link at each old path for scripts that still read it. It never writes over a folder that's already there.

## Launch at login

Settings, General, **Launch at Login**. It registers ay-bar as a login item through macOS (`SMAppService`); macOS may show a "Background items added" notice. Turn it off from the same switch, or in System Settings, General, Login Items. A login item points at the path of the app you registered, so register it from the copy in `/Applications` or `~/Applications`.

## Permissions

ay-bar never asks for `sudo` or an administrator password to install or run, and the instructions here use none. (The one-command installer can offer `sudo` to write to `/Applications` when your account may not, or it uses `~/Applications`.) What macOS may ask for, and when:

| Prompt | When | Why |
|---|---|---|
| Notifications | When ay-bar has its first notification to show | Quota alerts and session notifications. Deny it and everything else still works |
| Keychain ("security wants to use ... in your keychain") | When a provider reads another tool's login | ay-bar runs `/usr/bin/security` to read items such as `Claude Code-credentials`, `gh:github.com` or Antigravity's, and writes a renewed token back to the item it read it from. Choose Always Allow to stop the repeats; Deny leaves that provider on its other data sources |
| Keychain for a browser's "Safe Storage" | Only for providers set to read a browser cookie (Alibaba, Kimi API mode, Devin) | Decrypts the cookie of a Chromium browser. An API key avoids it |
| Full Disk Access | Same providers, with Safari | Safari's cookie file is protected. Needed only for the browser-cookie sources |
| Automation (Apple Events) | When you click a Claude Code session in the popover | Brings the iTerm2 tab or Ghostty terminal that runs the session to the front |
| Login Items notice | Turning on Launch at Login | macOS announces background items |
| Local network or firewall allow | Only if you turn on the Local API or hooks | The app listens on loopback ports 19847 and 19848. It can also accept connections on those ports from the firewall's point of view |

Network: the app makes HTTPS calls to each provider you enable, and to the gateway, `127.0.0.1:8317` unless you set another address. Notify! (off by default) talks to `push.getnotifyapp.com`, and webhooks go to the URL you gave. There is no analytics and no update check.

Files it reads in your home folder: provider tools' own folders (`~/.claude`, `~/.codex`, `~/.local/share/opencode`, Cursor, Windsurf and JetBrains state, Claude Desktop and others, per [provider docs](providers)). Files it writes are listed under [Files](#files) and [Remove everything](#remove-everything). It never writes inside another tool's folder except the renewed token in the Keychain item or file it read it from (`~/.claude/.credentials.json`, for instance), and the optional `~/.claude/settings.json` hooks.

## Remove everything

`uninstall` in the [README](../README.md#uninstall) removes the app. To remove the rest too:

ay-bar writes outside its own folders only where listed here. Undo the optional ones first, from inside the app, while it still runs:

1. Settings, General: turn **Launch at Login** off. Settings, Hooks: turn the hooks off, which removes the entries from `~/.claude/settings.json`. In use: remove the shell lines from the setup sheet.
2. Quit ay-bar and delete the app:

   ```bash
   osascript -e 'tell application id "com.tanguc.aybar" to quit'
   rm -rf /Applications/ay-bar.app ~/Applications/ay-bar.app
   rm -rf /Applications/AyBar.app ~/Applications/AyBar.app   # the old name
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

5. Keychain. ay-bar creates no Keychain item in this fork: the keys you type are in the file from step 3. Items it only read, such as Claude Code's `Claude Code-credentials`, belong to those tools and stay. An older upstream build may have left items under the service `com.tanguc.aybar.credentials`; check with `security find-generic-password -s com.tanguc.aybar.credentials` (exit status 44 means none) and remove them with `security delete-generic-password -s com.tanguc.aybar.credentials`.

6. Claude Code hook, if the app is gone and the entries are still in `~/.claude/settings.json`. Hooks ay-bar installs are commands containing `__aybar_hook` (`__tosun_bar_hook` for the pre-rename name). Remove them and keep your other hooks:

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
9. Permissions: System Settings, Privacy & Security lists ay-bar under Notifications, Automation and Full Disk Access if you granted them. Remove the entries there.
