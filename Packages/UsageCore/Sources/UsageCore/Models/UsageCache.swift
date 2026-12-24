import Foundation

/// Snapshot written by the iPhone app and read by widgets. Kept independent of `UsageSnapshot`
/// so widgets never need the live provider stack.
public struct UsageCache: Codable, Sendable, Equatable {
    public var updatedAt: Date
    public var providers: [CachedProvider]

    public init(updatedAt: Date, providers: [CachedProvider]) {
        self.updatedAt = updatedAt
        self.providers = providers
    }

    public static let empty = UsageCache(updatedAt: .distantPast, providers: [])
}

public struct CachedProvider: Codable, Sendable, Equatable, Identifiable {
    public var id: ProviderID
    public var plan: String?
    public var error: String?
    public var windows: [CachedWindow]

    public init(id: ProviderID, plan: String?, error: String?, windows: [CachedWindow]) {
        self.id = id
        self.plan = plan
        self.error = error
        self.windows = windows
    }

    public var mostConstrained: CachedWindow? {
        windows.max { lhs, rhs in
            if lhs.limited != rhs.limited { return !lhs.limited && rhs.limited }
            return lhs.usedPercent < rhs.usedPercent
        }
    }
}

public struct CachedWindow: Codable, Sendable, Equatable {
    public var kind: String
    public var title: String
    public var usedPercent: Double
    public var resetsAt: Date?
    public var limited: Bool

    public init(kind: String, title: String, usedPercent: Double, resetsAt: Date?, limited: Bool) {
        self.kind = kind
        self.title = title
        self.usedPercent = usedPercent
        self.resetsAt = resetsAt
        self.limited = limited
    }

    public var fraction: Double { min(max(usedPercent / 100, 0), 1) }
}

public enum UsageCacheStore {
    public static let appGroupID = "group.io.github.vuxng.Agenty"
    public static let fileName = "usage-cache.json"

    /// App Group container when the entitlement is present; otherwise Application Support.
    public static func directory(fileManager: FileManager = .default) -> URL {
        if let group = fileManager.containerURL(forSecurityApplicationGroupIdentifier: appGroupID) {
            return group
        }
        let support = fileManager.urls(for: .applicationSupportDirectory, in: .userDomainMask).first
            ?? fileManager.temporaryDirectory
        let folder = support.appending(path: "Agenty", directoryHint: .isDirectory)
        try? fileManager.createDirectory(at: folder, withIntermediateDirectories: true)
        return folder
    }

    public static func fileURL(fileManager: FileManager = .default) -> URL {
        directory(fileManager: fileManager).appending(path: fileName)
    }

    public static func load(fileManager: FileManager = .default) -> UsageCache {
        let url = fileURL(fileManager: fileManager)
        guard let data = try? Data(contentsOf: url),
              let cache = try? JSONDecoder().decode(UsageCache.self, from: data) else {
            return .empty
        }
        return cache
    }

    public static func save(_ cache: UsageCache, fileManager: FileManager = .default) {
        let url = fileURL(fileManager: fileManager)
        try? fileManager.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        guard let data = try? JSONEncoder().encode(cache) else { return }
        try? data.write(to: url, options: .atomic)
    }
}
