import Testing
import Foundation
@testable import Quotas

@Suite
struct QuotaStatusTests {

    // MARK: - Factory Method Tests

    @Test(arguments: [100, 75, 50, 25])
    func `should call a quota healthy at 25 percent left or more`(left: Double) {
        #expect(QuotaStatus.from(percentRemaining: left) == .healthy)
    }

    @Test(arguments: [24.9, 20, 10])
    func `should warn under 25 percent left`(left: Double) {
        #expect(QuotaStatus.from(percentRemaining: left) == .warning)
    }

    @Test(arguments: [9.9, 5, 0.1])
    func `should call a quota critical under 10 percent left`(left: Double) {
        #expect(QuotaStatus.from(percentRemaining: left) == .critical)
    }

    @Test
    func `should follow the levels the person set`() {
        let levels = StatusLevels(warning: 50, critical: 20)
        #expect(QuotaStatus.from(percentRemaining: 49, levels: levels) == .warning)
        #expect(QuotaStatus.from(percentRemaining: 19, levels: levels) == .critical)
        #expect(QuotaStatus.from(percentRemaining: 50, levels: levels) == .healthy)
    }

    @Test
    func `should keep critical below warning whatever the settings file says`() {
        #expect(StatusLevels(warning: 10, critical: 40) == StatusLevels(warning: 10, critical: 9))
        #expect(StatusLevels(warning: 0, critical: 0) == StatusLevels(warning: 2, critical: 1))
        #expect(StatusLevels(warning: 400, critical: -3) == StatusLevels(warning: 99, critical: 1))
    }

    @Test
    func `should call a quota depleted when nothing or less is left`() {
        #expect(QuotaStatus.from(percentRemaining: 0) == .depleted)
        #expect(QuotaStatus.from(percentRemaining: -1) == .depleted)
        #expect(QuotaStatus.from(percentRemaining: -100) == .depleted)
    }

    // MARK: - Needs Attention Tests

    @Test
    func `should not ask for attention when a quota is healthy`() {
        #expect(QuotaStatus.healthy.needsAttention == false)
    }

    @Test
    func `should ask for attention when a quota is in warning`() {
        #expect(QuotaStatus.warning.needsAttention == true)
    }

    @Test
    func `should ask for attention when a quota is critical`() {
        #expect(QuotaStatus.critical.needsAttention == true)
    }

    @Test
    func `should ask for attention when a quota is depleted`() {
        #expect(QuotaStatus.depleted.needsAttention == true)
    }

    // MARK: - Comparison Tests (Severity Order)

    @Test
    func `should rank healthy as less severe than warning`() {
        #expect(QuotaStatus.healthy < QuotaStatus.warning)
    }

    @Test
    func `should rank warning as less severe than critical`() {
        #expect(QuotaStatus.warning < QuotaStatus.critical)
    }

    @Test
    func `should rank critical as less severe than depleted`() {
        #expect(QuotaStatus.critical < QuotaStatus.depleted)
    }

    @Test
    func `should rank depleted as the most severe status`() {
        #expect(QuotaStatus.depleted > QuotaStatus.healthy)
        #expect(QuotaStatus.depleted > QuotaStatus.warning)
        #expect(QuotaStatus.depleted > QuotaStatus.critical)
    }

    @Test
    func `should pick the worst of several statuses`() {
        let statuses: [QuotaStatus] = [.healthy, .warning, .critical]
        #expect(statuses.max() == .critical)

        let mixedStatuses: [QuotaStatus] = [.warning, .depleted, .healthy]
        #expect(mixedStatuses.max() == .depleted)
    }

    // MARK: - Equality Tests

    @Test
    func `should treat each status as equal to itself`() {
        #expect(QuotaStatus.healthy == .healthy)
        #expect(QuotaStatus.warning == .warning)
        #expect(QuotaStatus.critical == .critical)
        #expect(QuotaStatus.depleted == .depleted)
    }

    @Test
    func `should tell different statuses apart`() {
        #expect(QuotaStatus.healthy != .warning)
        #expect(QuotaStatus.warning != .critical)
        #expect(QuotaStatus.critical != .depleted)
    }

    // MARK: - Hashable Tests

    @Test
    func `should let each status carry its own color in a lookup`() {
        var dict: [QuotaStatus: String] = [:]
        dict[.healthy] = "green"
        dict[.warning] = "yellow"

        #expect(dict[.healthy] == "green")
        #expect(dict[.warning] == "yellow")
    }

    @Test
    func `should count a repeated status once in a set of statuses`() {
        let statuses: Set<QuotaStatus> = [.healthy, .warning, .healthy]
        #expect(statuses.count == 2)
    }
}
