import AppKit
import SwiftUI

func pct(_ n: Double?, dec: Bool = false) -> String {
    guard let n, n.isFinite else { return "—" }
    return String(format: dec ? "%.1f%%" : "%.0f%%", n)
}
func units(_ n: Int) -> String {
    if n >= 1_000_000 { return String(format: "%.2fM", Double(n) / 1e6) }
    if n >= 1000 {
        return String(format: "%.1fK", Double(n) / 1000).replacingOccurrences(of: ".0K", with: "K")
    }
    return String(n)
}
func resetText(_ q: Quota?) -> String {
    guard let q else { return L("暂无回传", "No snapshot") }
    let seconds = q.reset.timeIntervalSinceNow
    if seconds <= 0 { return L("等待新数据", "Awaiting update") }
    let m = Int(ceil(seconds / 60))
    if m >= 1440 { return L("\(m/1440) 天 \(m%1440/60) 小时后重置", "Resets in \(m/1440)d \(m%1440/60)h") }
    if m >= 60 { return L("\(m/60) 小时 \(m%60) 分后重置", "Resets in \(m/60)h \(m%60)m") }
    return L("\(m) 分钟后重置", "Resets in \(m)m")
}
func dateText(_ d: Date?, _ fmt: String = "MM/dd HH:mm") -> String {
    guard let d else { return "—" }
    let f = DateFormatter()
    f.dateFormat = fmt
    return f.string(from: d)
}
let mint = Color(red: 0.04, green: 0.66, blue: 0.56)
let sky = Color(red: 0.16, green: 0.50, blue: 0.98)
let iris = Color(red: 0.53, green: 0.40, blue: 0.98)
let gold = Color(red: 0.94, green: 0.56, blue: 0.12)
let muted = Color.primary.opacity(0.72)
func contextColor(_ v: Double?) -> Color { (v ?? 0) >= 90 ? .red : (v ?? 0) >= 80 ? gold : mint }
func quotaColor(_ v: Double?, _ c: Color) -> Color { (v ?? 100) <= 10 ? .red : c }
struct Donut: View {
    let number: Double?
    let tint: Color
    var body: some View {
        ZStack {
            Circle().stroke(tint.opacity(0.19), lineWidth: 3)
            Circle().trim(from: 0, to: min(1, max(0, (number ?? 0) / 100))).stroke(
                tint, style: StrokeStyle(lineWidth: 3, lineCap: .round)
            ).rotationEffect(.degrees(-90))
        }.frame(width: 14, height: 14).padding(2)
    }
}
struct Track: View {
    let number: Double?
    let tint: Color
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        GeometryReader { proxy in
            let fraction = max(0, min(1, (number ?? 0) / 100))
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(scheme == .dark ? 0.11 : 0.08))
                Capsule().fill(
                    LinearGradient(
                        colors: [tint.opacity(0.84), tint],
                        startPoint: .leading, endPoint: .trailing)
                )
                .frame(width: proxy.size.width * fraction)
                .shadow(color: tint.opacity(scheme == .dark ? 0.32 : 0.18), radius: 3, y: 1)
            }
        }.frame(height: 6)
    }
}
struct Tile: View {
    let label: String
    let value: Double?
    let tint: Color
    let sub: String
    let icon: String
    var body: some View {
        VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 11.5, weight: .semibold)).foregroundStyle(tint)
                Text(label).font(.system(size: 11.5, weight: .medium)).foregroundStyle(muted)
            }
            Text(pct(value, dec: true)).font(.system(size: 27, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)
                .monospacedDigit()
            Track(number: value, tint: tint)
            Text(sub).font(.system(size: 10.5, weight: .medium)).foregroundStyle(muted).lineLimit(1).minimumScaleFactor(0.8)
        }
        .padding(.horizontal, 13).padding(.vertical, 12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .airyGlassWell(cornerRadius: 16)
    }
}
struct LimitLine: View {
    let name: String
    let q: Quota?
    let tint: Color
    var body: some View {
        HStack(spacing: 12) {
            Text(name).fontWeight(.medium).frame(width: 44, alignment: .leading)
            VStack(alignment: .leading, spacing: 6) {
                Track(number: q?.remaining, tint: quotaColor(q?.remaining, tint))
                Text(resetText(q)).font(.system(size: 11, weight: .medium)).foregroundStyle(muted)
            }
            Text(q != nil && q?.remaining == nil ? L("待更新", "—") : pct(q?.remaining)).font(
                .system(size: 15, weight: .bold, design: .rounded)
            ).foregroundStyle(.primary).monospacedDigit().frame(width: 52, alignment: .trailing)
        }.help(L("重置时间  ", "Resets  ") + dateText(q?.reset) + L("\n数据回传  ", "\nUpdated  ") + dateText(q?.at))
    }
}
enum ShortGroup: String, CaseIterable {
    case session, quotas
    var title: String {
        self == .session
            ? L("左半 · 上下文与缓存", "Left · Context and cache")
            : L("右半 · 5 小时与周额度", "Right · 5-hour and weekly limits")
    }
}
enum UsageMode: String, CaseIterable {
    case fresh, total, days
    var label: String {
        switch self {
        case .fresh: return L("新增用量", "Fresh")
        case .total: return L("请求总量", "Total")
        case .days: return L("近 7 天", "7 days")
        }
    }
    var help: String {
        switch self {
        case .fresh:
            return L(
                "每柱代表一次请求。柱高为未命中缓存的输入加输出，不等于订阅扣费。最右侧是最新请求。",
                "Uncached input plus output per request. Newest on the right. This is not a billing metric.")
        case .total:
            return L(
                "每柱代表一次请求。柱高为全部输入（含缓存）加输出。最右侧是最新请求。",
                "Input including cached tokens, plus output per request. Newest on the right.")
        case .days:
            return L(
                "每柱代表一天。按本地日期汇总未归档主会话的输入和输出，含缓存输入。最右侧是今天。",
                "Daily input and output across unarchived main threads, including cached tokens. Today is on the right."
            )
        }
    }
}
struct UsageBar {
    let input: Int
    let output: Int
    var total: Int { input + output }

    static func series(_ report: Report, mode: UsageMode) -> [UsageBar?] {
        if mode == .days { return report.days.map { UsageBar(input: $0, output: 0) } }
        return report.samples.suffix(24).map { s in
            if mode == .fresh && !(0...s.input).contains(s.cached) { return nil }
            return UsageBar(input: mode == .fresh ? s.input - s.cached : s.input, output: s.output)
        }
    }
}
final class FocusPoint: ObservableObject {
    @Published var hover: Int?
}
struct Trend: View {
    let report: Report
    let mode: UsageMode
    let select: (UsageMode) -> Void
    @StateObject private var point = FocusPoint()
    private let barHeight: CGFloat = 54

    var dayMode: Bool { mode == .days }
    var recent: [Sample] { Array(report.samples.suffix(24)) }

    func chart(_ bars: [UsageBar?], selected: Int) -> some View {
        let maximum = CGFloat(max(1, bars.compactMap { $0?.total }.max() ?? 0))
        let spacing: CGFloat = dayMode ? 9 : 4
        return GeometryReader { geo in
            let pitch = (geo.size.width + spacing) / CGFloat(max(bars.count, 1))
            let width = min(dayMode ? 42 : 14, pitch - spacing)
            HStack(alignment: .bottom, spacing: spacing) {
                ForEach(bars.indices, id: \.self) { n in
                    let bar = bars[n]
                    let height = barHeight * CGFloat(bar?.total ?? 0) / maximum
                    let outHeight = barHeight * CGFloat(bar?.output ?? 0) / maximum
                    ZStack(alignment: .bottom) {
                        if let bar {
                            VStack(spacing: 0) {
                                if bar.output > 0 {
                                    LinearGradient(
                                        colors: [mint, mint.opacity(0.88)],
                                        startPoint: .top, endPoint: .bottom
                                    ).frame(height: outHeight)
                                }
                                if bar.input > 0 {
                                    let c = dayMode ? mint : sky
                                    LinearGradient(
                                        colors: [c, c.opacity(0.84)],
                                        startPoint: .top, endPoint: .bottom
                                    ).frame(height: max(0, height - outHeight))
                                }
                            }
                            .frame(width: width, height: height, alignment: .bottom)
                            .clipShape(RoundedRectangle(cornerRadius: min(3.5, max(2, width * 0.36)), style: .continuous))
                            .opacity(n == selected ? 1 : 0.84)
                        } else {
                            Text("–").font(.caption2).foregroundStyle(.secondary)
                        }
                    }.frame(width: width, height: barHeight, alignment: .bottom)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(
                            (dayMode ? L("第 \(n+1) 天", "Day \(n+1)") : L("第 \(n+1) 次请求", "Request \(n+1)"))
                                + (bar.map { ", \($0.total) tokens" } ?? L("，暂无记录", ", no data")))
                }
            }
            .frame(width: geo.size.width, height: barHeight, alignment: .bottomTrailing)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color.secondary.opacity(0.25)).frame(height: 0.5)
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                var next: Int?
                if case .active(let location) = phase, !bars.isEmpty {
                    let pos = (geo.size.width - location.x + spacing / 2) / (width + spacing)
                    let index = bars.count - 1 - Int(pos)
                    if bars.indices.contains(index) { next = index }
                }
                if point.hover != next { point.hover = next }
            }
            if bars.isEmpty {
                Text(L("暂无请求", "No requests yet")).font(.caption).foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }.frame(height: barHeight)
    }

    func legend(_ color: Color, _ label: String, _ value: Int?) -> some View {
        HStack(spacing: 4) {
            Circle().fill(color).frame(width: 6, height: 6)
            Text(label + " " + (value.map(units) ?? "—"))
        }
    }
    var body: some View {
        let bars = UsageBar.series(report, mode: mode)
        let i = point.hover.flatMap { bars.indices.contains($0) ? $0 : nil } ?? max(0, bars.count - 1)
        let current = bars.isEmpty ? nil : bars[i]
        let sample = dayMode || bars.isEmpty ? nil : recent[i]
        VStack(spacing: 8) {
            HStack(spacing: 4) {
                HStack(spacing: 2) {
                    ForEach(UsageMode.allCases, id: \.self) { tab in
                        Button {
                            point.hover = nil
                            select(tab)
                        } label: {
                            Text(tab.label)
                                .font(.system(size: 11, weight: mode == tab ? .semibold : .medium))
                                .padding(.horizontal, 7).frame(height: 22)
                                .background {
                                    if mode == tab {
                                        Capsule().fill(Color.primary.opacity(0.11))
                                            .overlay(Capsule().strokeBorder(Color.white.opacity(0.22), lineWidth: 0.5))
                                    }
                                }
                                .foregroundStyle(mode == tab ? Color.primary : muted)
                                .contentShape(Capsule())
                        }.buttonStyle(.plain).help(tab.help)
                    }
                }
                .padding(2)
                .background(Color.primary.opacity(0.05), in: Capsule())
                Spacer(minLength: 2)
                Text(current.map { $0.total.formatted() + " tokens" } ?? "—")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary).monospacedDigit().lineLimit(1).minimumScaleFactor(0.78)
            }
            chart(bars, selected: i)
            HStack {
                if dayMode {
                    let date = Calendar.current.date(byAdding: .day, value: i - 6, to: Date())
                    Text(i == 6 ? L("今天", "Today") : dateText(date, "MM/dd"))
                    Spacer()
                    Text(L("本机主会话 · 含缓存输入", "Local · incl. cache"))
                    Spacer()
                    Text(L("合计 ", "Total ") + units(report.days.reduce(0, +)))
                } else {
                    legend(
                        sky, mode == .fresh ? L("未命中输入", "Uncached") : L("输入（含缓存）", "All input"),
                        current?.input)
                    Spacer()
                    legend(mint, L("输出", "Output"), sample?.output)
                    Spacer()
                    Text(L("命中率 ", "Hit rate ") + pct(sample?.rate, dec: true))
                }
            }.frame(height: 15)
            HStack {
                if dayMode {
                    Text(L("每天一柱，左早右晚", "One bar per day"))
                    Spacer()
                    Text(L("悬停查看当日用量", "Hover for details"))
                } else if let sample {
                    Text(
                        L("请求 \(i+1)/\(bars.count)   ", "Request \(i+1)/\(bars.count)   ")
                            + dateText(sample.at, "HH:mm:ss"))
                    Spacer()
                    if i > 0 {
                        let diff = sample.context - recent[i - 1].context
                        Text(L("上下文 ", "Context ") + (diff >= 0 ? "+" : "−") + units(abs(diff)))
                    }
                } else {
                    Text(L("等待会话用量回传", "Waiting for usage data"))
                }
            }.frame(height: 13)
        }.font(.system(size: 11, weight: .medium)).foregroundStyle(muted).lineLimit(1).minimumScaleFactor(0.82)
            .help(
                mode.help
                    + L(
                        "\n悬停查看明细，柱高按当前图中的最大值等比例缩放。",
                        "\nHover for details. Each chart scales to its own maximum."))
    }
}
final class Model: ObservableObject {
    @Published var report = Report()
    @Published var compact = true
    var isStatusPanel = false
    @Published var detached = false
    @Published var shortened = false
    @Published var shortGroup = ShortGroup.session
    @Published var chart = UsageMode.fresh
    var changeLength: () -> Void = {}
    var selectGroup: (ShortGroup) -> Void = { _ in }
    var selectChart: (UsageMode) -> Void = { _ in }
    var shortVisible: Bool { compact && shortened }
    var lengthAction: String { shortVisible ? L("恢复完整状态条", "Show full strip") : L("缩为短条", "Use short strip") }
    var toggle: () -> Void = {}, options: () -> Void = {}, pick: () -> Void = {}, hide: () -> Void = {}, reattach: () -> Void = {}
}
let glassPad: CGFloat = 8
struct Viewer: View {
    @ObservedObject var model: Model
    var hasGlassBacking = false
    var offscreenPreview = false
    var r: Report { model.report }
    var s: Sample? { r.current }
    var h: Quota? { r.limits[300] }
    var w: Quota? { r.limits[10080] }
    func item(_ label: String, _ val: Double?, _ tint: Color) -> some View {
        HStack(spacing: model.shortVisible ? 2 : 4) {
            Donut(number: val, tint: tint)
            Text(label).font(.system(size: 11, weight: .semibold)).foregroundStyle(
                Color.primary.opacity(0.92)
            ).lineLimit(1).fixedSize(horizontal: true, vertical: false)
            Text(pct(val)).font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(.primary)
                .monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.85)
                .frame(width: 36, alignment: .leading)
        }
    }
    func icon(_ symbol: String, _ title: String, _ tint: Color? = nil, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).font(.system(size: 11.5, weight: .semibold))
                .frame(width: 26, height: 26)
                .airyGlassWell(in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(tint ?? .primary.opacity(0.86))
        .help(title).accessibilityLabel(title)
    }
    var grip: some View {
        Button(action: model.changeLength) {
            Image(systemName: "circle.grid.2x2.fill").font(.system(size: 11))
                .foregroundStyle(model.shortVisible ? mint : .primary.opacity(0.72))
                .frame(width: 22, height: 30).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(model.lengthAction)
            .help(L("单击", "Click to ") + model.lengthAction + L("，按住拖动", " · Drag to move"))
    }
    var cardGrip: some View {
        Button(action: model.changeLength) {
            Image(systemName: "circle.grid.2x2.fill").font(.system(size: 10.5))
                .foregroundStyle(model.shortVisible ? mint : .primary.opacity(0.82))
                .frame(width: 26, height: 26)
                .airyGlassWell(in: Circle())
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(model.lengthAction)
        .help(L("单击", "Click to ") + model.lengthAction + L("，按住拖动", " · Drag to move"))
    }
    var stripReattachDroplet: some View {
        Button(action: model.reattach) {
            Image(systemName: "arrow.up.right").font(.system(size: 12, weight: .semibold))
                .foregroundStyle(mint)
                .frame(width: 38, height: 38)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .appleLiquidGlass(in: Circle(), interactive: true, offscreenPreview: offscreenPreview)
        .accessibilityLabel(L("恢复贴靠右上角", "Reattach to top-right"))
        .help(L("恢复贴靠窗口右上角", "Reattach to top-right anchor"))
    }
    var strip: some View {
        let short = model.shortVisible
        let showReattach = !model.isStatusPanel && model.detached
        let first = !short || model.shortGroup == .session
        let last = !short || model.shortGroup == .quotas
        let label =
            short
            ? (first
                ? L("上下文占用、缓存命中率", "Context used and cache hit rate")
                : L("5 小时剩余、周剩余", "5-hour and weekly limits remaining"))
            : L("上下文占用、缓存命中率、5 小时剩余、周剩余", "Context used, cache hits, 5-hour and weekly limits remaining")
        let hint =
            "\(r.chat?.title ?? L("等待会话", "Waiting for a session")) · \(r.mode)\n\(label)\n"
            + L("单击展开，按住拖动", "Click to expand · Drag to move")
        let mainPill = HStack(spacing: short ? 3 : (useChinese ? 6 : 10)) {
            grip
            Button(action: model.toggle) {
                HStack(spacing: short ? 3 : (useChinese ? 6 : 10)) {
                    if first {
                        item(L("上下文", "Ctx"), s?.occupancy, contextColor(s?.occupancy))
                        item(L("缓存", "Hit"), s?.rate, sky)
                    }
                    if !short {
                        Capsule().fill(Color.primary.opacity(0.16)).frame(width: 1, height: 14)
                    }
                    if last {
                        item(short ? L("5 小时", "5 hr") : "5h", h?.remaining, quotaColor(h?.remaining, iris))
                        item(
                            short ? L("每周", "7d") : L("周", "7d"), w?.remaining, quotaColor(w?.remaining, gold)
                        )
                    }
                    if !short {
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
                .help(hint)
        }
        .padding(.leading, short ? 5 : 7).padding(.trailing, short ? 6 : 14)
        .frame(width: short ? 210 : 419, height: 38, alignment: .leading)
        .appleLiquidGlass(in: Capsule(), interactive: true, offscreenPreview: offscreenPreview)

        return Group {
            #if compiler(>=6.2)
                if #available(macOS 26.0, *), !offscreenPreview {
                    GlassEffectContainer(spacing: 12) {
                        HStack(spacing: 6) {
                            mainPill
                            if showReattach { stripReattachDroplet }
                        }
                    }
                } else {
                    HStack(spacing: 6) {
                        mainPill
                        if showReattach { stripReattachDroplet }
                    }
                }
            #else
                HStack(spacing: 6) {
                    mainPill
                    if showReattach { stripReattachDroplet }
                }
            #endif
        }
    }
    var card: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                if !model.isStatusPanel { cardGrip }
                if model.isStatusPanel {
                    Button(action: model.toggle) {
                        HStack(spacing: 5) {
                            Image(systemName: "waveform.path.ecg").font(.system(size: 14.5, weight: .semibold))
                                .foregroundStyle(mint)
                            Text(L("Codex 用量", "Codex Usage")).font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                        }
                        .padding(.horizontal, 11).frame(height: 26)
                        .airyGlassWell(in: Capsule())
                        .contentShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .help(L("收起", "Collapse"))
                } else {
                    HStack(spacing: 5) {
                        Image(systemName: "waveform.path.ecg").font(.system(size: 14.5, weight: .semibold))
                            .foregroundStyle(mint)
                        Text(L("Codex 用量", "Codex Usage")).font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1).fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(.horizontal, 11).frame(height: 26)
                    .airyGlassWell(in: Capsule())
                    .help(
                        model.detached
                            ? L("拖动移动，双击恢复贴靠右上角", "Drag to move · Double-click to reattach")
                            : L("拖动移动", "Drag to move"))
                }
                Spacer(minLength: 4)
                if !model.isStatusPanel && model.detached {
                    icon("arrow.up.right", L("恢复贴靠右上角", "Reattach to top-right"), mint, model.reattach)
                }
                icon("ellipsis", L("设置", "Settings"), nil, model.options)
                icon("chevron.up", L("收起", "Collapse"), nil, model.toggle)
                if !model.isStatusPanel { icon("xmark", L("隐藏悬浮窗", "Hide overlay"), nil, model.hide) }
            }
            .padding(.horizontal, 2)
            Button(action: model.pick) {
                HStack(spacing: 7) {
                    Image(systemName: r.mode == L("已锁定", "Pinned") ? "pin.fill" : "bubble.left")
                        .font(.system(size: 11.5, weight: .medium))
                        .foregroundStyle(muted)
                    Text(r.chat?.title ?? L("选择对话", "Choose session"))
                        .font(.system(size: 13, weight: .medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                    Spacer()
                    Text(r.mode).font(.system(size: 11, weight: .medium)).foregroundStyle(muted)
                    Image(systemName: "chevron.down").font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(muted)
                }
                .padding(.horizontal, 13).frame(height: 32)
                .airyGlassWell(in: Capsule())
                .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .help(L("选择会话或恢复自动跟随", "Pin a session or follow the active window"))
            HStack(spacing: 8) {
                Tile(
                    label: L("上下文占用", "Context used"), value: s?.occupancy, tint: contextColor(s?.occupancy),
                    sub: s.map { units($0.context) + " / " + units($0.window) }
                        ?? L("等待请求", "Waiting for request"),
                    icon: "rectangle.stack"
                )
                .help(
                    L(
                        "最近一次请求的总 Token 数 ÷ 实际上下文窗口。压缩和待发消息可能造成差异。",
                        "Latest total tokens divided by the effective context window. Compaction and pending messages may change this estimate."
                    ))
                Tile(
                    label: L("缓存命中率", "Cache hit rate"), value: s?.rate, tint: sky,
                    sub: s.map { ($0.cached < 0 ? "—" : units($0.cached)) + " / " + units($0.input) }
                        ?? L("等待请求", "Waiting for request"),
                    icon: "bolt.fill"
                )
                .help(L("最近一次请求的缓存输入 ÷ 全部输入", "Cached input divided by total input for the last request"))
            }
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(L("账号剩余额度", "Remaining limits")).font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.primary)
                    Spacer()
                    Text(L("回传 ", "Updated ") + dateText([h?.at, w?.at].compactMap { $0 }.max()))
                        .foregroundStyle(muted)
                        .font(.system(size: 11, weight: .medium))
                }
                LimitLine(name: L("5 小时", "5 hr"), q: h, tint: iris)
                LimitLine(name: L("每周", "Week"), q: w, tint: gold)
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .airyGlassWell(cornerRadius: 16)
            VStack(alignment: .leading, spacing: 9) {
                Trend(report: r, mode: model.chart, select: model.selectChart).id(r.chat?.id)
                Capsule().fill(Color.primary.opacity(0.08)).frame(height: 0.75)
                HStack(spacing: 6) {
                    let statusColor = s == nil ? gold : mint
                    Circle().fill(statusColor).frame(width: 6.5, height: 6.5)
                        .shadow(color: statusColor.opacity(0.6), radius: 3)
                    Text(
                        r.error
                            ?? (r.compacted
                                ? L("压缩后等待请求", "Context compacted")
                                : (r.chat?.model.uppercased() ?? L("等待数据", "Waiting for data")))
                    ).lineLimit(1)
                    Spacer()
                    Text(L("请求 ", "Request ") + dateText(s?.at))
                }
                .font(.system(size: 11, weight: .medium)).foregroundStyle(muted)
            }
            .padding(.horizontal, 14).padding(.vertical, 12)
            .airyGlassWell(cornerRadius: 16)
        }
        .padding(12).frame(width: 350)
        .clearLiquidGlass(
            in: RoundedRectangle(cornerRadius: 28, style: .continuous),
            offscreenPreview: offscreenPreview)
    }
    var body: some View {
        Group { if model.compact { strip } else { card } }
            .padding(glassPad)
            .font(.system(size: 13)).fixedSize()
            .contextMenu {
                if model.isStatusPanel {
                    Button(L("选择会话", "Choose session"), action: model.pick)
                    Button(L("收起菜单栏面板", "Close menu bar panel"), action: model.toggle)
                } else {
                    Button(model.lengthAction, action: model.changeLength)
                    Menu(L("短条保留", "Short strip shows")) {
                        ForEach(ShortGroup.allCases, id: \.self) { group in
                            Button {
                                model.selectGroup(group)
                            } label: {
                                if model.shortGroup == group {
                                    Label(group.title, systemImage: "checkmark")
                                } else {
                                    Text(group.title)
                                }
                            }
                        }
                    }
                    Divider()
                    Button(L("选择会话", "Choose session"), action: model.pick)
                    Button(model.compact ? L("展开", "Expand") : L("收起", "Collapse"), action: model.toggle)
                    Button(L("隐藏悬浮窗", "Hide overlay"), action: model.hide)
                }
            }
    }
}

/// Outer crystal-clear native Apple Liquid Glass (.clear) frame for the unified 28pt card shell.
private struct ClearLiquidGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let offscreenPreview: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
            if #available(macOS 26.0, *), !reduceTransparency, !offscreenPreview {
                content
                    .glassEffect(.clear, in: shape)
            } else {
                fallback(content)
            }
        #else
            fallback(content)
        #endif
    }

    private func fallback(_ content: Content) -> some View {
        content
            .background(reduceTransparency ? Material.regular : Material.ultraThin, in: shape)
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(scheme == .dark ? 0.28 : 0.80),
                            Color.white.opacity(scheme == .dark ? 0.06 : 0.20),
                            Color.white.opacity(scheme == .dark ? 0.14 : 0.36),
                        ],
                        startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 0.65
                ).allowsHitTesting(false))
    }
}

/// Airy, lighter translucent glass wells nested concentrically (16pt inside 28pt - 12pt padding)
/// so inner modules blend naturally into the clear Liquid Glass shell while keeping text crisp.
private struct AiryGlassWellModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .background {
                ZStack {
                    shape.fill(reduceTransparency ? Material.regular : Material.ultraThin)
                    shape.fill(
                        LinearGradient(
                            colors: scheme == .dark
                                ? [Color.white.opacity(0.08), Color.black.opacity(0.18)]
                                : [Color.white.opacity(0.36), Color.white.opacity(0.20)],
                            startPoint: .top, endPoint: .bottom)
                    )
                }
            }
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(scheme == .dark ? 0.20 : 0.58),
                            Color.white.opacity(scheme == .dark ? 0.04 : 0.12),
                            Color.white.opacity(scheme == .dark ? 0.10 : 0.24),
                        ],
                        startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 0.5
                ).allowsHitTesting(false))
    }
}

/// Single-layer native Apple Liquid Glass (.regular) used for the floating strip & droplet.
private struct AppleLiquidGlassModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    let interactive: Bool
    let offscreenPreview: Bool
    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        #if compiler(>=6.2)
            if #available(macOS 26.0, *), !reduceTransparency, !offscreenPreview {
                content
                    .glassEffect(interactive ? .regular.interactive() : .regular, in: shape)
            } else {
                fallback(content)
            }
        #else
            fallback(content)
        #endif
    }

    private func fallback(_ content: Content) -> some View {
        content
            .background {
                ZStack {
                    shape.fill(reduceTransparency ? Material.thick : Material.regular)
                    shape.fill(
                        scheme == .dark ? Color.black.opacity(0.24) : Color.white.opacity(0.45)
                    )
                }
            }
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(scheme == .dark ? 0.28 : 0.85),
                            Color.white.opacity(scheme == .dark ? 0.06 : 0.22),
                            Color.white.opacity(scheme == .dark ? 0.14 : 0.40),
                        ],
                        startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 0.65
                ).allowsHitTesting(false))
    }
}

extension View {
    func appleLiquidGlass<S: InsettableShape>(
        in shape: S, interactive: Bool = false, offscreenPreview: Bool = false
    ) -> some View {
        modifier(AppleLiquidGlassModifier(shape: shape, interactive: interactive, offscreenPreview: offscreenPreview))
    }
    func clearLiquidGlass<S: InsettableShape>(
        in shape: S, offscreenPreview: Bool = false
    ) -> some View {
        modifier(ClearLiquidGlassModifier(shape: shape, offscreenPreview: offscreenPreview))
    }
    func airyGlassWell<S: InsettableShape>(in shape: S) -> some View {
        modifier(AiryGlassWellModifier(shape: shape))
    }
    func airyGlassWell(cornerRadius: CGFloat) -> some View {
        airyGlassWell(in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}
