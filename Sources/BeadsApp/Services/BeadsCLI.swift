//  beads-mac — a native macOS app for managing beads issues.
//  Copyright (C) 2026 Syed Tayyab Ul Mazhar
//
//  This program is free software: you can redistribute it and/or modify it under
//  the terms of the GNU General Public License as published by the Free Software
//  Foundation, either version 3 of the License, or (at your option) any later
//  version. This program is distributed WITHOUT ANY WARRANTY; see the LICENSE
//  file, or <https://www.gnu.org/licenses/>, for details.

import Foundation

struct BeadsError: LocalizedError {
    let command: String
    let status: Int32
    let message: String
    var errorDescription: String? {
        message.isEmpty ? "`\(command)` exited with status \(status)." : message
    }
}

/// Runs the `bd` binary. Every call passes `-C <workspace>` so the app never depends on
/// its own working directory, and `--json` wherever bd offers it.
actor BeadsCLI {
    private let executable: URL
    private var workspace: URL

    static let searchPaths = [
        "~/.local/bin/bd", "/opt/homebrew/bin/bd", "/usr/local/bin/bd", "/usr/bin/bd",
    ]

    /// bd is commonly installed somewhere that is not on a GUI app's PATH, so look in the
    /// usual places before falling back to a login shell's own lookup.
    static func locate() -> URL? {
        let fm = FileManager.default
        for p in searchPaths {
            let path = NSString(string: p).expandingTildeInPath
            if fm.isExecutableFile(atPath: path) { return URL(fileURLWithPath: path) }
        }
        let shell = Process()
        shell.executableURL = URL(fileURLWithPath: "/bin/zsh")
        shell.arguments = ["-lc", "command -v bd"]
        let pipe = Pipe()
        shell.standardOutput = pipe
        shell.standardError = FileHandle.nullDevice
        guard (try? shell.run()) != nil else { return nil }
        let data = (try? pipe.fileHandleForReading.readToEnd()) ?? Data()
        shell.waitUntilExit()
        let found = String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !found.isEmpty, fm.isExecutableFile(atPath: found) else { return nil }
        return URL(fileURLWithPath: found)
    }

    init(executable: URL, workspace: URL) {
        self.executable = executable
        self.workspace = workspace
    }

    func setWorkspace(_ url: URL) { workspace = url }
    var currentWorkspace: URL { workspace }

    @discardableResult
    func run(_ arguments: [String]) async throws -> Data {
        let args = ["-C", workspace.path] + arguments
        let process = Process()
        process.executableURL = executable
        process.arguments = args
        let out = Pipe(), err = Pipe()
        process.standardOutput = out
        process.standardError = err
        process.standardInput = FileHandle.nullDevice

        /* A full dump is well over the 64KB pipe buffer, so both pipes must be drained
           while the child is still running or it blocks on write and never exits. */
        let sink = OutputSink()
        out.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil } else { sink.appendOut(d) }
        }
        err.fileHandleForReading.readabilityHandler = { h in
            let d = h.availableData
            if d.isEmpty { h.readabilityHandler = nil } else { sink.appendErr(d) }
        }

        try await withCheckedThrowingContinuation { (k: CheckedContinuation<Void, Error>) in
            process.terminationHandler = { _ in k.resume() }
            do { try process.run() } catch {
                process.terminationHandler = nil
                k.resume(throwing: error)
            }
        }

        out.fileHandleForReading.readabilityHandler = nil
        err.fileHandleForReading.readabilityHandler = nil
        sink.appendOut((try? out.fileHandleForReading.readToEnd()) ?? Data())
        sink.appendErr((try? err.fileHandleForReading.readToEnd()) ?? Data())

        guard process.terminationStatus == 0 else {
            throw BeadsError(
                command: (["bd"] + args).joined(separator: " "),
                status: process.terminationStatus,
                message: String(decoding: sink.errData, as: UTF8.self)
                    .trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return sink.outData
    }

    func runJSON<T: Decodable>(_ type: T.Type, _ arguments: [String]) async throws -> T {
        let data = try await run(arguments + ["--json"])
        return try JSONDecoder().decode(T.self, from: data)
    }

    func runText(_ arguments: [String]) async throws -> String {
        String(decoding: try await run(arguments), as: UTF8.self)
    }
}

private final class OutputSink: @unchecked Sendable {
    private let lock = NSLock()
    private var outBuffer = Data()
    private var errBuffer = Data()

    func appendOut(_ d: Data) { lock.lock(); outBuffer.append(d); lock.unlock() }
    func appendErr(_ d: Data) { lock.lock(); errBuffer.append(d); lock.unlock() }
    var outData: Data { lock.lock(); defer { lock.unlock() }; return outBuffer }
    var errData: Data { lock.lock(); defer { lock.unlock() }; return errBuffer }
}
