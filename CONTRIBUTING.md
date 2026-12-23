# Contributing

Thanks for helping. This page covers building, testing and getting a PR merged.

## Build & test

Needs macOS 15+, Xcode with Swift 6.2+, and [Tuist](https://tuist.io) 4.209 or later (`brew install tuist`, or `brew upgrade tuist` for an older one).

```bash
git clone https://github.com/tanguc/ay-bar.git && cd ay-bar
tuist install                  # resolve dependencies
tuist generate                 # generate and open AyBar.xcworkspace; ⌘R runs the app
tuist test                     # all tests (DomainTests, InfrastructureTests, AppTests, AcceptanceTests)
tuist test DomainTests         # one target
tuist build AyBar -C Release
```

- `tuist test` caches results and skips targets it thinks are unchanged. To force a real run: `xcodebuild test -workspace AyBar.xcworkspace -scheme AyBar -destination 'platform=macOS,arch=arm64'`.
- Coverage: `tuist test --result-bundle-path TestResults.xcresult -- -enableCodeCoverage YES`.
- Tests use Swift Testing on the Debug configuration. The app's own tests run inside a copy of ay-bar that starts nothing (no menu bar item, no keychain, no network), and the others use temporary folders, so a run doesn't touch `~/.aybar`, `~/.config/aybar` or `~/.claude`. One test writes a throwaway item named `com.tanguc.aybar.tests.<uuid>` to your login keychain and deletes it again.
- If `xcode-select` points at the Command Line Tools, run `export DEVELOPER_DIR=/Applications/Xcode.app/Contents/Developer` first.
- One scheme at a time (Domain, Infrastructure, AppTests, AcceptanceTests, or a module such as Providers): the `xcodebuild test` command above with `-scheme Providers`.
- A Debug build has its own bundle id (`com.tanguc.aybar.debug`) and can run beside the installed app.
- SwiftUI previews work in Xcode (`⌘⌥↩`); the project sets `ENABLE_DEBUG_DYLIB` for them.
- "No such module" errors from SourceKit in your editor are expected; modules resolve when Tuist builds.
- The modules are also a Swift package, `AyBarKit`, in the root `Package.swift`: `swift test` runs their tests without Tuist. It builds SwiftTerm's Metal shader, so it needs Xcode's Metal Toolchain once (`xcodebuild -downloadComponent MetalToolchain`).

## How code is organised

Every built-in provider is a JSON definition in `Modules/Providers/Resources/Providers/`, run by one generic `Provider` and `DataSource` (`Modules/`), and watched by `QuotaMonitor` (`Modules/Monitoring`), the single source of truth. Around them: `Sources/Domain` (the menu bar's readouts, sessions, Notify!), `Sources/Infrastructure` (storage, notifications, hooks) and `Sources/App` (SwiftUI views that read the domain directly, no ViewModels). Inside each, and in `docs/features/`, a feature sits in the folder of its bounded context (`Activity/`, `Alerting/`, `Monitoring/` …). The design, in the order to read it: [docs/architecture/ARCHITECTURE.md](docs/architecture/ARCHITECTURE.md).

## Adding a provider

Ask your agent to "add a new provider for X" to load the `add-provider` skill (`.claude/skills/add-provider/`). It walks through captured fixtures → golden tests → the JSON definition (and a general engine rule when the definition can't say something) → registration. Read a similar provider's `docs/providers/<id>/design.md` first, and add `docs/providers/<id>/README.md` for the new one.

## Rules

- **Start from the problem.** An issue or PR says what someone was doing and what got in the way before it proposes a fix: a request for a solution hides the real need (the [XY problem](https://xyproblem.info)). The issue and PR templates ask in that order; the design follows the problem, in the [design docs](docs/architecture/ARCHITECTURE.md).
- **Test first.** Chicago-school TDD with Swift Testing and `@Mockable`: assert on resulting state, not on calls. Bugs get a failing test before the fix (`fix-bug` skill).
- Follow the layering and naming in [docs/architecture/ARCHITECTURE.md](docs/architecture/ARCHITECTURE.md).
- By opening a pull request you agree that your contribution is licensed under the [Apache License 2.0](LICENSE), like the rest of ay-bar.
- **One CHANGELOG line** under `## [Unreleased]` for anything a user would notice. It is shown in Sparkle's update dialog, so write the effect in the user's words, ≤300 characters, and end with an absolute issue or PR link. `Added` and `Changed` lines also link their doc (`→ [docs](…)`), and each kind of change has one heading, in the order `Removed` → `Changed` → `Fixed` → `Added`.

## Docs

Each fact has one home. Which file to touch for which change is in the [update rules](docs/documentation-design/README.md#update-rules). Check before pushing:

```bash
python3 scripts/gen-docs.py      # regenerate docs/README.md after changing a description
python3 scripts/check-docs.py --strict
```

## Releasing

Maintainers only: push a `vX.Y.Z` tag and GitHub Actions builds, signs, notarizes, publishes the release and updates the Sparkle appcast. Setup and secrets: [docs/release/RELEASE_SETUP.md](docs/release/RELEASE_SETUP.md).
