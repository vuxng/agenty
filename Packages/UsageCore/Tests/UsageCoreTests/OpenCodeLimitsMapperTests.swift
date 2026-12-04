import Foundation
import Testing
@testable import UsageCore

@Suite struct OpenCodeLimitsMapperTests {
    private let at = Date(timeIntervalSince1970: 1_000)

    private func map(_ json: String) throws(UsageError) -> UsageSnapshot {
        try OpenCodeLimitsMapper.snapshot(from: Data(json.utf8), fetchedAt: at)
    }

    @Test func completeZeroUsageIsReal() throws {
        let snap = try OpenCodeLimitsMapper.snapshot(from: fixture("opencode-go"), fetchedAt: at)
        #expect(snap.provider == .opencode)
        #expect(snap.fetchedAt == at)
        #expect(snap.plan == "Go")
        #expect(snap.accountEmail == "Example")
        #expect(snap.credits == nil)
        #expect(snap.windows == [
            UsageWindow(kind: .session5h, usedPercent: 0, resetsAt: Date(timeIntervalSince1970: 1_796_444_244.409)),
            UsageWindow(kind: .weekly, usedPercent: 0, resetsAt: Date(timeIntervalSince1970: 1_796_601_600)),
            UsageWindow(kind: .monthly, usedPercent: 0, resetsAt: Date(timeIntervalSince1970: 1_798_944_050)),
        ])
    }

    @Test(arguments: [82.5, 100.4, 1000])
    func preservesFractionalPercentAndLimitedFlag(percent: Double) throws {
        let json = String(decoding: try fixture("opencode-go"), as: UTF8.self)
            .replacingOccurrences(of: #""percent": 0, "limited": false, "resetsAt": 1796444244409"#,
                                  with: #""percent": \#(percent), "limited": true, "resetsAt": 1796444244409"#)
        let snap = try map(json)
        #expect(snap.windows.first == UsageWindow(kind: .session5h, usedPercent: percent,
            resetsAt: Date(timeIntervalSince1970: 1_796_444_244.409), limited: true))
    }

    @Test(arguments: [
        (#"{"data":null}"#, UsageError.notLoggedIn),
        (#"{"data":{"workspace":{"id":"wrk_x","name":"Example","usageURL":"https://opencode.ai/workspace/x/go"},"budgets":[]}}"#,
         UsageError.noPlan),
        (#"{"data":{"workspace":{"id":"wrk_x","name":"Example","usageURL":"https://opencode.ai/workspace/x/go"},"go":null,"budgets":[]}}"#,
         UsageError.noPlan),
    ])
    func distinguishesMissingLoginFromMissingPlan(json: String, error: UsageError) {
        #expect(throws: error) { try map(json) }
    }

    @Test(arguments: [
        ("data", "other"),
        ("rolling", "other"),
        ("\"percent\": 0", "\"percent\": \"0\""),
        ("\"percent\": 0", "\"percent\": 1000.1"),
        ("\"percent\": 0", "\"percent\": -0.1"),
        ("\"percent\": 0", "\"percent\": 1e400"),
        ("1796444244409", "\"yesterday\""),
        ("\"limited\": false", "\"limited\": 0"),
    ])
    func rejectsMalformedPayloads(old: String, new: String) throws {
        let json = String(decoding: try fixture("opencode-go"), as: UTF8.self)
            .replacingOccurrences(of: old, with: new)
        #expect(throws: UsageError.unexpectedFormat("invalid OpenCode Go usage response")) { try map(json) }
    }
}
