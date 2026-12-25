// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Foundation
import Observation
import Quotas

/// The gateways ay-bar asks: for each one stream, and one asker for all.
@MainActor
public final class UsageGateways {
    public let asker: UsageAsker
    let calendar: @Sendable () -> Calendar
    let now: @Sendable () -> Date
    private let pace: LiveUsage.Pace
    private var streams: [UsageGateway: LiveUsage] = [:]
    private var sums: [[UsageMember.ID]: AccountsUsage] = [:]
    private var views: [[UsageMember]] = []

    public init(send: @escaping UsageAsker.Send = UsageAsker.overHTTP, calendar: @escaping @Sendable () -> Calendar = { .current },
                pace: LiveUsage.Pace = LiveUsage.Pace(), now: @escaping @Sendable () -> Date = { Date() }) {
        asker = UsageAsker(send: send, now: now)
        self.calendar = calendar
        self.pace = pace
        self.now = now
    }

    public func stream(of gateway: UsageGateway) -> LiveUsage {
        if let stream = streams[gateway] { return stream }
        let stream = LiveUsage(gateway: gateway, calendar: calendar, pace: pace, now: now)
        streams[gateway] = stream
        return stream
    }

    /// These accounts' usage. The same accounts are always the same object,
    /// so every screen shows, and asks for, the same numbers.
    public func usage(of members: [UsageMember]) -> AccountsUsage {
        let key = members.map(\.id).sorted()
        if let usage = sums[key] { return usage }
        let usage = AccountsUsage(members, gateways: self)
        sums[key] = usage
        return usage
    }

    /// The groups of accounts the screens add up, so one stream serves them all.
    public func show(_ groups: [[UsageMember]]) {
        views = groups
        update()
    }

    func include(_ group: [UsageMember]) {
        let ids = group.map(\.id).sorted()
        guard !views.contains(where: { $0.map(\.id).sorted() == ids }) else { return }
        views.append(group)
        update()
    }

    /// Hands every stream its sets, again when an account's ref becomes known.
    func update() {
        var sets: [UsageGateway: Set<UsageSet>] = [:]
        for group in views {
            for (gateway, refs) in places(of: group) where refs.count > 1 { sets[gateway, default: []].insert(UsageSet(refs)) }
        }
        for (gateway, wanted) in sets { stream(of: gateway).want(wanted) }
    }

    /// Where these accounts are, with the refs known by now.
    func places(of members: [UsageMember]) -> [(gateway: UsageGateway, refs: Set<String>)] {
        var places: [UsageGateway: Set<String>] = [:]
        for member in members {
            guard let gateway = member.gateway() else { continue }
            switch member.account {
            case .ref(let ref): places[gateway, default: []].insert(ref)
            case .host(let host): places[gateway, default: []].formUnion(stream(of: gateway).refs(at: host))
            }
        }
        return places.map { ($0.key, $0.value) }.sorted { $0.gateway.address < $1.gateway.address }
    }

    /// The Mac woke up or changed networks.
    public func reconnect() { streams.values.forEach { $0.reconnect() } }
}

/// One account of ay-bar at its gateway.
public struct UsageMember: Identifiable {
    /// How the gateway knows it
    public enum Account: Hashable, Sendable {
        /// The hash of its id there
        case ref(String)
        /// A provider key is known by the host its requests go to
        case host(String)
    }

    /// ay-bar's id for the login
    public let id: String
    public let account: Account
    /// Asked each time, so a changed address or key file counts at once
    public let gateway: @MainActor () -> UsageGateway?

    public init(id: String, account: Account, gateway: @escaping @MainActor () -> UsageGateway?) {
        self.id = id
        self.account = account
        self.gateway = gateway
    }
}

/// What a group of accounts used, as their gateway adds it up. Accounts on
/// two gateways are the only answers that are added here.
@MainActor
@Observable
public final class AccountsUsage {
    /// How old an answer about days that are over may be.
    static let settledAge: TimeInterval = 300

    /// One gateway's part of the group
    @MainActor
    @Observable
    final class Place {
        let gateway: UsageGateway
        let refs: Set<String>
        @ObservationIgnored let stream: LiveUsage
        @ObservationIgnored let meter: UsageMeter
        /// The week as asked for, and when
        var asked: (week: Days, at: Date)?

        init(_ gateway: UsageGateway, _ refs: Set<String>, _ stream: LiveUsage) {
            self.gateway = gateway
            self.refs = refs
            self.stream = stream
            meter = stream.meter(for: UsageSet(refs))
        }

        /// Today is the stream's as soon as it is newer than what was asked.
        /// Both days are always neighbours.
        func report(_ calendar: Calendar) -> DailyUsageReport? {
            let old = asked.flatMap { asked -> DailyUsageReport? in
                let days = asked.week.stats.suffix(2)
                guard days.count == 2, let today = days.last, let previous = days.first else { return nil }
                return DailyUsageReport(today: today, previous: previous)
            }
            guard let live = meter.day, stream.status.isConnected || meter.at > asked?.at ?? .distantPast,
                  live.date >= old?.today.date ?? .distantPast,
                  let yesterday = calendar.date(byAdding: .day, value: -1, to: live.date).map(calendar.startOfDay(for:)) else { return old }
            let previous = [old?.previous, old?.today].compactMap(\.self).first { $0.date == yesterday }
            // at midnight the stream knew more about the day that ended than an older answer
            if let before = meter.before, before.date == yesterday, old?.today.date != live.date {
                return DailyUsageReport(today: live, previous: before)
            }
            return previous.map { DailyUsageReport(today: live, previous: $0) } ?? old
        }
    }

    public let members: [UsageMember]
    /// The seven days ending today, in this Mac's zone: the gateway keeps hours for longer than that
    public private(set) var week: Days?
    public private(set) var month: Days?
    public private(set) var year: Days?
    /// The gateway's zone, when its days of the month are not this Mac's
    public private(set) var otherZone: String?
    /// Attempts of the month the gateway has no price for
    public private(set) var unpriced = 0
    /// The key sees its own requests only
    public var isOwnOnly: Bool {
        // the stream says so at once when the key's access changes
        let live = places.compactMap(\.stream.status.access)
        return live.isEmpty ? askedOwnOnly : live.contains(.own)
    }

    /// A gateway of these accounts counts nothing now: its account plugin is off
    public private(set) var isNotCounted = false

    private var places: [Place] = []
    private var askedOwnOnly = false
    private var asked: UsageProblem?
    private var answeredAt: Date?
    private var wasAnswered = false
    @ObservationIgnored private var round = 0
    @ObservationIgnored private let gateways: UsageGateways

    init(_ members: [UsageMember], gateways: UsageGateways) {
        self.members = members
        self.gateways = gateways
    }

    // MARK: - What it knows

    /// Today against yesterday.
    public var report: DailyUsageReport? {
        let calendar = gateways.calendar()
        return DailyUsageReport.summed(places.compactMap { $0.report(calendar) })
    }

    /// Today alone, which the stream knows before yesterday was asked for.
    public var today: DailyUsageStat? {
        report?.today ?? places.compactMap(\.meter.day).max { $0.date < $1.date }.map { newest in
            places.compactMap(\.meter.day).filter { $0.date == newest.date }.reduce(.empty(for: newest.date), +)
        }
    }

    /// Whether it has any numbers at all. Doesn't change with them.
    public var hasNumbers: Bool { week != nil || month != nil || places.contains(where: \.meter.hasSpoken) }

    public var knowsCost: Bool { (month ?? week)?.knowsCost ?? false }

    /// Whether these logins are at a gateway for certain. A provider key may
    /// be used without one, and then there is nothing to explain.
    public var isAtGateway: Bool {
        members.contains { if case .ref = $0.account { true } else { false } } || wasAnswered
    }

    /// How many requests the stream has counted today, to see that more came.
    public var requestsToday: Int { places.reduce(0) { $0 + ($1.meter.today?.counts.requests ?? 0) } }

    /// The calendar its days are in
    public var calendar: Calendar { gateways.calendar() }

    /// Why the numbers are old or missing.
    public var problem: UsageProblem? { asked ?? places.lazy.compactMap(\.stream.status.problem).first }

    /// When the numbers on show are from, for when they are old.
    public var readAt: Date? {
        [places.compactMap(\.stream.status.lostAt).min(), answeredAt].compactMap(\.self).max()
    }

    /// The day the stream is in; another one means yesterday is another day too.
    public var day: Date? { places.compactMap(\.stream.status.day).max() }

    /// The last minutes, one span per gateway. `nil` until a stream has spoken.
    public func recent(until now: Date) -> [UsageSpan]? {
        let spans = places.filter { $0.meter.today != nil }.map { $0.meter.recentSpan(until: now) }
        return spans.isEmpty ? nil : spans
    }

    // MARK: - Asking

    /// These accounts and `others`' as one group, with one answer for all.
    public func with(_ others: [AccountsUsage]) -> AccountsUsage {
        gateways.usage(of: others.reduce(into: members) { all, other in
            all += other.members.filter { member in !all.contains { $0.id == member.id } }
        })
    }

    /// Tells the gateways which groups the screens add up.
    public func show(_ groups: [[AccountsUsage]]) { gateways.show(groups.map { $0.flatMap(\.members) }) }

    /// Keeps the stream open until the hold is released.
    public func hold() -> [LiveUsage.Hold] {
        gateways.include(members)
        locate()
        return places.map { $0.stream.hold() }
    }

    /// The week, whose last two days are today and yesterday, and the month.
    public func read() async {
        async let week: Void = readWeek()
        async let month: Void = readMonth()
        _ = await (week, month)
    }

    public func readWeek() async {
        await ask { [self] in
            let (read, places) = try await days(.last(7, endingOn: gateways.now(), calendar: gateways.calendar()), age: UsageAsker.sameMoment)
            for (place, reply) in places where reply.1 >= place.asked?.at ?? .distantPast { place.asked = reply }
            if week != read { week = read }
        }
    }

    public func readMonth() async {
        await ask { [self] in
            let read = try await days(.last(30, endingOn: gateways.now(), calendar: gateways.calendar()), age: UsageAsker.sameMoment,
                                      describing: true).0
            if month != read { month = read }
        }
    }

    public func readYear() async {
        await ask { [self] in year = try await days(.last(365, endingOn: gateways.now(), calendar: gateways.calendar()), age: Self.settledAge).0 }
    }

    /// Any run of days. Throws a `UsageProblem`.
    public func days(in range: DateRange) async throws -> Days {
        let isOver = range.last < gateways.calendar().startOfDay(for: gateways.now())
        return try await days(range, age: isOver ? Self.settledAge : UsageAsker.sameMoment).0
    }

    /// A day's hours. The gateway keeps them for 8 days.
    public func hours(of day: Date) async throws -> [UsageSpan] {
        try await spans(of: 3600) { .hours(of: day, of: $0, calendar: $1) }
    }

    /// An hour's minutes. The gateway keeps them for 3 hours.
    public func minutes(of hour: Date) async throws -> [UsageSpan] {
        try await spans(of: 60) { .minutes(of: hour, of: $0, calendar: $1) }
    }

    /// Runs `read` and remembers how it went, unless a later one already has.
    private func ask(_ read: () async throws -> Void) async {
        round += 1
        let mine = round
        var problem: UsageProblem?
        do {
            try await read()
            answeredAt = gateways.now()
        } catch let error as UsageProblem {
            problem = error
        } catch {
            return
        }
        if mine >= settled {
            settled = mine
            if asked != problem { asked = problem }
        }
    }
    @ObservationIgnored private var settled = 0

    private func days(_ range: DateRange, age: TimeInterval, describing: Bool = false) async throws -> (Days, [(Place, (Days, Date))]) {
        let calendar = gateways.calendar()
        let empty = Days(range.days(in: calendar).map(DailyUsageStat.empty(for:)), knowsCost: false)
        let places: [Place]
        let replies: [(Place, UsageAsker.Reply)]
        do {
            places = try await find()
            replies = try await each(places) { .days(range, of: $0, calendar: calendar) } age: { age }
        } catch UsageProblem.noKey where !isAtGateway {
            // no gateway is set up here, so nothing went through one
            return (empty, [])
        }
        var read: [(Place, (Days, Date))] = []
        for (place, reply) in replies { read.append((place, (try reply.answer.days(in: range, calendar: calendar), reply.at))) }
        note(replies.map(\.1), calendar, describing: describing)
        return (read.count == 1 ? read[0].1.0 : read.isEmpty ? empty : Days.merged(read.map(\.1.0)), read)
    }

    private func spans(of length: TimeInterval, _ question: @escaping @Sendable ([String], Calendar) -> UsageQuestion) async throws -> [UsageSpan] {
        let calendar = gateways.calendar()
        let replies = try await each(try await find()) { question($0, calendar) } age: { UsageAsker.sameMoment }
        let read = try replies.map { try $0.1.answer.spans(of: length) }
        return read.count == 1 ? read[0] : UsageSpan.merged(read)
    }

    private func each(_ places: [Place], _ question: @escaping @Sendable ([String]) -> UsageQuestion,
                      age: () -> TimeInterval) async throws -> [(Place, UsageAsker.Reply)] {
        let age = age()
        return try await withThrowingTaskGroup(of: (Int, UsageAsker.Reply).self) { group in
            for (index, place) in places.enumerated() where !place.refs.isEmpty {
                let (asker, gateway, refs) = (gateways.asker, place.gateway, place.refs.sorted())
                group.addTask { (index, try await asker.ask(question(refs), at: gateway, age: age)) }
            }
            var replies: [(Int, UsageAsker.Reply)] = []
            for try await reply in group { replies.append(reply) }
            return replies.sorted { $0.0 < $1.0 }.map { (places[$0.0], $0.1) }
        }
    }

    private func note(_ replies: [UsageAsker.Reply], _ calendar: Calendar, describing: Bool) {
        if !wasAnswered, !replies.isEmpty { wasAnswered = true }
        let stands = replies.contains { !$0.answer.isCounting }
        if stands != isNotCounted { isNotCounted = stands }
        let own = replies.contains { $0.answer.access == .own }
        if own != askedOwnOnly { askedOwnOnly = own }
        guard describing else { return }
        let now = gateways.now()
        let zone = replies.lazy.compactMap { $0.answer.otherZone(than: calendar, at: now) }.first
        if zone != otherZone { otherZone = zone }
        let unpriced = replies.reduce(0) { $0 + $1.answer.totals.unpriced }
        if unpriced != self.unpriced { self.unpriced = unpriced }
    }

    /// The places, asking first for the refs of accounts known by their host.
    private func find() async throws -> [Place] {
        let calendar = gateways.calendar()
        var hosts: [UsageGateway: Set<String>] = [:]
        for member in members {
            guard case .host(let host) = member.account, let gateway = member.gateway() else { continue }
            hosts[gateway, default: []].insert(host)
        }
        for (gateway, wanted) in hosts {
            let question = UsageQuestion.accounts(at: wanted.sorted(), on: gateways.now(), calendar: calendar)
            let reply = try await gateways.asker.ask(question, at: gateway, age: Self.settledAge)
            // such a key gets no hosts, so which accounts these are stays unknown
            if reply.answer.access == .own {
                if !askedOwnOnly { askedOwnOnly = true }
                throw UsageProblem.notAllowed
            }
            gateways.stream(of: gateway).learn(reply.answer.groups)
        }
        if !hosts.isEmpty { gateways.update() }
        locate()
        return places
    }

    private func locate() {
        let next = gateways.places(of: members)
        guard next.count != places.count || !zip(next, places).allSatisfy({ $0.gateway == $1.gateway && $0.refs == $1.refs }) else { return }
        places = next.map { Place($0.gateway, $0.refs, gateways.stream(of: $0.gateway)) }
    }
}
