import Foundation
import SQLite3

// All fixtures live under a fresh temporary directory. Only --integration
// opts into reading the local Codex index and session statistics.
@main
struct Checks {
    static let first = "11111111-1111-1111-1111-111111111111"
    static let second = "22222222-2222-2222-2222-222222222222"
    static let calendar = Calendar.current
    static let today = calendar.startOfDay(for: Date())
    static let formatter = ISO8601DateFormatter()

    static func time(_ i: Int, day: Int = 0) -> String {
        let midnight = calendar.date(byAdding: .day, value: day, to: today)!
        return formatter.string(from: midnight.addingTimeInterval(TimeInterval(i + 3600)))
    }

    static func event(_ i: Int, day: Int = 0, counter: Int? = nil, used: Int = 10) -> String {
        """
        {"timestamp":"\(time(i, day: day))","type":"event_msg","payload":{"type":"token_count","info":{"total_token_usage":{"total_tokens":\(counter ?? i)},"last_token_usage":{"input_tokens":100,"output_tokens":10,"cached_input_tokens":75,"total_tokens":110},"model_context_window":220},"rate_limits":{"secondary":{"window_minutes":300,"used_percent":\(used),"resets_at":1}}}}
        """
    }

    static func write(_ text: String, to file: URL) throws {
        try Data(text.utf8).write(to: file, options: .atomic)
    }

    static func append(_ text: String, to file: URL) throws {
        let handle = try FileHandle(forWritingTo: file)
        defer { try? handle.close() }
        try handle.seekToEnd()
        try handle.write(contentsOf: Data(text.utf8))
    }

    static func runSQL(_ db: OpaquePointer?, _ query: String) {
        if sqlite3_exec(db, query, nil, nil, nil) != SQLITE_OK {
            fatalError(String(cString: sqlite3_errmsg(db)))
        }
    }

    static func testTail(_ file: URL) throws {
        let t = Tail()
        try write(String(repeating: "x", count: 270000), to: file)
        try t.refresh(file.path)
        try append(event(1) + "\n" + event(2), to: file)
        try t.refresh(file.path)
        precondition(t.samples.isEmpty)
        try append("\n" + event(3, counter: 2, used: 11) + "\n", to: file)
        try t.refresh(file.path)
        precondition(t.samples.count == 1 && t.samples[0].occupancy == 50 && t.samples[0].rate == 75)
        precondition(t.limits[300]?.used == 11 && t.limits[300]?.remaining == nil)
        let compact =
            #"{"timestamp":"\#(time(4))","type":"event_msg","payload":{"type":"context_compacted"}}"#
        try append(compact + "\n", to: file)
        try t.refresh(file.path)
        precondition(t.compacted)
        try append(event(5) + "\n", to: file)
        try t.refresh(file.path)
        precondition(!t.compacted && t.samples.count == 2)

        let h = try FileHandle(forWritingTo: file)
        try h.truncate(atOffset: 0)
        try h.close()
        try t.refresh(file.path)
        precondition(t.samples.isEmpty && t.limits.isEmpty && t.totals.isEmpty)
        try write(event(6) + "\n", to: file)
        try t.refresh(file.path)
        try write(event(7) + "\n", to: file)
        try t.refresh(file.path)
        precondition(t.samples.count == 1 && t.samples[0].cumulative == 7)
    }

    static func testReader(_ root: URL) throws {
        let dir = root.appendingPathComponent("sessions")
        let logs = root.appendingPathComponent("logs")
        let df = DateFormatter()
        df.locale = Locale(identifier: "en_US_POSIX")
        df.dateFormat = "yyyy/MM/dd"
        let logDir = logs.appendingPathComponent(df.string(from: Date()))
        for folder in [dir, logDir] {
            try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        }
        let a = dir.appendingPathComponent("a.jsonl")
        let b = dir.appendingPathComponent("b.jsonl")
        let log = logDir.appendingPathComponent("demo-t0-1.log")
        let lines = (1...40).map { event($0) }.joined(separator: "\n")
        try write(event(99, day: -7) + "\n" + event(100, day: -6) + "\n" + lines + "\n", to: a)
        try write(event(50, used: 20) + "\n", to: b)
        try write("\(time(1)) ownerRoutePath=/local/\(second)\n", to: log)
        let path = root.appendingPathComponent("state_8.sqlite")
        var db: OpaquePointer?
        let status = sqlite3_open(path.path, &db)
        precondition(status == SQLITE_OK)
        defer { sqlite3_close(db) }
        let p = a.path.replacingOccurrences(of: "'", with: "''")
        let q = b.path.replacingOccurrences(of: "'", with: "''")
        runSQL(
            db,
            """
            PRAGMA journal_mode=WAL;
            CREATE TABLE threads(id TEXT PRIMARY KEY, title TEXT, name TEXT, rollout_path TEXT,
                                 updated_at INTEGER, archived INTEGER, agent_path TEXT);
            INSERT INTO threads VALUES
            ('\(first)','old','First','\(p)',2,0,NULL),
            ('\(second)','Second',NULL,'\(q)',1,0,NULL),
            ('hidden','not included',NULL,'\(q)',3,1,NULL),
            ('child','not included',NULL,'\(q)',4,0,'agent');
            """)
        let reader = Reader(root: root, logs: logs)
        let auto = reader.load(pin: "")
        precondition(
            auto.chat?.id == second && auto.mode == L("跟随会话", "Following session") && auto.chats.count == 2)
        precondition(auto == reader.load(pin: ""))
        try append("\(time(2)) ownerRoutePath=/local/\(first)\n", to: log)
        precondition(reader.load(pin: "").chat?.id == first)
        let pinned = reader.load(pin: first, title: "Second")
        precondition(pinned.mode == L("已锁定", "Pinned") && pinned.chat?.id == first)
        precondition(pinned.samples.count == 24 && pinned.samples.first?.cumulative == 17)
        precondition(pinned.days == [110, 0, 0, 0, 0, 0, 4510])
        precondition(pinned.dailyOutput == [10, 0, 0, 0, 0, 0, 410])
        precondition(pinned.limits[300]?.used == 20)
        precondition(reader.load(pin: "", title: "Second").chat?.id == second)
        precondition(reader.load(pin: first) == pinned)

        try append(event(60, used: 30) + "\n", to: a)
        let newer = reader.load(pin: second)
        precondition(newer.dailyOutput.last == 420)
        precondition(newer.days.last == 4620 && newer.limits[300]?.used == 30)
        precondition(reader.load(pin: first).samples.last?.cumulative == 60)
        runSQL(db, "UPDATE threads SET archived=1 WHERE id='\(second)'")
        let active = reader.load(pin: first)
        precondition(active.chats.count == 1 && active.days.last == 4510)

        if let executable = zstdExecutable {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: executable)
            proc.arguments = ["-q", "--", a.path]
            try proc.run()
            proc.waitUntilExit()
            precondition(proc.terminationStatus == 0)
            try FileManager.default.removeItem(at: a)
            precondition(reader.load(pin: first) == active)
            precondition(reader.load(pin: first) == active)
            print("PASS compressed session")
        } else {
            print("SKIP compressed fixture: zstd unavailable")
        }
        // A later state schema without optional fields is still readable.
        var next: OpaquePointer?
        let opened = sqlite3_open(root.appendingPathComponent("state_10.sqlite").path, &next)
        precondition(opened == SQLITE_OK)
        runSQL(
            next,
            """
            CREATE TABLE threads(id TEXT, rollout_path TEXT, title TEXT);
            INSERT INTO threads VALUES ('\(second)','\(q)','Second');
            """)
        sqlite3_close(next)
        let migrated = reader.load(pin: "")
        precondition(migrated.chats.count == 1 && migrated.chat?.id == second && migrated.samples.count == 1)
    }

    // Local, deterministic workload. Times measure data retrieval only, not
    // window discovery, mouse handling, SwiftUI rendering or system animations.
    static func benchmark(_ root: URL) throws {
        let sessions = root.appendingPathComponent("sessions")
        try FileManager.default.createDirectory(at: sessions, withIntermediateDirectories: true)
        let threads = 32
        let requests = 250
        let iterations = 500
        let filler = String(repeating: "x", count: 4096)
        let lines = (1...requests).map { n in
            #"{"type":"test","payload":"\#(filler)"}"# + "\n" + event(n) + "\n"
        }.joined()
        var db: OpaquePointer?
        let status = sqlite3_open(root.appendingPathComponent("state_5.sqlite").path, &db)
        precondition(status == SQLITE_OK)
        defer { sqlite3_close(db) }
        runSQL(
            db,
            "CREATE TABLE threads(id TEXT PRIMARY KEY, title TEXT, rollout_path TEXT, updated_at INTEGER); BEGIN;"
        )
        for i in 0..<threads {
            let file = sessions.appendingPathComponent("bench-\(i).jsonl")
            try write(lines, to: file)
            let path = file.path.replacingOccurrences(of: "'", with: "''")
            runSQL(db, "INSERT INTO threads VALUES ('\(i)','Test \(i)','\(path)',\(i))")
        }
        runSQL(db, "COMMIT")
        let reader = Reader(root: root, logs: root.appendingPathComponent("logs"))
        let start = DispatchTime.now().uptimeNanoseconds
        let initial = reader.load(pin: "", title: "Test 0")
        let cold = Double(DispatchTime.now().uptimeNanoseconds - start) / 1e6
        precondition(initial.samples.count == 24 && initial.days.last == threads * requests * 110)
        var timings = [Double]()
        for i in 1...iterations {
            let id = String(i % threads)
            let began = DispatchTime.now().uptimeNanoseconds
            let result = reader.load(pin: "", title: "Test " + id)
            timings.append(Double(DispatchTime.now().uptimeNanoseconds - began) / 1e6)
            precondition(result.chat?.id == id && result.days == initial.days)
        }
        timings.sort()
        print(
            "Reader.load only: \(threads) threads, \(threads * requests) requests, \(iterations) title switches"
        )
        print(
            String(
                format: "First load %.2f ms, warm P50 %.3f ms, P95 %.3f ms",
                cold, timings[iterations / 2 - 1], timings[iterations * 95 / 100 - 1]))
    }

    static func testQuotaSync(_ root: URL) throws {
        let now = Date(timeIntervalSince1970: 1_798_356_486)
        let stale = now.addingTimeInterval(-45_000)
        let old = [
            300: Quota(used: 100, reset: now.addingTimeInterval(-32_000), at: stale),
            10080: Quota(used: 37, reset: now.addingTimeInterval(510_000), at: stale),
        ]
        let snapshot: JSON = [
            "limitId": "codex",
            "primary": ["windowDurationMins": 300, "usedPercent": 0, "resetsAt": 1_798_374_486],
            "secondary": ["windowDurationMins": 10080, "usedPercent": 0, "resetsAt": 1_798_961_286]
        ]
        let other: JSON = ["limitId": "premium", "primary": snapshot["primary"]!]
        let result: JSON = ["rateLimits": other, "rateLimitsByLimitId": ["codex": snapshot]]
        let new = CodexLimits.parse(result, at: now)
        precondition(new.count == 2 && new[300]?.used == 0 && new[10080]?.used == 0)
        precondition(CodexLimits.parse(["rateLimits": other], at: now).isEmpty)
        precondition(CodexLimits.parse(["rateLimits": snapshot], at: now) == new)
        precondition(CodexLimits.parse(result, at: now.addingTimeInterval(18_000)).count == 1)
        var sync = QuotaSync()
        precondition(sync.begin(old, now: now, opening: true, manual: false))
        precondition(!sync.begin(old, now: now, opening: true, manual: true))
        sync.finish(new, now: now.addingTimeInterval(1))
        precondition(sync.merged(with: old) == new)
        precondition(!sync.begin(new, now: now.addingTimeInterval(25), opening: true, manual: false))
        var recent = new
        recent[300] = Quota(used: 4, reset: new[300]!.reset, at: now.addingTimeInterval(0.5))
        precondition(sync.merged(with: recent) == recent)
        precondition(sync.begin(new, now: now.addingTimeInterval(46), opening: true, manual: false))
        sync.finish([:], now: now.addingTimeInterval(47))
        precondition(sync.merged(with: old) == new && sync.needsFallback(new, now: now.addingTimeInterval(48)))
        precondition(!sync.begin(old, now: now.addingTimeInterval(50), opening: true, manual: false))
        precondition(sync.begin(old, now: now.addingTimeInterval(50), opening: false, manual: true))
        sync.finish(new, now: now.addingTimeInterval(51))
        var expiring = new
        expiring[300]?.reset = now.addingTimeInterval(52)
        precondition(sync.begin(expiring, now: now.addingTimeInterval(52), opening: false, manual: false))
        // Exercise the stdio handshake with a local fixture. Never start Codex in offline tests.
        let stub = root.appendingPathComponent("quota-stub")
        func install(_ body: String) throws {
            try write("#!/bin/sh\n" + body + "\n", to: stub)
            try FileManager.default.setAttributes([.posixPermissions: 0o700], ofItemAtPath: stub.path)
        }
        let reply = String(decoding: try JSONSerialization.data(withJSONObject: result), as: UTF8.self)
        try install("""
            read init
            echo '{"id":1,"result":{}}'
            read ready
            read query
            test "$query" = '{"id":2,"method":"account/rateLimits/read"}' || exit 1
            echo '{"method":"ignore"}'
            echo '{"id":2,"result":\(reply)}'
            """)
        precondition(CodexLimits.read(at: now, binary: stub) == new)
        try install("echo '{'; exec /bin/sleep 6")
        let before = Date()
        precondition(CodexLimits.read(at: now, binary: stub, timeout: 0.1).isEmpty)
        precondition(Date().timeIntervalSince(before) < 2)
        try install("exit 1")
        precondition(CodexLimits.read(at: now, binary: stub).isEmpty)
        print("PASS quota reset, race, cooldown, fallback, CLI protocol and timeout")
    }

    static func main() throws {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: root) }
        try testTail(root.appendingPathComponent("stream.jsonl"))
        try testReader(root)
        try testQuotaSync(root)
        print("PASS offline data tests")
        if CommandLine.arguments.contains("--benchmark") {
            try benchmark(root.appendingPathComponent("benchmark"))
        }
        if CommandLine.arguments.contains("--integration") {
            let reader = Reader()
            let auto = reader.load(pin: "")
            guard let id = ProcessInfo.processInfo.environment["CODEX_THREAD_ID"] ?? auto.chat?.id else {
                fatalError("No local session available")
            }
            let locked = reader.load(pin: id)
            precondition(locked.chat?.id == id && locked.mode == L("已锁定", "Pinned") && locked.error == nil)
            precondition(locked.samples.count <= 24)
            print("PASS local integration")
        }
    }
}
