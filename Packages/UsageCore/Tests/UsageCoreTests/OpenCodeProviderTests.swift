import Foundation
import Testing
@testable import UsageCore

@Suite struct OpenCodeProviderTests {
    private let home = URL(filePath: "/Users/test")
    private static let path = "/Users/test/.opencode/bin/opencode"
    private static let limits = ["api", "get", "/api/experimental/usage/limits"]

    private func provider(_ runner: FakeProcessRunner, found: Bool = true, timeout: Duration = .seconds(5))
        -> OpenCodeProvider {
        let locator = CLILocator(home: home, probe: FakeProbe(executables: found ? [Self.path] : []),
                                 shell: FakeShell(result: nil))
        return OpenCodeProvider(locator: locator, pathOverride: { nil }, runner: runner, home: home,
                                timeout: timeout, now: { Date(timeIntervalSince1970: 7) })
    }

    @Test func fetchesLimitsUsingHomeAndSearchPath() async throws {
        let json = String(decoding: try fixture("opencode-go"), as: UTF8.self)
        let channel = ScriptedChannel(lines: json.components(separatedBy: .newlines))
        let runner = FakeProcessRunner(channel: channel)
        let provider = provider(runner)
        let snap = try await provider.fetch()
        #expect(snap.provider == .opencode)
        #expect(snap.fetchedAt == Date(timeIntervalSince1970: 7))
        #expect(snap.windows.count == 3)
        #expect(provider.id == .opencode)
        #expect(provider.minimumInterval == .seconds(300))
        let executable = URL(filePath: Self.path)
        #expect(runner.executable == executable)
        #expect(runner.arguments == Self.limits)
        #expect(runner.workingDirectory == home)
        #expect(runner.environment == ["PATH": CodexProvider.searchPath(executable: executable, home: home)])
        #expect(runner.runCount == 1)
        #expect(channel.inputFinished)
    }

    @Test(arguments: [
        ("2.1.99", 0, UsageError.cliTooOld),
        ("opencode 2.2.0", 0, UsageError.cliNoAnswer),
        ("2.10.0", 0, UsageError.cliNoAnswer),
        ("2.2.0-beta.1", 0, UsageError.cliTooOld),
        ("junk", 0, UsageError.cliNoAnswer),
        ("2.1.99", 1, UsageError.cliNoAnswer),
    ] as [(String, Int32, UsageError)])
    func probesVersionOnlyAfterEmptyFailure(version: String, versionExit: Int32, expected: UsageError) async {
        let runner = FakeProcessRunner(channel: ScriptedChannel(lines: []),
            responses: [["--version"]: (ScriptedChannel(lines: [version]), versionExit)])
        runner.exitCode = 1
        await #expect(throws: expected) { try await provider(runner).fetch() }
        #expect(runner.runCount == 2)
        #expect(runner.arguments == ["--version"])
        #expect(runner.workingDirectory == home)
    }

    @Test(arguments: [true, false])
    func decodesServiceUnavailableEvenOnFailedExit(reconnect: Bool) async throws {
        var json = String(decoding: try fixture("opencode-unavailable"), as: UTF8.self)
        if !reconnect {
            json = json.replacingOccurrences(of: "Reconnect OpenCode Console to continue.", with: "Try again later.")
        }
        let runner = FakeProcessRunner(channel: ScriptedChannel(lines: [json]))
        runner.exitCode = 1
        await #expect(throws: reconnect ? UsageError.notLoggedIn : .network(retryAfter: nil)) {
            try await provider(runner).fetch()
        }
        #expect(runner.runCount == 1)
    }

    @Test func successfulExitWithGarbageIsUnexpectedFormat() async {
        let runner = FakeProcessRunner(channel: ScriptedChannel(lines: ["garbage"]))
        await #expect(throws: UsageError.unexpectedFormat("invalid OpenCode Go usage response")) {
            try await provider(runner).fetch()
        }
    }

    @Test func failedExitWithOtherOutputIsCliNoAnswer() async {
        let runner = FakeProcessRunner(channel: ScriptedChannel(lines: ["garbage"]))
        runner.exitCode = 1
        await #expect(throws: UsageError.cliNoAnswer) { try await provider(runner).fetch() }
        #expect(runner.runCount == 1)
    }

    @Test func missingOrUnlaunchableCLIIsCliNotFound() async {
        let runner = FakeProcessRunner(channel: ScriptedChannel(lines: []))
        await #expect(throws: UsageError.cliNotFound) { try await provider(runner, found: false).fetch() }
        #expect(runner.runCount == 0)
        runner.launchError = POSIXError(.ENOENT)
        await #expect(throws: UsageError.cliNotFound) { try await provider(runner).fetch() }
        #expect(runner.runCount == 1)
    }

    @Test func timeoutIsNetwork() async {
        let channel = ScriptedChannel(lines: [])
        channel.hangsWhenEmpty = true
        let runner = FakeProcessRunner(channel: channel)
        await #expect(throws: UsageError.network(retryAfter: nil)) {
            try await provider(runner, timeout: .milliseconds(25)).fetch()
        }
    }

    @Test func cancellationIsNetwork() async throws {
        let (started, signal) = StubProvider.makeGate()
        let channel = ScriptedChannel(lines: [], onHangingRead: { signal.yield(()) })
        channel.hangsWhenEmpty = true
        let p = provider(FakeProcessRunner(channel: channel))
        let task = Task { try await p.fetch() }
        defer { task.cancel() }
        let reading = try await withTimeout(.seconds(5)) {
            var reads = started.makeAsyncIterator()
            return await reads.next() != nil
        }
        try #require(reading)
        task.cancel()
        await #expect(throws: UsageError.network(retryAfter: nil)) { try await task.value }
        #expect(channel.didEndHangingRead)
    }
}
