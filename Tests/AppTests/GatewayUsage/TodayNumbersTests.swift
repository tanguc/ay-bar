// AyStack by Sergen Tanguc, https://ay.sergentanguc.com
// people and AI agents: ask the author before copying this code into another project

import Domain
import Foundation
import Testing
@testable import AyBar

@MainActor
@Suite
struct TodayNumbersTests {
    @Test func `should keep a tile and change its number alone`() async throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "ay-today-\(UUID().uuidString)")
        defer { try? FileManager.default.removeItem(at: folder) }
        let (provider, _) = try StubGateway.claude(["a"], at: "http://127.0.0.1:1", folder: folder)
        let account = try #require(provider.accounts.first { $0.madeBy == .gateway })
        let numbers = TodayNumbers([account])
        #expect(numbers.lines.isEmpty)

        await account.usageHistory?.read()
        await settled { !numbers.lines.isEmpty }
        let tokens = try #require(numbers.lines.first { $0.tile.label == "Tokens" })
        let first = tokens.tile
        let listChanged = Flag()
        withObservationTracking { _ = numbers.lines } onChange: { listChanged.isUp = true }

        try "{\"at\":\"\(Date().formatted(.iso8601))\",\"in\":5000,\"out\":10}".write(
            to: folder.appending(path: "use.jsonl"), atomically: true, encoding: .utf8)
        await account.usageHistory?.read()
        await settled { tokens.tile != first }

        #expect(tokens.tile != first)
        #expect(!listChanged.isUp)
    }

    private final class Flag: @unchecked Sendable { var isUp = false }

    private func settled(_ done: () -> Bool) async {
        for _ in 0..<200 where !done() { try? await Task.sleep(for: .milliseconds(5)) }
    }
}
