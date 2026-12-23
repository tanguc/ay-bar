# Where ay-bar gets its numbers

ay-bar has three kinds of source:

- **Provider APIs.** The key comes from the provider's own CLI login, an environment variable, a browser sign-in, or a key you save in the app.
- **Local CLIs and files.** Some providers are read through their CLI (for example `claude`, `codex app-server`, `kiro-cli acp`), run in a dedicated folder, `~/Library/Application Support/AyBar/Probe`. Others are read from files and databases the tools keep on disk: Codex and Oh My Pi session logs, Mistral Vibe logs, opencode's database, Windsurf's and JetBrains' local state.
- **ay-gateway.** With the [ay-logbook](https://github.com/tanguc/ay-logbook) plugin, requests that go through the gateway are written one line each to a usage file, by default in `~/.local/share/llm-archive/usage/*.jsonl` (override with `LLM_ARCHIVE_USAGE`). Claude, Copilot, NanoGPT and OpenUncensored read their daily usage and cost there, per gateway account. A Claude login can also show its plan's monthly API credit from the gateway's `GET /v1/claude/credits` (address `http://127.0.0.1:8317` and key file `~/.config/aybar/gateway.json` by default).

The [Models](features/usage-history/models/README.md) tab adds no source. It reads the same usage logs and the usage file, the limits already on show, and, for live sessions, the model named by the last answer in the session's transcript. *Right now* reads the end of those logs every 5 seconds while the popover is open.

A provider can have several sources. You pick one in Settings, and some fall back to the next when it fails.

Claude can also read its limits through the gateway, so ay-bar needs no login of its own. The AyStack installer writes the gateway's client key when it installs both. Otherwise put it in `~/.config/aybar/gateway.json`, a JSON file such as `{"api_key": "..."}`, and pick Gateway as the data source ([details](providers/claude/README.md#through-the-gateway)). If the gateway is down, the Claude card falls back to ay-bar's own login. The installer does not write this file.

## Optional servers and hooks

All off until you turn them on:

- Claude Code session hooks (Settings, Hooks): writes entries into `~/.claude/settings.json` and starts a server on `localhost:19847`.
- Local API and MCP server (Settings, Local API): listens on `127.0.0.1`, port 19848 or the next free one.
- In use (a shell setup sheet): adds a marked block to `~/.zshrc`, `~/.bash_profile` or a fish `conf.d` file so each CLI starts on the login you chose.
