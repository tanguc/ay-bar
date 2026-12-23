import Foundation
import Testing
@testable import AyBar

@MainActor
@Suite
struct GatewayLoginAlertsTests {
    private final class Told {
        var messages: [GatewayLoginAlerts.Message] = []
        var off: Set<NotificationChoices.Event> = []
    }

    private func alerts(_ told: Told) -> GatewayLoginAlerts {
        GatewayLoginAlerts(isOn: { !told.off.contains($0) }, name: { AccountShortName.names([$0], hidden: nil)[0] },
                           shown: AccountEmailMask.masked) { told.messages.append($0) }
    }

    private let client = GatewayLoginReport.Item(id: "a", label: "client@example.com", state: "broken", reason: "The gateway got a 401",
                                                 hint: "ay login claude client")

    @Test func `should tell once that a login broke, with its reason and the command that fixes it`() {
        let told = Told()
        let alerts = alerts(told)
        alerts.review(.current(broken: [client]))
        alerts.review(.current(broken: [client]))
        #expect(told.messages == [.init(title: "client login broken",
                                        body: "The gateway got a 401\nTo fix it: ay login claude client")])
    }

    @Test func `should tell once that it works again`() {
        let told = Told()
        let alerts = alerts(told)
        alerts.review(.current(broken: [client]))
        alerts.review(.current(broken: []))
        alerts.review(.current(broken: []))
        #expect(told.messages.map(\.title) == ["client login broken", "client login works again"])
    }

    @Test func `should say nothing about a login while the watcher is stopped`() {
        let told = Told()
        let alerts = alerts(told)
        alerts.review(.current(broken: [client]))
        alerts.review(.silent)
        alerts.review(.current(broken: [client]))
        #expect(told.messages.count == 1)
    }

    @Test func `should stay quiet about what the person turned off`() {
        let told = Told()
        told.off = [.loginBroken]
        let alerts = alerts(told)
        alerts.review(.current(broken: [client]))
        #expect(told.messages.isEmpty)
        alerts.review(.current(broken: []))
        #expect(told.messages.map(\.title) == ["client login works again"])
    }
}
