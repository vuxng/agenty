#if os(macOS)
import Foundation

/// A line-oriented duplex channel to a child process. `receive()` returns `nil` at EOF.
public protocol LineChannel: AnyObject, Sendable {
    func send(_ line: String) async throws
    func receive() async throws -> String?
    func finishInput() async throws
}

public protocol ProcessRunner: Sendable {
    /// `environment` holds variables added on top of the inherited environment.
    func run<R: Sendable>(
        executable: URL,
        arguments: [String],
        environment: [String: String],
        body: @Sendable (any LineChannel) async throws -> R
    ) async throws -> R

    /// When requested, throws `ProcessRunnerError.unsuccessfulExit(code:)` after unsuccessful termination.
    /// The code is the normal exit status, or `nil` if a signal terminated the process.
    func run<R: Sendable>(
        executable: URL,
        arguments: [String],
        environment: [String: String],
        workingDirectory: URL?,
        requireSuccessfulExit: Bool,
        body: @Sendable (any LineChannel) async throws -> R
    ) async throws -> R
}

public extension ProcessRunner {
    func run<R: Sendable>(
        executable: URL,
        arguments: [String],
        environment: [String: String],
        requireSuccessfulExit: Bool,
        body: @Sendable (any LineChannel) async throws -> R
    ) async throws -> R {
        try await run(executable: executable, arguments: arguments, environment: environment,
                      workingDirectory: nil, requireSuccessfulExit: requireSuccessfulExit, body: body)
    }
}

public enum ProcessRunnerError: Error, Sendable, Equatable {
    case unsuccessfulExit(code: Int32?)
}
#endif
