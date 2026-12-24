import Foundation
import Testing
@testable import UsageCore

@Suite struct CodexWhamUsageMapperTests {
    let at = Date(timeIntervalSince1970: 1_790_000_000)

    @Test func mapsPrimaryAndWeeklyWindows() throws {
        let snap = try CodexWhamUsageMapper.snapshot(from: fixture("codex-wham-usage"), fetchedAt: at)
        #expect(snap.plan == "plus")
        #expect(snap.accountEmail == "dev@example.com")
        #expect(snap.windows.map(\.kind) == [.session5h, .weekly])
        #expect(snap.windows[0].usedPercent == 28)
        #expect(snap.windows[0].resetsAt == at.addingTimeInterval(14520))
        #expect(snap.windows[1].usedPercent == 83)
        #expect(snap.windows[1].resetsAt == Date(timeIntervalSince1970: 1_793_905_251))
        #expect(snap.credits?.balance == Decimal(string: "12.50"))
    }

    @Test func rejectsMissingRateLimit() {
        #expect(throws: UsageError.unexpectedFormat("codex usage has no rate_limit")) {
            try CodexWhamUsageMapper.snapshot(from: Data("{}".utf8), fetchedAt: at)
        }
    }
}
