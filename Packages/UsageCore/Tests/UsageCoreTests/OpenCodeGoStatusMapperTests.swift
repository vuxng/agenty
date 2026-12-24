import Foundation
import Testing
@testable import UsageCore

@Suite struct OpenCodeGoStatusMapperTests {
    let at = Date(timeIntervalSince1970: 1_790_000_000)

    @Test func mapsConsoleMetersAndMonthFallback() throws {
        let snap = try OpenCodeGoStatusMapper.snapshot(from: fixture("opencode-go-status"), fetchedAt: at, workspaceName: "Example")
        #expect(snap.plan == "Go")
        #expect(snap.accountEmail == "Example")
        #expect(snap.windows.map(\.kind) == [.session5h, .weekly, .monthly])
        #expect(snap.windows[0].usedPercent == 24)
        #expect(snap.windows[1].usedPercent == 40)
        #expect(snap.windows[2].usedPercent == 37.5)
        #expect(snap.windows[2].resetsAt == parseISO8601("2027-01-15T00:00:00Z"))
    }

    @Test func mapsUsageAPIPercents() throws {
        let json = """
        {"usage":{"rolling":{"status":"ok","percent":30,"resetsAt":"2026-11-21T15:00:00.000Z"},
        "weekly":{"status":"rate-limited","percent":100,"resetsAt":"2026-11-23T00:00:00.000Z"},
        "monthly":{"status":"ok","percent":50,"resetsAt":"2026-12-01T00:00:00.000Z"}}}
        """
        let snap = try OpenCodeGoStatusMapper.snapshotFromUsageAPI(from: Data(json.utf8), fetchedAt: at)
        #expect(snap.windows.map(\.usedPercent) == [30, 100, 50])
        #expect(snap.windows[1].limited)
    }
}
