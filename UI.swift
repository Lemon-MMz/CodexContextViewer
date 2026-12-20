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
func updatedClockText(_ d: Date?) -> String {
    guard let d else { return "—" }
    return dateText(d, Calendar.current.isDateInToday(d) ? "HH:mm" : "MM/dd HH:mm")
}

// Blue tracks session usage. Bright orange tracks remaining account capacity.
func focalAccent(for scheme: ColorScheme) -> Color {
    scheme == .dark
        ? Color(red: 0.22, green: 0.60, blue: 1.0)
        : Color(red: 0.0, green: 0.48, blue: 1.0)
}
func capacityAccent(for scheme: ColorScheme) -> Color {
    scheme == .dark
        ? Color(red: 1.0, green: 0.64, blue: 0.12)
        : Color(red: 1.0, green: 0.51, blue: 0.02)
}
func quietBarInk(for scheme: ColorScheme) -> Color {
    Color.primary.opacity(scheme == .dark ? 0.24 : 0.17)
}
let amber = Color(red: 0.96, green: 0.62, blue: 0.04)
let coralRed = Color(red: 0.94, green: 0.27, blue: 0.27)
let muted = Color.primary.opacity(0.68)

func contextColor(_ v: Double?, scheme: ColorScheme) -> Color {
    guard let v else { return focalAccent(for: scheme) }
    if v >= 90 { return coralRed }
    if v >= 80 { return amber }
    return focalAccent(for: scheme)
}
func quotaColor(_ v: Double?, scheme: ColorScheme) -> Color {
    guard let v else { return capacityAccent(for: scheme) }
    if v <= 10 { return coralRed }
    if v <= 20 { return Color(red: 0.97, green: 0.32, blue: 0.08) }
    return capacityAccent(for: scheme)
}

struct Donut: View {
    let number: Double?
    let tint: Color
    var body: some View {
        ZStack {
            Circle().stroke(tint.opacity(0.22), lineWidth: 2.8)
            Circle().trim(from: 0, to: min(1, max(0, (number ?? 0) / 100))).stroke(
                tint, style: StrokeStyle(lineWidth: 2.8, lineCap: .round)
            ).rotationEffect(.degrees(-90))
        }.frame(width: 14, height: 14).padding(2)
    }
}

struct Track: View {
    let number: Double?
    let tint: Color
    var height: CGFloat = 6
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        GeometryReader { proxy in
            let fraction = max(0, min(1, (number ?? 0) / 100))
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(scheme == .dark ? 0.13 : 0.08))
                Capsule().fill(tint)
                    .frame(width: proxy.size.width * fraction)
            }
        }.frame(height: height)
    }
}

final class HoverFlag: ObservableObject {
    @Published var active = false
}

struct HoverIconButton: View {
    let symbol: String
    let title: String
    var fontSize: CGFloat = 11.5
    var tint: Color? = nil
    let action: () -> Void
    @StateObject private var hover = HoverFlag()
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: fontSize, weight: .semibold))
                .foregroundStyle(tint ?? Color.primary.opacity(hover.active ? 0.96 : 0.74))
                .frame(width: 26, height: 26)
                .background(
                    Circle().fill(
                        hover.active
                            ? Color.primary.opacity(scheme == .dark ? 0.14 : 0.08)
                            : Color.clear)
                )
                .contentShape(Circle())
        }
        .buttonStyle(SubtlePressButtonStyle())
        .onHover { isHovering in
            withAnimation(.easeOut(duration: 0.13)) { hover.active = isHovering }
        }
        .help(title)
        .accessibilityLabel(title)
    }
}

private struct SubtlePressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.95 : 1)
            .animation(.easeOut(duration: 0.10), value: configuration.isPressed)
    }
}

struct SessionRowButton: View {
    let title: String
    let mode: String
    let pinned: Bool
    let action: () -> Void
    @StateObject private var hover = HoverFlag()
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: pinned ? "pin.fill" : "bubble.left")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(muted)
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)
                Spacer()
                Text(mode)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(muted)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(muted)
            }
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(
                        Color.primary.opacity(
                            scheme == .dark
                                ? (hover.active ? 0.11 : 0.06)
                                : (hover.active ? 0.08 : 0.045)
                        ))
            )
            .contentShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
        .buttonStyle(SubtlePressButtonStyle())
        .onHover { isHovering in
            withAnimation(.easeOut(duration: 0.13)) { hover.active = isHovering }
        }
        .help(L("选择会话或恢复自动跟随", "Pin a session or follow the active window"))
    }
}

struct LimitLine: View {
    let name: String
    let q: Quota?
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let remaining = q?.remaining
        let barColor = quotaColor(remaining, scheme: scheme)
        let isAlert = (remaining ?? 100) <= 20
        HStack(spacing: 12) {
            Text(name)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(Color.primary.opacity(0.86))
                .frame(width: 42, alignment: .leading)
            VStack(alignment: .leading, spacing: 5) {
                Track(number: remaining, tint: barColor, height: 5.5)
                Text(resetText(q))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(muted)
            }
            Text(q != nil && remaining == nil ? L("待更新", "—") : pct(remaining))
                .font(.system(size: 15, weight: .bold, design: .rounded))
                .foregroundStyle(isAlert ? barColor : .primary)
                .monospacedDigit()
                .frame(width: 50, alignment: .trailing)
        }
        .help(L("重置时间  ", "Resets  ") + dateText(q?.reset) + L("\n数据回传  ", "\nUpdated  ") + dateText(q?.at))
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
        case .fresh: return L("新增", "Fresh")
        case .total: return L("总量", "Total")
        case .days: return L("7 天", "7 days")
        }
    }
    var help: String {
        switch self {
        case .fresh:
            return L(
                "每柱代表一次请求。柱高为新增输入（未命中缓存）加输出，不等于订阅扣费。最右侧是最新请求。",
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
    @Environment(\.colorScheme) private var scheme
    private let barHeight: CGFloat = 56

    var dayMode: Bool { mode == .days }
    var recent: [Sample] { Array(report.samples.suffix(24)) }

    func chart(_ bars: [UsageBar?], selected: Int) -> some View {
        let maximum = CGFloat(max(1, bars.compactMap { $0?.total }.max() ?? 0))
        let spacing: CGFloat = dayMode ? 8 : 3.5
        let activeColor = focalAccent(for: scheme)
        let quietColor = quietBarInk(for: scheme)
        return GeometryReader { geo in
            let pitch = (geo.size.width + spacing) / CGFloat(max(bars.count, 1))
            let width = min(dayMode ? 42 : 14, pitch - spacing)
            HStack(alignment: .bottom, spacing: spacing) {
                ForEach(bars.indices, id: \.self) { n in
                    let bar = bars[n]
                    let height = max(bar == nil ? 0 : 3, barHeight * CGFloat(bar?.total ?? 0) / maximum)
                    let isSelected = n == selected
                    ZStack(alignment: .bottom) {
                        if bar != nil {
                            RoundedRectangle(
                                cornerRadius: min(3.5, max(2, width * 0.36)), style: .continuous
                            )
                            .fill(isSelected ? activeColor : quietColor)
                            .frame(width: width, height: height, alignment: .bottom)
                        } else {
                            Text("–").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: width, height: barHeight, alignment: .bottom)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        (dayMode ? L("第 \(n+1) 天", "Day \(n+1)") : L("第 \(n+1) 次请求", "Request \(n+1)"))
                            + (bar.map { ", \($0.total) tokens" } ?? L("，暂无记录", ", no data")))
                }
            }
            .frame(width: geo.size.width, height: barHeight, alignment: .bottomTrailing)
            .overlay(alignment: .bottom) {
                Rectangle().fill(Color.primary.opacity(0.12)).frame(height: 0.5)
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

    var body: some View {
        let bars = UsageBar.series(report, mode: mode)
        let i = point.hover.flatMap { bars.indices.contains($0) ? $0 : nil } ?? max(0, bars.count - 1)
        let current = bars.isEmpty ? nil : bars[i]
        let sample = dayMode || bars.isEmpty ? nil : recent[i]
        VStack(spacing: 10) {
            HStack(spacing: 6) {
                HStack(spacing: 2) {
                    ForEach(UsageMode.allCases, id: \.self) { tab in
                        let isActive = mode == tab
                        Button {
                            point.hover = nil
                            select(tab)
                        } label: {
                            Text(tab.label)
                                .font(.system(size: 11.5, weight: isActive ? .semibold : .medium))
                                .padding(.horizontal, 9).frame(height: 22)
                                .background {
                                    if isActive {
                                        Capsule().fill(
                                            scheme == .dark
                                                ? Color.white.opacity(0.16)
                                                : Color.white.opacity(0.86)
                                        )
                                        .overlay(
                                            Capsule().strokeBorder(
                                                Color.white.opacity(scheme == .dark ? 0.20 : 0.70),
                                                lineWidth: 0.5)
                                        )
                                    }
                                }
                                .foregroundStyle(isActive ? Color.primary : muted)
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .help(tab.help)
                    }
                }
                .padding(2)
                .background(Color.primary.opacity(scheme == .dark ? 0.08 : 0.055), in: Capsule())
                Spacer(minLength: 4)
                Text(current.map { $0.total.formatted() + " tokens" } ?? "—")
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.80)
            }
            chart(bars, selected: i)
            HStack(spacing: 6) {
                if dayMode {
                    let date = Calendar.current.date(byAdding: .day, value: i - 6, to: Date())
                    Text(
                        (i == 6 ? L("今天", "Today") : dateText(date, "MM/dd"))
                            + L(" · 含缓存输入", " · incl. cache"))
                    Spacer()
                    Text(L("7 天合计 ", "7d total ") + units(report.days.reduce(0, +)))
                } else if let current {
                    let inputLabel = mode == .fresh ? L("新增输入 ", "Fresh ") : L("全部输入 ", "Input ")
                    Text(inputLabel + units(current.input) + L(" · 输出 ", " · Out ") + (sample.map { units($0.output) } ?? "—"))
                    Spacer()
                    Text(
                        point.hover != nil && sample != nil
                            ? L("请求 \(i+1)/\(bars.count) · ", "#\(i+1)/\(bars.count) · ")
                                + dateText(sample?.at, "HH:mm")
                            : L("请求 \(i+1)/\(bars.count)", "Request \(i+1)/\(bars.count)"))
                } else {
                    Text(L("等待会话用量回传", "Waiting for usage data"))
                    Spacer()
                }
            }
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(muted)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.84)
            .frame(height: 15)
        }
        .help(
            mode.help
                + L(
                    "\n悬停柱子查看单次明细，柱高按当前最大值等比例缩放。",
                    "\nHover any bar for details. Heights scale to the current chart maximum."))
    }
}

final class Model: ObservableObject {
    @Published var report = Report()
    @Published var compact = true
    var isStatusPanel = false
    @Published var detached = false
    @Published var pointerInside = false
    var showsReturn: Bool { detached && pointerInside && !isStatusPanel }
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
    @Environment(\.colorScheme) private var scheme

    var r: Report { model.report }
    var s: Sample? { r.current }
    var h: Quota? { r.limits[300] }
    var w: Quota? { r.limits[10080] }

    private var accent: Color { focalAccent(for: scheme) }

    private var quotaSummary: (text: String, color: Color?) {
        let hRem = h?.remaining
        let wRem = w?.remaining
        if let wRem, wRem <= 10 { return (L("周额度告急", "Weekly critical"), coralRed) }
        if let hRem, hRem <= 10 { return (L("5 小时告急", "5h critical"), coralRed) }
        if let wRem, wRem <= 20 { return (L("周额度偏低", "Weekly low"), amber) }
        if let hRem, hRem <= 20 { return (L("5 小时偏低", "5h low"), amber) }
        if hRem != nil || wRem != nil { return (L("额度充裕", "Healthy"), nil) }
        return (L("等待回传", "Awaiting"), nil)
    }

    private var footerStatusColor: Color {
        if r.error != nil { return coralRed }
        if (s?.occupancy ?? 0) >= 90 || (h?.remaining ?? 100) <= 10 || (w?.remaining ?? 100) <= 10 {
            return coralRed
        }
        if s == nil || (s?.occupancy ?? 0) >= 80 || (h?.remaining ?? 100) <= 20 || (w?.remaining ?? 100) <= 20 {
            return amber
        }
        return accent
    }

    private var latestUpdateDate: Date? {
        [s?.at, h?.at, w?.at].compactMap { $0 }.max()
    }

    func item(_ label: String, _ val: Double?, _ tint: Color) -> some View {
        HStack(spacing: model.shortVisible ? 2 : 4) {
            Donut(number: val, tint: tint)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(Color.primary.opacity(0.88))
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            Text(pct(val))
                .font(.system(size: 12, weight: .bold, design: .rounded))
                .foregroundStyle(.primary)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(width: 36, alignment: .leading)
        }
    }

    var grip: some View {
        Button(action: model.changeLength) {
            Image(systemName: "circle.grid.2x2.fill")
                .font(.system(size: 11))
                .foregroundStyle(model.shortVisible ? accent : Color.primary.opacity(0.68))
                .frame(width: 22, height: 30)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(model.lengthAction)
        .help(L("单击", "Click to ") + model.lengthAction + L("，按住拖动", " · Drag to move"))
    }

    // Reserve the same footprint in both states. Remove the glass itself when
    // hidden so GlassEffectContainer cannot merge it into the strip's edge.
    @ViewBuilder var returnSlot: some View {
        if model.showsReturn {
            stripReattachDroplet.transition(.opacity)
        } else {
            Color.clear.frame(width: 38, height: 38).allowsHitTesting(false)
        }
    }

    var stripReattachDroplet: some View {
        Button(action: model.reattach) {
            Image(systemName: "arrow.up.right")
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(accent)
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
                        item(L("上下文", "Ctx"), s?.occupancy, contextColor(s?.occupancy, scheme: scheme))
                        item(L("缓存", "Hit"), s?.rate, focalAccent(for: scheme))
                    }
                    if !short {
                        Capsule().fill(Color.primary.opacity(0.15)).frame(width: 1, height: 14)
                    }
                    if last {
                        item(
                            short ? L("5 小时", "5 hr") : "5h", h?.remaining,
                            quotaColor(h?.remaining, scheme: scheme))
                        item(
                            short ? L("每周", "7d") : L("周", "7d"), w?.remaining,
                            quotaColor(w?.remaining, scheme: scheme))
                    }
                    if !short {
                        Image(systemName: "chevron.down")
                            .font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                }.contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help(hint)
        }
        .padding(.leading, short ? 5 : 7)
        .padding(.trailing, short ? 6 : 14)
        .frame(width: short ? 210 : 419, height: 38, alignment: .leading)
        .appleLiquidGlass(in: Capsule(), interactive: true, offscreenPreview: offscreenPreview)

        return Group {
            #if compiler(>=6.2)
                if #available(macOS 26.0, *), !offscreenPreview {
                    GlassEffectContainer(spacing: 12) {
                        HStack(spacing: 6) {
                            mainPill
                            if showReattach { returnSlot }
                        }
                    }
                } else {
                    HStack(spacing: 6) {
                        mainPill
                        if showReattach { returnSlot }
                    }
                }
            #else
                HStack(spacing: 6) {
                    mainPill
                    if showReattach { returnSlot }
                }
            #endif
        }
    }

    var metricsZone: some View {
        let occ = s?.occupancy
        let ctxTint = contextColor(occ, scheme: scheme)
        let showCtxBadge = (occ ?? 0) >= 80
        let badgeText = (occ ?? 0) >= 90 ? L("即将满载", "Critical") : L("临近压缩", "High")

        return HStack(alignment: .top, spacing: 12) {
            // Primary focal metric: Context window occupancy (~58% visual weight)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(L("上下文占用", "Context used"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(muted)
                    Spacer(minLength: 2)
                    if showCtxBadge {
                        Text(badgeText)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(ctxTint)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(ctxTint.opacity(0.16), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
                Text(pct(occ, dec: true))
                    .font(.system(size: 30, weight: .bold, design: .rounded))
                    .foregroundStyle(.primary)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                Track(number: occ, tint: ctxTint, height: 6)
                Text(
                    s.map { units($0.context) + " / " + units($0.window) }
                        ?? L("等待请求", "Waiting for request")
                )
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(muted)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.84)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .help(
                L(
                    "最近一次请求的总 Token 数 ÷ 实际上下文窗口。压缩和待发消息可能造成差异。",
                    "Latest total tokens divided by the effective context window. Compaction and pending messages may change this estimate."
                ))

            Rectangle()
                .fill(Color.primary.opacity(0.10))
                .frame(width: 0.75)
                .padding(.vertical, 2)

            // Secondary supporting metric: Cache hit rate (~42% visual weight)
            VStack(alignment: .leading, spacing: 8) {
                Text(L("缓存命中", "Cache hit"))
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(muted)
                Spacer(minLength: 2)
                Text(pct(s?.rate, dec: true))
                    .font(.system(size: 21, weight: .semibold, design: .rounded))
                    .foregroundStyle(Color.primary.opacity(0.94))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                Track(number: s?.rate, tint: focalAccent(for: scheme), height: 4)
                Text(
                    s.map { ($0.cached < 0 ? "—" : units($0.cached)) + " / " + units($0.input) }
                        ?? L("等待请求", "Waiting")
                )
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(muted)
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.80)
            }
            .frame(width: 112, alignment: .leading)
            .help(L("最近一次请求的缓存输入 ÷ 全部输入", "Cached input divided by total input for the last request"))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .softGlassZone(cornerRadius: 16)
    }

    var card: some View {
        let qStatus = quotaSummary
        return VStack(alignment: .leading, spacing: 10) {
            // Borderless floating header (icons reveal subtle glass circle only on hover)
            HStack(spacing: 4) {
                if !model.isStatusPanel {
                    HoverIconButton(
                        symbol: "circle.grid.2x2.fill",
                        title: L("单击", "Click to ") + model.lengthAction + L("，按住拖动", " · Drag to move"),
                        fontSize: 10.5,
                        tint: model.shortVisible ? accent : nil,
                        action: model.changeLength
                    )
                }
                if model.isStatusPanel {
                    Button(action: model.toggle) {
                        HStack(spacing: 6) {
                            Image(systemName: "waveform.path.ecg")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(accent)
                            Text(L("Codex 用量", "Codex Usage"))
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(.primary)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }
                        .padding(.horizontal, 4)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .frame(height: 26)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(SubtlePressButtonStyle())
                    .help(L("收起", "Collapse"))
                } else {
                    HStack(spacing: 6) {
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(accent)
                        Text(L("Codex 用量", "Codex Usage"))
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(.horizontal, 2)
                    .frame(height: 26)
                    .help(
                        model.detached
                            ? L("拖动移动，双击恢复贴靠右上角", "Drag to move · Double-click to reattach")
                            : L("拖动移动", "Drag to move"))
                }
                if !model.isStatusPanel { Spacer(minLength: 4) }
                if !model.isStatusPanel && model.detached {
                    HoverIconButton(
                        symbol: "arrow.up.right",
                        title: L("恢复贴靠右上角", "Reattach to top-right"),
                        tint: accent,
                        action: model.reattach)
                    .opacity(model.showsReturn ? 1 : 0)
                    .allowsHitTesting(model.showsReturn)
                    .accessibilityHidden(!model.showsReturn)
                }
                HoverIconButton(symbol: "ellipsis", title: L("设置", "Settings"), action: model.options)
                HoverIconButton(symbol: "chevron.up", title: L("收起", "Collapse"), action: model.toggle)
                if !model.isStatusPanel {
                    HoverIconButton(symbol: "xmark", title: L("隐藏悬浮窗", "Hide overlay"), action: model.hide)
                }
            }
            .padding(.horizontal, 3)

            // Subtle embedded session selector (no hard border cage)
            SessionRowButton(
                title: r.chat?.title ?? L("选择对话", "Choose session"),
                mode: r.mode,
                pinned: r.mode == L("已锁定", "Pinned"),
                action: model.pick
            )

            // Zone 1: Asymmetric Hero Context + Secondary Cache
            metricsZone

            // Zone 2: Account Remaining Limits (clean single-accent / alert-only)
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(L("账号剩余额度", "Remaining limits"))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(Color.primary.opacity(0.86))
                    Spacer()
                    Text(qStatus.text)
                        .font(.system(size: 11.5, weight: qStatus.color == nil ? .medium : .semibold))
                        .foregroundStyle(qStatus.color ?? muted)
                }
                LimitLine(name: L("5 小时", "5 hr"), q: h)
                LimitLine(name: L("每周", "Week"), q: w)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 12)
            .softGlassZone(cornerRadius: 16)

            // Zone 3: Focused Interactive Trend Chart
            Trend(report: r, mode: model.chart, select: model.selectChart)
                .id(r.chat?.id)
                .padding(.horizontal, 14)
                .padding(.vertical, 12)
                .softGlassZone(cornerRadius: 16)

            // Unified single footer floating cleanly inside the clear outer shell
            HStack(spacing: 6) {
                Circle()
                    .fill(footerStatusColor)
                    .frame(width: 6, height: 6)
                Text(
                    r.error
                        ?? (r.compacted
                            ? L("压缩后等待请求", "Context compacted")
                            : (r.chat?.model.uppercased() ?? L("等待数据", "Waiting for data")))
                )
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(Color.primary.opacity(0.76))
                .lineLimit(1)
                Spacer()
                Text(L("更新于 ", "Updated ") + updatedClockText(latestUpdateDate))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(muted)
                    .monospacedDigit()
            }
            .padding(.horizontal, 6)
            .padding(.top, 1)
        }
        .padding(12)
        .frame(width: 350)
        .clearLiquidGlass(
            in: RoundedRectangle(cornerRadius: 28, style: .continuous),
            offscreenPreview: offscreenPreview)
    }

    var body: some View {
        Group { if model.compact { strip } else { card } }
            .padding(model.isStatusPanel ? 0 : glassPad)
            .font(.system(size: 13))
            .fixedSize()
            .contentShape(.interaction, Rectangle())
            .onHover { inside in
                guard !model.isStatusPanel, model.pointerInside != inside else { return }
                withAnimation(Motion.reduced ? nil : .easeOut(duration: 0.13)) {
                    model.pointerInside = inside
                }
            }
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
                            Color.white.opacity(scheme == .dark ? 0.28 : 0.85),
                            Color.white.opacity(scheme == .dark ? 0.06 : 0.22),
                            Color.white.opacity(scheme == .dark ? 0.14 : 0.38),
                        ],
                        startPoint: .topLeading, endPoint: .bottomTrailing),
                    lineWidth: 0.65
                ).allowsHitTesting(false))
    }
}

/// Quiet translucent inner zones (16pt concentric inside 28pt - 12pt padding)
/// without heavy 4-sided white borders, letting the outer Liquid Glass breathe.
private struct SoftGlassZoneModifier<S: InsettableShape>: ViewModifier {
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
                                ? [Color.white.opacity(0.07), Color.black.opacity(0.14)]
                                : [Color.white.opacity(0.42), Color.white.opacity(0.24)],
                            startPoint: .top, endPoint: .bottom)
                    )
                }
            }
            .overlay(
                shape.strokeBorder(
                    LinearGradient(
                        colors: [
                            Color.white.opacity(scheme == .dark ? 0.20 : 0.78),
                            Color.clear,
                            Color.clear,
                        ],
                        startPoint: .top, endPoint: .bottom),
                    lineWidth: 0.65
                ).allowsHitTesting(false)
            )
            .overlay(
                shape.strokeBorder(
                    Color.primary.opacity(scheme == .dark ? 0.0 : 0.045),
                    lineWidth: 0.5
                ).allowsHitTesting(false)
            )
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
    func softGlassZone<S: InsettableShape>(in shape: S) -> some View {
        modifier(SoftGlassZoneModifier(shape: shape))
    }
    func softGlassZone(cornerRadius: CGFloat) -> some View {
        softGlassZone(in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}
