import SwiftUI
import Domain

/// The popover's Claude Code section: a row per session, the ones waiting for
/// the person first. Done sessions are folded by repo and fill the rows left;
/// the rest wait behind a button (docs/features/activity/session-hooks/design.md).
///
/// A row whose session said where it runs is a button: clicking it, or
/// pressing its number (1–9, 0 for the tenth), brings its terminal forward.
struct SessionsCardView: View {
    let sessionMonitor: SessionMonitor
    let focus: SessionFocus
    /// Closes the popover once a session's terminal is on its way forward.
    var onBroughtForward: (() -> Void)?

    /// How many rows show before "N more".
    static let maxRows = 5

    @Environment(\.appTheme) private var theme
    private var card = SessionsCardState.shared

    init(sessionMonitor: SessionMonitor, focus: SessionFocus, onBroughtForward: (() -> Void)? = nil) {
        self.sessionMonitor = sessionMonitor
        self.focus = focus
        self.onBroughtForward = onBroughtForward
    }

    var body: some View {
        // Durations count minutes, so the clock is read four times in one.
        WindowFrameTicker(interval: 15) { date in
            section(now: date)
        }
    }

    private func section(now: Date) -> some View {
        let inPlay = sessionMonitor.sessionsInPlay
        let done = sessionMonitor.doneByRepo
        let shownInPlay = card.showsDone ? inPlay : Array(inPlay.prefix(Self.maxRows))
        let shownDone = card.showsDone ? done : Array(done.prefix(Self.maxRows - shownInPlay.count))
        let hidden = inPlay.count + done.count - shownInPlay.count - shownDone.count
        let targets = targets(shownInPlay, shownDone)

        return AySection(title: "Claude Code sessions", note: note) {
            VStack(alignment: .leading, spacing: 6) {
                ForEach(shownInPlay) { session in
                    pickable(row(session, now: now), target: .session(session), in: targets)
                }
                ForEach(shownDone) { repo in
                    pickable(row(repo, now: now), target: .repo(repo), in: targets)
                }
                if hidden > 0 || card.showsDone, inPlay.count + done.count > Self.maxRows {
                    AyButton(card.showsDone ? "Show fewer" : "\(hidden) more", kind: .plain, height: 20) {
                        card.showsDone.toggle()
                    }
                }
            }
        }
        .background(digitShortcuts(targets))
    }

    private var note: String {
        let tally = sessionMonitor.tally
        let live = tally.needsYou + tally.working
        return live > 0 ? "\(live) live" : "\(tally.done) finished"
    }

    // MARK: - Bringing a session forward

    /// A row the person can bring forward, in the order the card draws them.
    private enum Target: Identifiable {
        case session(ClaudeSession)
        case repo(DoneRepo)

        var id: String {
            switch self {
            case .session(let session): "session:\(session.id)"
            case .repo(let repo): "repo:\(repo.id)"
            }
        }
    }

    /// The rows drawn that can be brought forward, top to bottom: their place
    /// is their number.
    private func targets(_ inPlay: [ClaudeSession], _ done: [DoneRepo]) -> [Target] {
        inPlay.filter(\.canBringForward).map(Target.session) + done.filter(\.canBringForward).map(Target.repo)
    }

    private func bringForward(_ target: Target) {
        switch target {
        case .session(let session): focus.bringForward(session)
        case .repo(let repo): focus.bringForward(repo)
        }
        onBroughtForward?()
    }

    /// The key that picks the target at `index`: 1–9, then 0 for the tenth.
    private static func key(at index: Int) -> String? {
        index < 10 ? String((index + 1) % 10) : nil
    }

    /// Plain digits pick a row; ⌘ digits stay the provider pills (MenuContentView).
    private func digitShortcuts(_ targets: [Target]) -> some View {
        ZStack {
            ForEach(Array(targets.prefix(10).enumerated()), id: \.element.id) { index, target in
                if let key = Self.key(at: index) {
                    Button("Bring session \(key) forward") { bringForward(target) }
                        .keyboardShortcut(KeyEquivalent(Character(key)), modifiers: [])
                }
            }
        }
        .ayButtonStyle()
        .opacity(0)
        .frame(width: 0, height: 0)
        .accessibilityHidden(true)
    }

    /// `row`, as a button that brings `target` forward when it can be.
    @ViewBuilder
    private func pickable(_ row: some View, target: Target, in targets: [Target]) -> some View {
        if let index = targets.firstIndex(where: { $0.id == target.id }) {
            Button { bringForward(target) } label: { row.contentShape(.rect) }
                .ayButtonStyle()
                .help("Bring its terminal forward" + (Self.key(at: index).map { " (\($0))" } ?? ""))
        } else {
            row
        }
    }

    // MARK: - Rows

    private func row(_ session: ClaudeSession, now: Date) -> some View {
        line(tag: Self.word(for: session.phase), phase: session.phase, path: Self.short(session.cwd), title: session.title,
             extra: [session.backgroundWorkText,
                     session.activeSubagentCount > 0 ? "\(session.activeSubagentCount) agents" : nil,
                     session.completedTaskCount > 0 ? "\(session.completedTaskCount) tasks done" : nil],
             time: Self.length(now.timeIntervalSince(session.startedAt)))
    }

    private func row(_ repo: DoneRepo, now: Date) -> some View {
        line(tag: Self.word(for: .stopped), phase: .stopped, path: repo.folder.map { Self.short($0) } ?? repo.repoName,
             title: repo.title, extra: [repo.count > 1 ? "\(repo.count) sessions" : nil],
             time: Self.ago(repo.lastFinishedAt, now: now))
    }

    private func line(tag: String, phase: ClaudeSession.Phase, path: String, title: String?, extra: [String?], time: String) -> some View {
        let details = ([title] + extra).compactMap { $0 }
        return HStack(alignment: .top, spacing: 8) {
            AyTag(text: tag, fill: fill(phase), words: words(phase), width: textSize.scaled(104))
            VStack(alignment: .leading, spacing: 1) {
                Text(path).ayNumber(11).foregroundStyle(theme.textPrimary).lineLimit(1).truncationMode(.head)
                    .frame(minHeight: 20)
                if !details.isEmpty {
                    Text(details.joined(separator: ", ")).ayFont(10.5).foregroundStyle(theme.textTertiary).lineLimit(1)
                }
            }
            Spacer(minLength: 0)
            Text(time).ayNumber(11).foregroundStyle(theme.textTertiary).fixedSize().frame(minHeight: 20)
        }
        .accessibilityElement(children: .combine)
    }

    @Environment(\.popoverTextSize) private var textSize

    private func fill(_ phase: ClaudeSession.Phase) -> Color {
        switch phase {
        case .awaitingInput: theme.statusColor(for: .warning)
        case .active, .subagentsWorking, .inBackground: theme.selectedFill
        case .stopped, .ended: theme.raised
        }
    }

    private func words(_ phase: ClaudeSession.Phase) -> Color {
        switch phase {
        // white, the default, is hard to read on a warning colour
        case .awaitingInput: theme.textOnStatus == .white ? .black.opacity(0.85) : theme.textOnStatus
        case .active, .subagentsWorking, .inBackground: theme.textOnSelected
        case .stopped, .ended: theme.textSecondary
        }
    }

    static func word(for phase: ClaudeSession.Phase) -> String {
        switch phase {
        case .awaitingInput: "Waiting for you"
        case .active: "Running"
        case .subagentsWorking: "Agents running"
        case .inBackground: "In background"
        case .stopped, .ended: "Finished"
        }
    }

    /// "~/code/aybar"
    static func short(_ path: String, home: String = FileManager.default.homeDirectoryForCurrentUser.path) -> String {
        guard path == home || path.hasPrefix(home + "/") else { return path }
        return "~" + path.dropFirst(home.count)
    }

    /// "3m", "1h 12m"
    static func length(_ seconds: TimeInterval) -> String {
        let minutes = max(0, Int(seconds)) / 60
        return minutes < 60 ? "\(minutes)m" : "\(minutes / 60)h \(minutes % 60)m"
    }

    /// *just now*, *21m ago*, *2h 32m ago*.
    static func ago(_ date: Date, now: Date) -> String {
        let minutes = max(0, Int(now.timeIntervalSince(date))) / 60
        switch minutes {
        case 0: return "just now"
        case ..<60: return "\(minutes)m ago"
        default: return minutes % 60 == 0 ? "\(minutes / 60)h ago" : "\(minutes / 60)h \(minutes % 60)m ago"
        }
    }
}

/// Whether the section shows every session. Kept while
/// ay-bar runs, so closing and reopening the popover leaves it as it was;
/// closed at launch, and never a setting.
@MainActor
@Observable
final class SessionsCardState {
    static let shared = SessionsCardState()
    var showsDone = false
}
