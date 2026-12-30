import Darwin
import Foundation
import SQLite3

// Respect macOS per-app language preferences. Flags keep preview tests deterministic.
let useChinese: Bool = {
    if CommandLine.arguments.contains("--english") { return false }
    if CommandLine.arguments.contains("--chinese") { return true }
    return Bundle.preferredLocalizations(from: ["en", "zh-Hans"], forPreferences: Locale.preferredLanguages)
        .first?.hasPrefix("zh") == true
}()
func L(_ zh: String, _ en: String) -> String { useChinese ? zh : en }

typealias JSON = [String: Any]
let home: URL = {
    if let raw = ProcessInfo.processInfo.environment["CODEX_HOME"], !raw.isEmpty {
        let path = (raw as NSString).expandingTildeInPath
        return URL(fileURLWithPath: path, isDirectory: true).standardizedFileURL
    }
    return FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".codex")
}()
private let logHome = FileManager.default.homeDirectoryForCurrentUser
    .appendingPathComponent("Library/Logs/com.openai.codex")

struct Chat: Identifiable, Equatable {
    var id: String, title: String, path: String, model: String
}

struct Quota: Equatable {
    var used: Double, reset: Date, at: Date
    var remaining: Double? { reset > Date() ? max(0, 100 - used) : nil }
}

struct Sample: Equatable {
    let at: Date, input: Int, cached: Int, output: Int, context: Int, window: Int, cumulative: Int
    var rate: Double? {
        input > 0 && (0...input).contains(cached) ? 100 * Double(cached) / Double(input) : nil
    }
    var occupancy: Double? { window > 0 ? 100 * Double(context) / Double(window) : nil }
}

struct Report: Equatable {
    var chats = [Chat](), chat: Chat?, mode = L("等待会话", "Waiting for a session"), samples = [Sample]()
    var limits = [Int: Quota](), days = [Int](repeating: 0, count: 7), compacted = false
    var dailyOutput = [Int](repeating: 0, count: 7)
    var current: Sample? { compacted ? nil : samples.last }
    var error: String?
    enum QuotaState { case current, syncing, fallback }
    var quotaState = QuotaState.current
}

// One stat per file. Comparing the complete signature also catches replacement
// at the same path with an equal-sized file.
private struct Stamp: Equatable {
    let device: dev_t, inode: ino_t, size: UInt64, seconds: Int, nanos: Int
    init?(_ path: String) {
        var info = stat()
        guard stat(path, &info) == 0, info.st_size >= 0 else { return nil }
        device = info.st_dev
        inode = info.st_ino
        size = UInt64(info.st_size)
        seconds = info.st_mtimespec.tv_sec
        nanos = info.st_mtimespec.tv_nsec
    }

    func appended(to previous: Stamp?) -> Bool {
        guard let previous else { return false }
        return device == previous.device && inode == previous.inode && size > previous.size
    }
}

// Eight boundaries for seven local days. Keep real midnights through DST.
private struct Week {
    let edges: [Date]
    let zone: TimeZone

    init(now: Date, calendar: Calendar) {
        zone = calendar.timeZone
        let today = calendar.startOfDay(for: now)
        edges = (-6...1).map { calendar.date(byAdding: .day, value: $0, to: today)! }
    }

    func containsToday(_ now: Date) -> Bool { edges[6] <= now && now < edges[7] }
}

private let iso: ISO8601DateFormatter = {
    let x = ISO8601DateFormatter()
    x.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
    return x
}()
private let plain = ISO8601DateFormatter()
private let tokenKey = Data("\"token_count\"".utf8)
private let compactKey = Data("\"context_compacted\"".utf8)
private let maxRecord = 128 * 1024

let zstdExecutable = ["/opt/homebrew/bin/zstd", "/usr/local/bin/zstd", "/usr/bin/zstd"]
    .first { FileManager.default.isExecutableFile(atPath: $0) }

final class Tail {
    private(set) var samples = [Sample](), limits = [Int: Quota](), compacted = false
    private(set) var totals = [Date: (total: Int, output: Int)]()
    private var offset: UInt64 = 0, skipping = false
    private var stamp: Stamp?, failedArchive: Stamp?
    private var week = Week(now: Date(), calendar: .current)

    private func parse(_ line: Data) {
        guard line.count <= maxRecord,
            line.range(of: tokenKey) != nil || line.range(of: compactKey) != nil,
            let raw = (try? JSONSerialization.jsonObject(with: line)) as? JSON,
            raw["type"] as? String == "event_msg", let p = raw["payload"] as? JSON,
            let key = p["type"] as? String, let str = raw["timestamp"] as? String,
            let time = iso.date(from: str) ?? plain.date(from: str)
        else { return }
        if key == "context_compacted" {
            compacted = true
            return
        }
        guard key == "token_count" else { return }

        // A duplicate usage counter may still carry a newer quota snapshot.
        if let r = p["rate_limits"] as? JSON, (r["limit_id"] as? String ?? "codex") == "codex" {
            for k in ["primary", "secondary"] {
                guard let q = r[k] as? JSON, let span = q["window_minutes"] as? Int,
                    span == 300 || span == 10080,
                    let used = q["used_percent"] as? Double, (0...100).contains(used),
                    let reset = q["resets_at"] as? Double, time >= (limits[span]?.at ?? .distantPast)
                else { continue }
                limits[span] = Quota(used: used, reset: Date(timeIntervalSince1970: reset), at: time)
            }
        }
        guard let info = p["info"] as? JSON, let last = info["last_token_usage"] as? JSON,
            let input = last["input_tokens"] as? Int, let output = last["output_tokens"] as? Int,
            input > 0, output >= 0, input <= Int.max - output
        else { return }
        let cumulative = (info["total_token_usage"] as? JSON)?["total_tokens"] as? Int ?? -1
        if cumulative > 0 && samples.last?.cumulative == cumulative { return }

        let sample = Sample(
            at: time, input: input, cached: last["cached_input_tokens"] as? Int ?? -1,
            output: output, context: last["total_tokens"] as? Int ?? input + output,
            window: info["model_context_window"] as? Int ?? 0, cumulative: cumulative)
        if samples.count == 24 { samples.removeFirst() }
        samples.append(sample)
        compacted = false
        if time < week.edges[7], let day = week.edges.last(where: { $0 <= time }) {
            let current = totals[day, default: (total: 0, output: 0)]
            if current.total <= Int.max - input - output {
                totals[day] = (current.total + input + output, current.output + output)
            }
        }
    }

    // Consume bounded blocks, even for tool results containing megabytes of
    // embedded data. Never retain the raw incomplete line between refreshes.
    private func stream(_ f: FileHandle, archive: Bool) throws {
        var pending = Data()
        var seen = offset
        while let data = try autoreleasepool(invoking: { try f.read(upToCount: 262144) }), !data.isEmpty {
            autoreleasepool {
                data.withUnsafeBytes { (bytes: UnsafeRawBufferPointer) in
                    guard let base = bytes.baseAddress else { return }
                    var start = 0
                    while start < bytes.count {
                        let newline = memchr(base.advanced(by: start), 10, bytes.count - start)
                        let end = newline.map { base.distance(to: $0) } ?? bytes.count
                        if pending.count + end - start > maxRecord { skipping = true }
                        if newline != nil {
                            if !skipping {
                                if pending.isEmpty {
                                    parse(data[start..<end])
                                } else {
                                    pending.append(data[start..<end])
                                    parse(pending)
                                }
                            }
                            pending.removeAll(keepingCapacity: true)
                            skipping = false
                            offset = seen + UInt64(end + 1)
                        } else if skipping {
                            offset = seen + UInt64(end)
                        } else {
                            pending.append(data[start..<end])
                        }
                        start = end + 1
                    }
                }
                seen += UInt64(data.count)
            }
        }
        if archive && !skipping && !pending.isEmpty { parse(pending) }
    }

    private func decompress(_ path: String) throws {
        guard let executable = zstdExecutable else { throw CocoaError(.fileNoSuchFile) }
        let proc = Process()
        let pipe = Pipe()
        proc.executableURL = URL(fileURLWithPath: executable)
        proc.arguments = ["-dcq", "--", path]
        proc.standardOutput = pipe
        proc.standardError = FileHandle.nullDevice
        try proc.run()
        defer { try? pipe.fileHandleForReading.close() }
        do { try stream(pipe.fileHandleForReading, archive: true) } catch {
            if proc.isRunning { proc.terminate() }
            throw error
        }
        proc.waitUntilExit()
        guard proc.terminationStatus == 0 else { throw CocoaError(.fileReadCorruptFile) }
    }

    func refresh(_ path: String) throws {
        guard let file = Stamp(path) else { throw CocoaError(.fileReadNoSuchFile) }
        try refresh(path, file: file, week: Week(now: Date(), calendar: .current))
    }

    fileprivate func refresh(_ path: String, file: Stamp, week next: Week) throws {
        if week.edges[6] != next.edges[6] || week.zone != next.zone {
            if week.zone != next.zone || week.edges[6] > next.edges[6] { stamp = nil }
            totals = totals.filter { next.edges[0] <= $0.key && $0.key < next.edges[7] }
            week = next
        }
        guard file != stamp else { return }
        let archive = path.hasSuffix(".zst")
        if archive && failedArchive == file { throw CocoaError(.fileReadCorruptFile) }
        if archive || !file.appended(to: stamp) || file.size < offset {
            samples.removeAll(keepingCapacity: true)
            limits.removeAll()
            totals.removeAll()
            compacted = false
            skipping = false
            offset = 0
        }
        stamp = nil  // On read failure, retry from a clean state.
        if archive {
            do { try decompress(path) } catch {
                failedArchive = file
                throw error
            }
            failedArchive = nil
        } else {
            let f = try FileHandle(forReadingFrom: URL(fileURLWithPath: path))
            defer { try? f.close() }
            try f.seek(toOffset: offset)
            try stream(f, archive: false)
        }
        stamp = file
    }
}

// Codex can migrate to a new state_N.sqlite. Only use known table/column names,
// and never query history, prompts, credentials or message bodies from SQLite.
private final class ThreadIndex {
    let root: URL
    private var directory: Stamp?, database = "", observed: [Stamp?] = []
    private var cached = [Chat]()
    init(root: URL) { self.root = root }

    func read() -> [Chat] {
        let info = Stamp(root.path)
        if directory != info || database.isEmpty {
            directory = info
            let names = (try? FileManager.default.contentsOfDirectory(atPath: root.path)) ?? []
            let versions = names.compactMap { name -> Int? in
                guard name.hasPrefix("state_"), name.hasSuffix(".sqlite") else { return nil }
                return Int(name.dropFirst(6).dropLast(7))
            }
            let path = root.appendingPathComponent("state_\(versions.max() ?? 5).sqlite").path
            if path != database {
                cached = []
                observed = []
                database = path
            }
        }
        let stamps = [Stamp(database), Stamp(database + "-wal")]
        if observed == stamps { return cached }
        guard stamps[0] != nil else { return [] }

        var db: OpaquePointer?
        defer { sqlite3_close(db) }
        guard sqlite3_open_v2(database, &db, SQLITE_OPEN_READONLY, nil) == SQLITE_OK else { return cached }
        sqlite3_busy_timeout(db, 25)
        var stmt: OpaquePointer?
        guard sqlite3_prepare_v2(db, "PRAGMA table_info(threads)", -1, &stmt, nil) == SQLITE_OK else {
            return cached
        }
        var fields = Set<String>()
        while sqlite3_step(stmt) == SQLITE_ROW {
            if let name = sqlite3_column_text(stmt, 1) { fields.insert(String(cString: name)) }
        }
        sqlite3_finalize(stmt)
        guard fields.isSuperset(of: ["id", "rollout_path"]) else { return cached }

        var title = fields.contains("title") ? "title" : "id"
        if fields.contains("name") { title = "coalesce(nullif(name,''),\(title))" }
        let model = fields.contains("model") ? "model" : "''"
        var sql = "SELECT id,substr(\(title),1,128),rollout_path,\(model) FROM threads WHERE 1"
        if fields.contains("archived") { sql += " AND archived=0" }
        if fields.contains("agent_path") { sql += " AND agent_path IS NULL" }
        sql += fields.contains("updated_at") ? " ORDER BY updated_at DESC,id DESC" : " ORDER BY id DESC"
        guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { return cached }
        defer { sqlite3_finalize(stmt) }
        let prefix = root.appendingPathComponent("sessions").path + "/"
        var result = [Chat]()
        while true {
            let status = sqlite3_step(stmt)
            if status == SQLITE_DONE { break }
            guard status == SQLITE_ROW else { return cached }
            let f = (0..<4).map { sqlite3_column_text(stmt, Int32($0)).map { String(cString: $0) } ?? "" }
            guard f[2].hasPrefix(prefix), !f[2].contains("/../"),
                f[2].hasSuffix(".jsonl") || f[2].hasSuffix(".jsonl.zst")
            else { continue }
            result.append(
                Chat(
                    id: f[0], title: f[1].replacingOccurrences(of: "\n", with: " "),
                    path: f[2], model: f[3]))
        }
        observed = stamps
        if result != cached { cached = result }
        return cached
    }
}

func threads() -> [Chat] { ThreadIndex(root: home).read() }

// Only the local route ID is used. No raw log records are retained. Unchanged
// files are never re-read, and new data is inspected with a small overlap.
private final class RouteIndex {
    private let root: URL
    private var paths = [String](), directory: Stamp?
    private var seen = [String: Stamp]()
    private var latest = "", route: String?
    private let marker = Data("ownerRoutePath=".utf8)
    private let formatter: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy/MM/dd"
        return f
    }()

    init(root: URL) { self.root = root }

    func read() -> String? {
        let day = root.appendingPathComponent(formatter.string(from: Date()))
        guard let info = Stamp(day.path) else { return nil }
        if directory != info {
            let files = (try? FileManager.default.contentsOfDirectory(atPath: day.path)) ?? []
            paths = files.filter { $0.contains("-t0-") && $0.hasSuffix(".log") }
                .map { day.appendingPathComponent($0).path }
            seen = seen.filter { paths.contains($0.key) }
            directory = info
        }
        let changed = paths.compactMap { path -> (String, Stamp)? in
            guard let file = Stamp(path), file != seen[path] else { return nil }
            return (path, file)
        }.sorted { ($0.1.seconds, $0.1.nanos) > ($1.1.seconds, $1.1.nanos) }
        for (index, pair) in changed.enumerated() {
            let (path, file) = pair
            let previous = seen[path]
            seen[path] = file
            guard index < 4, let h = FileHandle(forReadingAtPath: path) else { continue }
            defer { try? h.close() }
            let start = file.appended(to: previous) ? (previous?.size ?? 0) : 0
            let from = max(start > 1024 ? start - 1024 : 0, file.size > 131072 ? file.size - 131072 : 0)
            guard (try? h.seek(toOffset: from)) != nil, let data = try? h.read(upToCount: 131072),
                let range = data.range(of: marker, options: .backwards)
            else { continue }
            let line = data[..<range.lowerBound].lastIndex(of: 10).map { $0 + 1 } ?? 0
            let at = String(decoding: data[line...].prefix(24), as: UTF8.self)
            guard at.first?.isNumber == true, at >= latest else { continue }
            let pathText = String(
                decoding: data[range.upperBound...].prefix(64).prefix(while: { $0 > 32 }), as: UTF8.self)
            latest = at
            route = pathText.hasPrefix("/local/") ? String(pathText.dropFirst(7).prefix(36)) : ""
        }
        return route
    }
}

func lastRoute() -> String? { RouteIndex(root: logHome).read() }

// Owned by the caller's serial queue. No timers or polling on this layer.
final class Reader {
    private let index: ThreadIndex
    private let routes: RouteIndex
    private var cache = [String: Tail]()
    private var week = Week(now: Date(), calendar: .current)
    private var previousChats = [Chat]()

    init(root: URL = home, logs: URL = logHome) {
        index = ThreadIndex(root: root)
        routes = RouteIndex(root: logs)
    }

    func load(pin: String, title: String? = nil) -> Report {
        var r = Report()
        r.chats = index.read()
        if r.chats != previousChats {
            let ids = Set(r.chats.map { $0.id })
            cache = cache.filter { ids.contains($0.key) }
            previousChats = r.chats
        }
        guard !r.chats.isEmpty else {
            r.error = L("未找到 Codex 会话", "No Codex sessions found")
            return r
        }
        if !pin.isEmpty, let chat = r.chats.first(where: { $0.id == pin }) {
            r.chat = chat
            r.mode = L("已锁定", "Pinned")
        } else {
            let match = title.flatMap { text in
                let choices = r.chats.filter { $0.title == text }
                return choices.count == 1 ? choices.first : nil
            }
            if let match {
                r.chat = match
                r.mode = L("跟随窗口", "Following")
            } else if let route = routes.read(), let chat = r.chats.first(where: { $0.id == route }) {
                r.chat = chat
                r.mode = L("跟随会话", "Following session")
            } else {
                r.chat = r.chats.first
                r.mode = L("最近活跃", "Recent")
            }
        }

        let now = Date()
        if !week.containsToday(now) || week.zone != TimeZone.current {
            week = Week(now: now, calendar: .current)
        }
        let start = Int(week.edges[0].timeIntervalSince1970)
        for c in r.chats {
            let selected = c.id == r.chat?.id
            var path = c.path
            var file = Stamp(path)
            if file == nil {
                path = path.hasSuffix(".zst") ? String(path.dropLast(4)) : path + ".zst"
                file = Stamp(path)
            }
            guard let file else {
                if selected { r.error = L("暂时无法读取此会话", "Session unavailable") }
                continue
            }
            guard selected || c.id == r.chats.first?.id || file.seconds >= start else { continue }
            let t: Tail
            if let existing = cache[c.id] {
                t = existing
            } else {
                t = Tail()
                cache[c.id] = t
            }
            do { try t.refresh(path, file: file, week: week) } catch {
                if selected {
                    r.error =
                        path.hasSuffix(".zst") && zstdExecutable == nil
                        ? L("缺少 zstd，无法读取压缩会话", "Install zstd to read this session")
                        : L("暂时无法读取此会话", "Session unavailable")
                }
                continue
            }
            if selected {
                r.samples = t.samples
                r.compacted = t.compacted
            }
            for (span, q) in t.limits where q.at > (r.limits[span]?.at ?? .distantPast) {
                r.limits[span] = q
            }
            for (day, usage) in t.totals {
                if let i = week.edges.firstIndex(of: day), i < 7, usage.total <= Int.max - r.days[i] {
                    r.days[i] += usage.total
                    r.dailyOutput[i] += usage.output
                }
            }
        }
        return r
    }
}
