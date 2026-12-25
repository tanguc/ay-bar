// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import SwiftUI
import Domain

/// *Stats*: what each model used over a range, a day or an hour.
struct ModelStatsPage: View {
    let accounts: [ModelsAccount]
    let settings: AppSettings
    /// "all Claude accounts" when the numbers add up several
    let everyone: String?

    @State private var stats = ModelStats()
    @Environment(\.isPopoverShown) private var isShown

    var body: some View {
        let histories = accounts.compactMap(\.history)
        let total = UsageTotal(histories)
        let month = total.month
        let notice = UsageNotice(total.gateway)
        VStack(spacing: 0) {
            if month.isEmpty {
                AySection(title: "Usage") {
                    ModelsNote(histories.isEmpty ? "Nothing counts usage for these accounts."
                                                 : notice?.text ?? "No usage in the last 30 days.")
                }
            } else {
                ModelStatsView(stats: stats, month: month, week: total.week, source: UsageWords.places(total.places), calendar: total.calendar,
                               showsChart: settings.isShown(.lastThirtyDays), low: low, everyone: everyone, shown: settings.shown,
                               note: notice?.text ?? detailGaps(total) ?? total.gateway?.otherZone.map(UsageWords.otherZone))
                    .opacity(notice?.isOld == true ? 0.55 : 1)
                    .task(id: DetailKey(accounts: accounts.map(\.id), usage: total.gateway.map { ObjectIdentifier($0) }, level: stats.level, used: month.stats.last?.spend)) {
                        await stats.read([{ _ in try await spans(total) }], calendar: total.calendar)
                    }
            }
            year(total.year)
        }
        .background { UsageRefresher(usage: total.gateway) }
        .task(id: YearKey(accounts: accounts.map(\.id), usage: total.gateway.map { ObjectIdentifier($0) }, wanted: settings.readsTheYear && isShown)) {
            guard settings.readsTheYear, isShown else { return }
            await UsageTotal(accounts.compactMap(\.history)).readYear()
        }
    }

    private struct DetailKey: Equatable {
        let accounts: [String]
        let usage: ObjectIdentifier?
        let level: ModelStats.Level
        let used: Spend?
    }

    private struct YearKey: Equatable {
        let accounts: [String]
        let usage: ObjectIdentifier?
        let wanted: Bool
    }

    /// One of several gateways may have no hours or minutes where the others do.
    private func detailGaps(_ total: UsageTotal) -> String? {
        stats.level == .days || stats.detail == nil ? nil : UsageWords.partial(total.gateway?.detailGaps ?? [])
    }

    /// The hours of the open day, or the minutes of the open hour.
    private func spans(_ total: UsageTotal) async throws -> [UsageSpan] {
        switch stats.level {
        case .days: []
        case .day(let day): try await total.hours(of: day)
        case .hour(let hour, _): try await total.minutes(of: hour)
        }
    }

    /// The account with the least of its week left, when that is low.
    private var low: ModelStatsView.LowAccount? {
        accounts.compactMap { account -> (ModelsAccount, UsageQuota)? in
            guard let week = account.login.snapshot?.quotas.first(where: { $0.quotaType == .weekly }),
                  week.status(at: settings.statusLevels) != .healthy else { return nil }
            return (account, week)
        }
        .min { $0.1.percentRemaining < $1.1.percentRemaining }
        .flatMap { account, _ in
            (stats.range == .week ? account.history?.lastSevenDays : account.history?.lastThirtyDays).map { ModelStatsView.LowAccount(name: account.name, days: $0) }
        }
    }

    /// The year's sections the person turned on in Settings.
    @ViewBuilder
    private func year(_ year: Days) -> some View {
        if settings.readsTheYear, !year.isEmpty {
            VStack(spacing: AySize.cardSpacing) {
                if settings.isShown(.lastYear) { UsageInsightsHeatmapView(days: year) }
                if settings.isShown(.modelMix), year.hasModels { ModelMixView(days: year) }
                if settings.isShown(.projectMix), !ByProject(of: year, in: year.defaultUnit).isEmpty { ProjectMixView(days: year) }
            }
            .padding(.horizontal, AySize.sectionPadding.width)
            .padding(.vertical, AySize.sectionPadding.height)
            .overlay(alignment: .top) { AyDivider() }
        }
    }
}

/// The Stats page from its numbers alone.
struct ModelStatsView: View {
    struct LowAccount {
        let name: String
        let days: Days
    }

    @Bindable var stats: ModelStats
    let month: Days
    /// The last seven days as asked for on their own. The month's are other
    /// days when the gateway keeps them in another time zone.
    var week: Days?
    let source: String
    var calendar: Calendar = .current
    var showsChart = true
    var low: LowAccount?
    var everyone: String?
    var shown: (String) -> String = { $0 }
    /// What there is to say about the numbers
    var note: String?

    @State private var hovered: Date?
    @State private var showsAll = false
    @Environment(\.appTheme) private var theme

    var body: some View {
        let every = ModelUsageLine.summed(self.bars.flatMap(\.lines))
        let rest = showsAll ? [] : ModelTop.rest(of: every) { $0.amount(in: stats.unit) }
        let bars = self.bars.map { UsageSpan(interval: $0.interval, lines: ModelTop.folded($0.lines, rest: rest)) }
        let lines = ModelTop.ranked(ModelTop.folded(every, rest: rest)) { $0.amount(in: stats.unit) }
        let total = lines.reduce(Spend.none) { $0 + $1.spend }
        let colors = stats.colors(in: days, onShow: every)
        VStack(spacing: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 8) {
                    AySegmentedControl(options: ModelStats.Range.allCases, label: \.label, selection: range).fixedSize()
                    Spacer(minLength: 0)
                    Text(sourceLine(total))
                        .ayFont(10.5)
                        .foregroundStyle(theme.textTertiary)
                        .multilineTextAlignment(.trailing)
                        .fixedSize(horizontal: false, vertical: true)
                }
                .padding(.bottom, showsChart ? 12 : 0)
                if showsChart { chart(bars, order: lines.map(\.model), total: total, colors: colors) }
            }
            .padding(.horizontal, AySize.sectionPadding.width)
            .padding(.vertical, AySize.sectionPadding.height)
            if !lines.isEmpty {
                table(lines, rest: rest, models: every.count, total: total, colors: colors)
                facts(every)
            }
        }
    }

    // MARK: - What is on show

    private var range: Binding<ModelStats.Range> {
        Binding(get: { stats.range }, set: { stats.choose($0, today: month.stats.last?.date ?? .now); hovered = nil })
    }

    private var days: Days { stats.range == .week ? week ?? month : month }

    private var bars: [UsageSpan] {
        stats.level == .days ? ModelStats.bars(days, last: stats.range.days, calendar: calendar) : stats.detail ?? []
    }

    private func sourceLine(_ total: Spend) -> String {
        guard let requests = total.requests, requests > 0 else { return source }
        return "\(source), \(UsageFormat.whole(requests)) \(requests == 1 ? "request" : "requests")"
    }

    private var title: String {
        let what = switch stats.level {
        case .days: "Daily usage"
        case .day: "Hourly usage"
        case .hour: "Usage by minute"
        }
        return everyone.map { "\(what), \($0)" } ?? what
    }

    private var span: String {
        switch stats.level {
        case .days: "Last \(stats.range.days) days"
        case .day(let day): calendar.isDateInToday(day) ? "Today" : ModelStatsWords.day(day)
        case .hour(let hour, _): "\(ModelStatsWords.day(hour)), \(ModelStatsWords.hour(hour))"
        }
    }

    // MARK: - Chart

    @ViewBuilder
    private func chart(_ bars: [UsageSpan], order: [String], total: Spend, colors: ModelColorKey) -> some View {
        let one = bars.first { $0.interval.start == hovered }
        let spend = one?.spend ?? total
        HStack(spacing: 8) {
            if stats.canGoBack {
                AyIconButton(icon: "chevron.left", label: "Back", size: 24) { hovered = nil; stats.back() }
            }
            Text(title).ayFont(12, .semibold).foregroundStyle(theme.textPrimary).lineLimit(2).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            Spacer(minLength: 0)
            if units.count > 1 {
                AySegmentedControl(options: units, label: \.label, selection: unit, height: 18, fontSize: 10.5).fixedSize()
            }
        }
        .frame(minHeight: 24)
        .padding(.bottom, 8)

        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(one.map(name) ?? span).ayFont(11.5).foregroundStyle(theme.textSecondary).lineLimit(1)
            Spacer(minLength: 0)
            Text(ModelStatsWords.tokens(spend, in: stats.unit)).ayNumber(12, .semibold).foregroundStyle(theme.textPrimary)
            if month.hasCost {
                Text(UsageFormat.cost(spend)).ayNumber(12).foregroundStyle(theme.textSecondary)
            }
        }
        .padding(.bottom, 6)

        if stats.level != .days, stats.detail == nil {
            ModelsNote(stats.problem.map(UsageWords.problem) ?? "Reading the usage").frame(height: 129, alignment: .center)
        } else {
            UsageBars(bars: bars, order: order, unit: stats.unit, colors: colors, name: name,
                      axis: ModelStatsWords.axis(bars.map(\.interval.start), level: stats.level, range: stats.range, calendar: calendar),
                      hovered: $hovered,
                      open: opens ? { hovered = nil; stats.open($0) } : nil)
            if let problem = stats.detailProblem.map(UsageWords.problem), note?.hasPrefix(problem) != true {
                ModelsNote("\(problem) These bars are from before.").padding(.top, 6)
            }
        }
        if let hint { ModelsNote(hint).padding(.top, 6) }
        if let note { ModelsNote(note).padding(.top, 6) }
        if month.hasCost, let left = UsageWords.unpriced(total.unpriced) { ModelsNote(left).padding(.top, 6) }
    }

    private var units: [Days.Unit] { [.tokens] + month.units.filter { $0 != .tokens } }
    private var unit: Binding<Days.Unit> { Binding(get: { stats.unit }, set: { stats.unit = $0 }) }

    private var opens: Bool {
        if case .hour = stats.level { return false }
        return true
    }

    private var hint: String? {
        switch stats.level {
        case .days: "Click a day to see its hours."
        case .day: "Click an hour to see its minutes."
        case .hour: nil
        }
    }

    private func name(_ bar: UsageSpan) -> String {
        switch stats.level {
        case .days: ModelStatsWords.day(bar.interval.start)
        case .day: ModelStatsWords.hour(bar.interval.start)
        case .hour: ModelStatsWords.minute(bar.interval.start)
        }
    }

    // MARK: - Table

    private func table(_ lines: [ModelUsageLine], rest: Set<String>, models: Int, total: Spend, colors: ModelColorKey) -> some View {
        let whole = total.amount(in: stats.unit)
        let knowsRequests = lines.contains { $0.spend.costPerRequest != nil } && month.hasCost
        let part = { (line: ModelUsageLine) in whole > 0 ? line.spend.amount(in: stats.unit) / whole : 0 }
        return VStack(alignment: .leading, spacing: 12) {
            GeometryReader { proxy in
                HStack(spacing: 2) {
                    let room = proxy.size.width - 2 * CGFloat(lines.count - 1)
                    ForEach(lines, id: \.model) { line in
                        RoundedRectangle(cornerRadius: 2).fill(colors.color(of: line.model, in: theme))
                            .frame(width: max(0, room * part(line)))
                    }
                }
            }
            .frame(height: 14)
            .clipped()
            .accessibilityHidden(true)

            Grid(alignment: .trailing, horizontalSpacing: 10, verticalSpacing: 0) {
                GridRow {
                    Text("Model").frame(maxWidth: .infinity, alignment: .leading)
                    Text("Share")
                    Text(stats.unit == .cache ? "Cache" : "Tokens")
                    if month.hasCost { Text("Cost") }
                    if knowsRequests { Text("Per request") }
                }
                .ayFont(10.5)
                .foregroundStyle(theme.textTertiary)
                .padding(.bottom, 6)
                .accessibilityHidden(true)
                ForEach(lines, id: \.model) { line in
                    AyDivider()
                    GridRow {
                        HStack(spacing: 7) {
                            RoundedRectangle(cornerRadius: 2).fill(colors.color(of: line.model, in: theme)).frame(width: 9, height: 9)
                                .accessibilityHidden(true)
                            Text(line.model == ModelTop.other ? "Other, \(rest.count) \(rest.count == 1 ? "model" : "models")" : ModelWords.name(line.model))
                                .ayFont(11.5, .medium).lineLimit(1).truncationMode(.middle)
                                .help(line.model == ModelTop.other ? rest.sorted().map(ModelWords.name).joined(separator: "\n") : line.model)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        number(ModelWords.share(part(line)), spoken: "share")
                        number(ModelStatsWords.count(line.spend, in: stats.unit), spoken: "tokens")
                        if month.hasCost { number(UsageFormat.cost(line.spend), spoken: "") }
                        if knowsRequests { number(line.spend.costPerRequest.map(ModelWords.perRequest) ?? "-", spoken: "per request") }
                    }
                    .foregroundStyle(theme.textPrimary)
                    .padding(.vertical, 8)
                }
                if lines.count > 1 {
                    AyDivider()
                    GridRow {
                        Text("Total").ayFont(11.5, .semibold).frame(maxWidth: .infinity, alignment: .leading)
                        Text("")
                        number(ModelStatsWords.count(total, in: stats.unit), .semibold, spoken: "tokens")
                        if month.hasCost { number(UsageFormat.cost(total), .semibold, spoken: "") }
                        if knowsRequests { Text("") }
                    }
                    .foregroundStyle(theme.textPrimary)
                    .padding(.top, 8)
                }
            }
            ShowMoreButton(models: models, showsAll: $showsAll)
            if let kinds = ModelStatsWords.kinds(total) { ModelsNote(kinds) }
        }
        .padding(.horizontal, AySize.sectionPadding.width)
        .padding(.vertical, AySize.sectionPadding.height)
        .overlay(alignment: .top) { AyDivider() }
    }

    private func number(_ text: String, _ weight: Font.Weight = .regular, spoken: String) -> some View {
        Text(text).ayNumber(11.5, weight).lineLimit(1).fixedSize()
            .accessibilityLabel(spoken.isEmpty ? text : "\(text) \(spoken)")
    }

    // MARK: - What this tells you

    @ViewBuilder
    private func facts(_ lines: [ModelUsageLine]) -> some View {
        let facts = stats.level == .days ? ModelFact.from(
            lines, cacheSavings: days.stats.suffix(stats.range.days).reduce(0) { $0 + $1.cachedSavings },
            low: low.map { low in
                (low.name, ModelName.named(low.days.stats.suffix(stats.range.days).flatMap(\.lines)))
            }) : []
        if !facts.isEmpty {
            AySection(title: "What this tells you") {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(facts.enumerated()), id: \.offset) { _, fact in
                        let words = ModelWords.fact(fact, range: "in the \(span.lowercased())", shown: shown)
                        HStack(alignment: .firstTextBaseline, spacing: 10) {
                            Text(words.number).ayNumber(12, .semibold)
                                .foregroundStyle(theme.textPrimary)
                                .lineLimit(1).fixedSize()
                                .frame(minWidth: 46, alignment: .leading)
                                .accessibilityHidden(true)
                            Text(words.text).ayFont(12).foregroundStyle(theme.textSecondary)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                    }
                }
            }
        }
    }
}

/// The stacked bars: hovering one dims the others at once, a click opens it.
private struct UsageBars: View {
    let bars: [UsageSpan]
    /// The table's models, the largest at the bottom of every bar
    let order: [String]
    let unit: Days.Unit
    let colors: ModelColorKey
    let name: (UsageSpan) -> String
    /// What stands under each bar
    let axis: [String?]
    @Binding var hovered: Date?
    /// `nil` where there is nothing finer to open
    let open: ((UsageSpan) -> Void)?

    static let height: CGFloat = 110
    /// The bar the keyboard is on shows its numbers as a hovered one does
    @FocusState private var focused: Date?
    @Environment(\.appTheme) private var theme

    var body: some View {
        let top = max(bars.map { $0.spend.amount(in: unit) }.max() ?? 0, 1)
        let gap: CGFloat = bars.count > 31 ? 1 : 3
        VStack(spacing: 5) {
            HStack(alignment: .bottom, spacing: gap) {
                ForEach(bars) { bar in
                    Button { open?(bar) } label: {
                        VStack(spacing: 0) {
                            Spacer(minLength: 0)
                            ForEach(ModelStats.stacked(bar.lines, in: order), id: \.model) { line in
                                Rectangle().fill(colors.color(of: line.model, in: theme))
                                    .frame(height: Self.height * line.spend.amount(in: unit) / top)
                            }
                            if bar.isEmpty { Rectangle().fill(theme.blockEmpty).frame(height: 1) }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: Self.height)
                        .contentShape(.rect)
                    }
                    .ayButtonStyle(radius: 2)
                    .focused($focused, equals: bar.interval.start)
                    .disabled(bar.isEmpty)
                    .opacity(hovered == nil || hovered == bar.interval.start ? 1 : 0.35)
                    .onHover { inside in
                        if inside { hovered = bar.isEmpty ? nil : bar.interval.start } else if hovered == bar.interval.start { hovered = nil }
                    }
                    .accessibilityLabel("\(name(bar)), \(ModelStatsWords.tokens(bar.spend, in: unit))")
                    .accessibilityHidden(bar.isEmpty)
                    .accessibilityRemoveTraits(open == nil ? .isButton : [])
                }
            }
            HStack(spacing: gap) {
                ForEach(Array(bars.enumerated()), id: \.element.id) { index, bar in
                    Color.clear.frame(maxWidth: .infinity).frame(height: 14)
                        .overlay(alignment: index < 2 ? .leading : index > bars.count - 3 ? .trailing : .center) {
                            if axis.indices.contains(index), let label = axis[index] {
                                Text(label).ayFont(10.5).foregroundStyle(theme.textTertiary).fixedSize()
                            }
                        }
                }
            }
            .accessibilityHidden(true)
        }
        .onChange(of: focused) { hovered = focused }
    }
}

/// Dates, times and counts as the Stats page prints them.
enum ModelStatsWords {
    static func day(_ date: Date) -> String { date.formatted(.dateTime.weekday(.abbreviated).day().month(.abbreviated)) }
    static func shortDay(_ date: Date) -> String { date.formatted(.dateTime.day().month(.abbreviated)) }
    static func weekday(_ date: Date) -> String { date.formatted(.dateTime.weekday(.abbreviated)) }
    static func minute(_ date: Date) -> String { date.formatted(.dateTime.hour().minute()) }
    static func hour(_ date: Date) -> String { "\(minute(date)) to \(minute(date.addingTimeInterval(3600)))" }

    /// The date or time under each bar, `nil` for one that carries none. A
    /// month names its first bar and its Mondays, but for one whose date
    /// would run into the first.
    static func axis(_ starts: [Date], level: ModelStats.Level, range: ModelStats.Range, calendar: Calendar) -> [String?] {
        starts.enumerated().map { index, start in
            let parts = calendar.dateComponents([.weekday, .hour, .minute], from: start)
            switch level {
            case .days:
                if range == .week { return weekday(start) }
                if index == 0 { return shortDay(start) }
                // a date is as wide as four of a month's thirty bars
                return parts.weekday == 2 && index * 30 >= starts.count * 5 ? shortDay(start) : nil
            case .day: return (parts.hour ?? 0) % 6 == 0 ? minute(start) : nil
            case .hour: return (parts.minute ?? 0) % 15 == 0 ? minute(start) : nil
            }
        }
    }

    static func count(_ spend: Spend, in unit: Days.Unit) -> String {
        UsageFormat.count(unit == .cache ? spend.cacheCreationTokens + spend.cacheReadTokens : spend.tokensWithCache)
    }

    /// "3.5B tokens", "3.1B cache tokens"
    static func tokens(_ spend: Spend, in unit: Days.Unit) -> String {
        "\(count(spend, in: unit)) \(unit == .cache ? "cache tokens" : "tokens")"
    }

    /// The tokens by kind, `nil` when the log gives a total only.
    static func kinds(_ spend: Spend) -> String? {
        let parts = [(spend.inputTokens, "in"), (spend.outputTokens, "out"),
                     (spend.cacheCreationTokens, "cache write"), (spend.cacheReadTokens, "cache read")].filter { $0.0 > 0 }
        guard parts.count > 1 else { return nil }
        return parts.map { "\(UsageFormat.count($0.0)) \($0.1)" }.joined(separator: ", ")
    }
}
