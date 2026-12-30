import Darwin
import Foundation

// Main-thread state. Keep account data in memory, separate from the local thread cache.
struct QuotaSync {
    private var remote = [Int: Quota]()
    private var retryAfter = Date.distantPast
    private var failures = 0
    private(set) var started: Date?
    private var failedAt: Date?

    func needsFallback(_ limits: [Int: Quota], now: Date) -> Bool {
        guard let failedAt else { return false }
        return [300, 10080].contains { span in
            guard let q = limits[span] else { return true }
            return q.at < failedAt || q.reset <= now
        }
    }

    func merged(with local: [Int: Quota]) -> [Int: Quota] {
        local.merging(remote) { $0.at >= $1.at ? $0 : $1 }
    }

    mutating func begin(_ limits: [Int: Quota], now: Date, opening: Bool, manual: Bool) -> Bool {
        guard started == nil else { return false }
        if !manual {
            guard now >= retryAfter else { return false }
            let stale = [300, 10080].contains { span in
                guard let q = limits[span], q.reset > now else { return true }
                return now.timeIntervalSince(q.at) >= (opening ? 45 : 300)
            }
            guard stale else { return false }
        }
        started = now
        return true
    }

    mutating func finish(_ values: [Int: Quota], now: Date) {
        let attempt = started ?? now
        started = nil
        let valid = values.filter { $0.value.reset > now }
        remote.merge(valid) { _, new in new }
        // A missing or just-expired window must not trigger a tight retry loop.
        failures = valid.count == 2 ? 0 : min(4, failures + 1)
        failedAt = failures == 0 ? nil : attempt
        retryAfter = now.addingTimeInterval([0.0, 15, 30, 60, 180][failures])
    }
}

enum CodexLimits {
    static let executable = URL(fileURLWithPath:
        "/Applications/ChatGPT.app/Contents/Resources/codex-cli/CodexCLI.app/Contents/MacOS/codex")

    static func parse(_ result: JSON, at: Date) -> [Int: Quota] {
        let groups = result["rateLimitsByLimitId"] as? JSON
        guard let limits = (groups?["codex"] ?? result["rateLimits"]) as? JSON,
            (limits["limitId"] as? String ?? "codex") == "codex"
        else { return [:] }
        var values = [Int: Quota]()
        for key in ["primary", "secondary"] {
            guard let item = limits[key] as? JSON,
                let span = item["windowDurationMins"] as? Int, span == 300 || span == 10080,
                let used = (item["usedPercent"] as? NSNumber)?.doubleValue, (0...100).contains(used),
                let stamp = (item["resetsAt"] as? NSNumber)?.doubleValue, stamp.isFinite,
                stamp > at.timeIntervalSince1970, stamp < 253402300800
            else { continue }
            values[span] = Quota(used: used, reset: Date(timeIntervalSince1970: stamp), at: at)
        }
        return values
    }

    // One short-lived stdio session. No shell, thread ID, prompts or credentials in the request.
    // Called on a separate utility queue, never on the UI or session-reader queue.
    static func read(at start: Date, binary: URL = executable, timeout: Double = 10) -> [Int: Quota] {
        let process = Process(), input = Pipe(), output = Pipe()
        process.executableURL = binary
        process.arguments = ["app-server", "--stdio", "-c", "analytics.enabled=false"]
        process.currentDirectoryURL = URL(fileURLWithPath: "/")
        process.environment = ProcessInfo.processInfo.environment.filter {
            ["HOME", "USER", "TMPDIR", "LANG", "PATH", "CODEX_HOME", "HTTPS_PROXY", "HTTP_PROXY",
             "ALL_PROXY", "NO_PROXY"].contains($0.key)
        }
        process.standardInput = input
        process.standardOutput = output
        process.standardError = FileHandle.nullDevice
        let writer = input.fileHandleForWriting, reader = output.fileHandleForReading
        guard fcntl(writer.fileDescriptor, F_SETNOSIGPIPE, 1) == 0 else { return [:] }
        do { try process.run() } catch { return [:] }
        defer {
            try? writer.close()
            try? reader.close()
            // EOF normally ends the server. Bound cleanup even on a hung CLI.
            for _ in 0..<20 where process.isRunning { usleep(10_000) }
            if process.isRunning { process.terminate() }
            for _ in 0..<20 where process.isRunning { usleep(10_000) }
            if process.isRunning { kill(process.processIdentifier, SIGKILL) }
        }
        let initialize = #"{"id":1,"method":"initialize","params":{"clientInfo":{"name":"context_viewer","version":"1.10.0"}}}"#
        let request = #"{"method":"initialized"}"# + "\n" + #"{"id":2,"method":"account/rateLimits/read"}"#
        let deadline = ProcessInfo.processInfo.systemUptime + timeout
        var descriptor = pollfd(fd: reader.fileDescriptor, events: Int16(POLLIN), revents: 0)
        var pending = Data(), initialized = false
        var buffer = [UInt8](repeating: 0, count: 8192)
        do {
            try writer.write(contentsOf: Data((initialize + "\n").utf8))
            while pending.count < 262144 {
                let left = deadline - ProcessInfo.processInfo.systemUptime
                guard left > 0 else { break }
                let ready = poll(&descriptor, 1, Int32(ceil(left * 1000)))
                if ready < 0 && errno == EINTR { continue }
                guard ready > 0 else { break }
                let count = Darwin.read(descriptor.fd, &buffer, 8192)
                if count < 0 && errno == EINTR { continue }
                guard count > 0 else { break }
                pending.append(contentsOf: buffer.prefix(count))
                while let newline = pending.firstIndex(of: 10) {
                    let line = pending[..<newline]
                    pending.removeSubrange(...newline)
                    guard let message = try JSONSerialization.jsonObject(with: line) as? JSON,
                        let id = message["id"] as? Int, message["method"] == nil
                    else { continue }
                    guard let result = message["result"] as? JSON else { return [:] }
                    if id == 1 && !initialized {
                        initialized = true
                        try writer.write(contentsOf: Data((request + "\n").utf8))
                    } else if id == 2 && initialized {
                        // Timestamp the start so a newer session event wins any race.
                        return parse(result, at: start)
                    }
                }
            }
        } catch { return [:] }
        return [:]
    }
}
