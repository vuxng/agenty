#if os(macOS)
import Foundation
import Synchronization

/// Asks the local CLI for Go limits. OpenCode owns sign-in and its background service.
public struct OpenCodeProvider: UsageProvider {
    public let id: ProviderID = .opencode
    public let minimumInterval: Duration = .seconds(300)

    private let locator: CLILocator
    private let pathOverride: @Sendable () -> String?
    private let runner: any ProcessRunner
    private let home: URL
    private let timeout: Duration
    private let now: @Sendable () -> Date

    public init(
        locator: CLILocator,
        pathOverride: @escaping @Sendable () -> String?,
        runner: any ProcessRunner,
        home: URL = FileManager.default.homeDirectoryForCurrentUser,
        timeout: Duration = .seconds(15),
        now: @escaping @Sendable () -> Date = { Date() }
    ) {
        self.locator = locator
        self.pathOverride = pathOverride
        self.runner = runner
        self.home = home
        self.timeout = timeout
        self.now = now
    }

    public func fetch() async throws(UsageError) -> UsageSnapshot {
        guard !Task.isCancelled else { throw .network(retryAfter: nil) }
        guard let executable = await locator.locate("opencode", override: pathOverride()) else {
            throw Task.isCancelled ? .network(retryAfter: nil) : .cliNotFound
        }
        let environment = ["PATH": CodexProvider.searchPath(executable: executable, home: home)]
        let fetchedAt = now()
        do {
            return try await withTimeout(timeout) {
                let result = try await run(executable, ["api", "get", "/api/experimental/usage/limits"], environment)
                if result.success {
                    return try OpenCodeLimitsMapper.snapshot(from: result.output, fetchedAt: fetchedAt)
                }
                if let error = try? JSONDecoder().decode(JSONValue.self, from: result.output),
                   error["_tag"] == .string("ServiceUnavailableError") {
                    if error["message"] == .string("Reconnect OpenCode Console to continue.") {
                        throw UsageError.notLoggedIn
                    }
                    throw UsageError.network(retryAfter: nil)
                }
                if result.output.allSatisfy({ $0 == 10 || $0 == 13 || $0 == 32 || $0 == 9 }) {
                    let version = try? await run(executable, ["--version"], environment)
                    try Task.checkCancellation()
                    if let version, version.success, Self.isTooOld(version.output) {
                        throw UsageError.cliTooOld
                    }
                }
                throw UsageError.cliNoAnswer
            }
        } catch {
            if Task.isCancelled || error is TimeoutError || error is CancellationError {
                throw .network(retryAfter: nil)
            }
            throw (error as? UsageError) ?? .cliNoAnswer
        }
    }

    private func run(_ executable: URL, _ arguments: [String], _ environment: [String: String])
        async throws -> (output: Data, success: Bool) {
        // The runner throws on a failed exit after the body returns. Keep the error body.
        let output = Mutex<Data?>(nil)
        do {
            try Task.checkCancellation()
            try await runner.run(executable: executable, arguments: arguments, environment: environment,
                                 workingDirectory: home, requireSuccessfulExit: true) { channel in
                output.withLock { $0 = Data() }
                try await channel.finishInput()
                var data = Data()
                while let line = try await channel.receive() {
                    try Task.checkCancellation()
                    guard data.count + line.utf8.count < 16 * 1024 * 1024 else {
                        throw UsageError.unexpectedFormat("OpenCode Go usage response is too large")
                    }
                    data.append(contentsOf: line.utf8)
                    data.append(10)
                }
                output.withLock { $0 = data }
            }
            try Task.checkCancellation()
            return (output.withLock { $0 } ?? Data(), true)
        } catch is ProcessRunnerError {
            try Task.checkCancellation()
            return (output.withLock { $0 } ?? Data(), false)
        } catch {
            try Task.checkCancellation()
            if error is CancellationError { throw error }
            if output.withLock({ $0 == nil }) { throw UsageError.cliNotFound }
            throw (error as? UsageError) ?? .cliNoAnswer
        }
    }

    private static func isTooOld(_ output: Data) -> Bool {
        let version = String(decoding: output, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard let match = version.wholeMatch(of: /(?:opencode[ \t]+)?([0-9]+)\.([0-9]+)\.([0-9]+)(-[0-9A-Za-z.-]+)?(?:\+[0-9A-Za-z.-]+)?/),
              let major = Int(match.1), let minor = Int(match.2), let patch = Int(match.3) else { return false }
        return major < 2 || (major == 2 && (minor < 2 || (minor == 2 && patch == 0 && match.4 != nil)))
    }
}
#endif
