import Foundation
import Testing
@testable import UsageCore

@Suite struct UsageCacheStoreTests {
    @Test func roundTripUsesFallbackDirectory() throws {
        let folder = FileManager.default.temporaryDirectory.appending(path: "agenty-cache-\(UUID().uuidString)")
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: folder) }

        let cache = UsageCache(
            updatedAt: Date(timeIntervalSince1970: 1_790_000_000),
            providers: [
                CachedProvider(id: .claude, plan: "Max", error: nil, windows: [
                    CachedWindow(kind: "session5h", title: "5-hour session", usedPercent: 42, resetsAt: nil, limited: false),
                ]),
            ]
        )
        let url = folder.appending(path: UsageCacheStore.fileName)
        try JSONEncoder().encode(cache).write(to: url)
        let loaded = try JSONDecoder().decode(UsageCache.self, from: Data(contentsOf: url))
        #expect(loaded == cache)
        #expect(loaded.providers[0].mostConstrained?.usedPercent == 42)
    }
}
