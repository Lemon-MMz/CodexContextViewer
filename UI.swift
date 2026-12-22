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

// Keep the alert thresholds independent of the display palette.
enum MeterStyle {
    case session, capacity, warning, critical, unavailable

    static func context(_ value: Double?) -> Self {
        guard let value else { return .unavailable }
        if value >= 90 { return .critical }
        if value >= 80 { return .warning }
        return .session
    }

    static func quota(_ value: Double?) -> Self {
        guard let value else { return .unavailable }
        if value <= 10 { return .critical }
        if value <= 20 { return .warning }
        return .capacity
    }
}

// Opaque ink keeps small labels legible when the glass picks up wallpaper color.
// High contrast uses the platform label color, including in light appearance.
struct PanelInk: DynamicProperty {
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    private func tone(_ light: Color, dark opacity: Double) -> Color {
        if contrast == .increased { return .primary }
        return scheme == .light ? light : .primary.opacity(opacity)
    }

    var value: Color { tone(Color(red: 0.21, green: 0.27, blue: 0.36), dark: 1) }
    var label: Color { tone(Color(red: 0.27, green: 0.33, blue: 0.41), dark: 0.88) }
    var note: Color { tone(Color(red: 0.32, green: 0.38, blue: 0.46), dark: 0.68) }
    var input: Color {
        scheme == .dark ? Color(red: 0.36, green: 0.73, blue: 0.89) : Color(red: 0.10160, green: 0.64340, blue: 0.85840)
    }
    var peak: Color {
        scheme == .dark ? Color(red: 0.54, green: 0.52, blue: 0.89) : Color(red: 0.36410, green: 0.36410, blue: 0.90590)
    }
    var output: Color {
        scheme == .dark ? Color(red: 0.88, green: 0.54, blue: 0.79) : Color(red: 0.77870, green: 0.27130, blue: 0.66690)
    }
    // A continuous spectrum across the two groups. Small text uses the
    // higher-contrast stops, while thin meters keep their full brightness.
    func colors(_ style: MeterStyle, text: Bool = false) -> [Color] {
        if contrast == .increased { return [.primary, .primary] }
        let dark = scheme == .dark
        switch style {
        case .session:
            if text {
                return dark ? [.init(red: 0.57, green: 0.82, blue: 0.91), .init(red: 0.62, green: 0.70, blue: 0.92)]
                    : [.init(red: 0.04620, green: 0.37300, blue: 0.61380), .init(red: 0.29850, green: 0.31570, blue: 0.77150)]
            }
            return [input, peak]
        case .capacity:
            if text {
                return dark ? [.init(red: 0.70, green: 0.68, blue: 0.91), .init(red: 0.89, green: 0.68, blue: 0.85)]
                    : [.init(red: 0.3597, green: 0.2777, blue: 0.7123), .init(red: 0.61570, green: 0.19430, blue: 0.53830)]
            }
            // Keep the light quota violet independent of the chart and session blues.
            let violet = dark ? peak : Color(red: 0.3767, green: 0.3767, blue: 0.8933)
            return [violet, output]
        case .warning:
            if text {
                return dark ? [.init(red: 1, green: 0.78, blue: 0.55), .init(red: 1, green: 0.61, blue: 0.42)]
                    : [.init(red: 0.70, green: 0.28, blue: 0.02), .init(red: 0.64, green: 0.20, blue: 0.04)]
            }
            return [.orange, .init(red: 1, green: 0.43, blue: 0.26)]
        case .critical:
            if text {
                return dark ? [.init(red: 1, green: 0.62, blue: 0.57), .init(red: 1, green: 0.48, blue: 0.65)]
                    : [.init(red: 0.78, green: 0.10, blue: 0.25), .init(red: 0.69, green: 0.08, blue: 0.18)]
            }
            return [.init(red: 1, green: 0.46, blue: 0.36), .init(red: 1, green: 0.24, blue: 0.44)]
        case .unavailable: return [note, note]
        }
    }

    func gradient(_ style: MeterStyle, text: Bool = false) -> LinearGradient {
        LinearGradient(colors: colors(style, text: text), startPoint: .leading, endPoint: .trailing)
    }

    var highlight: LinearGradient {
        LinearGradient(colors: [input, peak, output], startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    var figureWeight: Font.Weight {
        scheme == .light && contrast != .increased ? .semibold : .bold
    }
}

struct Donut: View {
    let number: Double?
    private let ink = PanelInk()
    let tint: MeterStyle
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    var body: some View {
        ZStack {
            // The neutral keyline separates the arc from a similarly colored wallpaper.
            Circle().stroke(scheme == .dark ? Color.black.opacity(0.32) : Color.white.opacity(0.48),
                            lineWidth: contrast == .increased ? 4.6 : 3.8)
            Circle().stroke(Color.primary.opacity(0.16), lineWidth: 2.8)
            Circle().trim(from: 0, to: min(1, max(0, (number ?? 0) / 100))).stroke(
                LinearGradient(colors: ink.colors(tint), startPoint: .topLeading, endPoint: .bottomTrailing),
                style: StrokeStyle(lineWidth: 2.8, lineCap: .round)
            ).rotationEffect(.degrees(-90))
        }.frame(width: 14, height: 14).padding(2)
    }
}

struct Track: View {
    let number: Double?
    private let ink = PanelInk()
    let tint: MeterStyle
    var height: CGFloat = 6
    @Environment(\.colorScheme) private var scheme
    var body: some View {
        GeometryReader { proxy in
            let fraction = max(0, min(1, (number ?? 0) / 100))
            ZStack(alignment: .leading) {
                Capsule().fill(Color.primary.opacity(scheme == .dark ? 0.13 : 0.08))
                Capsule().fill(ink.gradient(tint))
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
    let action: () -> Void
    var width: CGFloat = 26
    var height: CGFloat = 26

    var body: some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: fontSize, weight: .semibold))
                .frame(width: width, height: height)
                .contentShape(Rectangle())
        }
        .buttonStyle(GlassIconFeedback())
        .help(title)
        .accessibilityLabel(title)
    }
}

// Only change the symbol and its local highlight. The parent owns the glass.
private struct GlassIconFeedback: ButtonStyle {
    private let ink = PanelInk()
    @StateObject private var hover = HoverFlag()
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let hovered = hover.active
        let emphasis = scheme == .dark ? 0.13 : 0.085
        return configuration.label
            .foregroundStyle(ink.gradient(.session, text: true))
            .brightness(hovered && scheme == .dark ? 0.07 : 0)
            .background(Circle().fill(ink.highlight).opacity(pressed ? emphasis * 2 : hovered ? emphasis : 0))
            .scaleEffect(pressed && !Motion.reduced ? 0.96 : 1)
            .animation(Motion.reduced ? nil : .easeOut(duration: 0.11), value: hovered)
            .onHover { hover.active = $0 }
    }
}

private struct SubtlePressButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed && !Motion.reduced ? 0.96 : 1)
            .animation(Motion.reduced ? nil : .easeOut(duration: 0.10), value: configuration.isPressed)
    }
}

struct SessionRowButton: View {
    private let ink = PanelInk()
    let title: String
    let mode: String
    let pinned: Bool
    let action: () -> Void
    @StateObject private var hover = HoverFlag()

    var body: some View {
        Button(action: action) {
            HStack(spacing: 7) {
                Image(systemName: pinned ? "pin.fill" : "bubble.left")
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(ink.gradient(.session, text: true))
                Text(title)
                    .font(.system(size: 12.5, weight: .medium))
                    .foregroundStyle(ink.value)
                    .lineLimit(1)
                Spacer()
                Text(mode)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(ink.note)
                Image(systemName: "chevron.down")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(ink.note)
            }
            .padding(.horizontal, 12)
            .frame(height: 30)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(ink.highlight)
                    .opacity(hover.active ? 0.18 : 0.085)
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
    private let ink = PanelInk()
    let name: String
    let q: Quota?

    var body: some View {
        let remaining = q?.remaining
        let barColor = MeterStyle.quota(remaining)
        HStack(spacing: 12) {
            Text(name)
                .font(.system(size: 12.5, weight: .medium))
                .foregroundStyle(ink.label)
                .frame(width: 42, alignment: .leading)
            VStack(alignment: .leading, spacing: 5) {
                Track(number: remaining, tint: barColor, height: 5.5)
                Text(resetText(q))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(ink.note)
            }
            Text(q != nil && remaining == nil ? L("待更新", "—") : pct(remaining))
                .font(.system(size: 15, weight: ink.figureWeight, design: .rounded))
                .foregroundStyle(ink.gradient(barColor, text: true))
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
        if mode == .days {
            return zip(report.days, report.dailyOutput).map { total, output in
                UsageBar(input: total - output, output: output)
            }
        }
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
    private let ink = PanelInk()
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
        return GeometryReader { geo in
            let pitch = (geo.size.width + spacing) / CGFloat(max(bars.count, 1))
            let width = min(dayMode ? 42 : 14, pitch - spacing)
            HStack(alignment: .bottom, spacing: spacing) {
                ForEach(bars.indices, id: \.self) { n in
                    let bar = bars[n]
                    let height = max(bar == nil ? 0 : 3, barHeight * CGFloat(bar?.total ?? 0) / maximum)
                    let isSelected = n == selected
                    ZStack(alignment: .bottom) {
                        if let bar, bar.total > 0 {
                            let shape = RoundedRectangle(cornerRadius: min(3.5, width * 0.36), style: .continuous)
                            let outputHeight = height * (CGFloat(bar.output) / CGFloat(bar.total))
                            let inputHeight = height - outputHeight
                            VStack(spacing: 0) {
                                ink.output.frame(height: outputHeight)
                                // Use one vertical color scale for the entire plot.
                                LinearGradient(colors: [ink.input, ink.peak], startPoint: .bottom, endPoint: .top)
                                    .frame(height: barHeight)
                                    .frame(height: inputHeight, alignment: .bottom)
                                    .clipped()
                            }
                            .frame(width: width, height: height)
                            .clipShape(shape)
                            .overlay(shape.inset(by: -1).stroke(isSelected ? ink.value : Color.clear, lineWidth: 1))
                            .opacity(isSelected ? 1 : 0.94)
                        } else if bar != nil {
                            Capsule().fill(ink.note).frame(width: width, height: 1)
                        } else {
                            Text("–").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                    .frame(width: width, height: barHeight, alignment: .bottom)
                    .accessibilityElement(children: .ignore)
                    .accessibilityLabel(
                        (dayMode ? L("第 \(n+1) 天", "Day \(n+1)") : L("第 \(n+1) 次请求", "Request \(n+1)"))
                            + (bar.map {
                                ", \($0.total) tokens" + L("，输入 ", ", input ") + String($0.input)
                                    + L("，输出 ", ", output ") + String($0.output)
                            } ?? L("，暂无记录", ", no data")))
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
                                        Capsule().fill(ink.gradient(.session))
                                            .opacity(scheme == .dark ? 0.30 : 0.22)
                                            .overlay(
                                                Capsule().strokeBorder(
                                                    Color.white.opacity(scheme == .dark ? 0.20 : 0.70),
                                                    lineWidth: 0.5)
                                            )
                                    }
                                }
                                .foregroundStyle(isActive ? ink.value : ink.note)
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
                    .foregroundStyle(ink.value)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.80)
            }
            chart(bars, selected: i)
            HStack(spacing: 6) {
                if let current {
                    let inputLabel = mode == .fresh ? L("新增输入", "Fresh") : L("输入", "Input")
                    HStack(spacing: 3) {
                        Circle().fill(ink.input).frame(width: 6, height: 6)
                        Text(inputLabel + " " + units(current.input))
                    }
                    HStack(spacing: 3) {
                        Circle().fill(ink.output).frame(width: 6, height: 6)
                        Text(L("输出 ", "Out ") + units(current.output))
                    }
                    Spacer(minLength: 0)
                    if dayMode {
                        let date = Calendar.current.date(byAdding: .day, value: i - 6, to: Date())
                        Text((i == 6 ? L("今天", "Today") : dateText(date, "MM/dd"))
                            + L(" · 7 天 ", " · 7d ") + units(report.days.reduce(0, +)))
                    } else {
                        Text(point.hover != nil && sample != nil
                            ? L("请求 \(i+1)/\(bars.count) · ", "#\(i+1)/\(bars.count) · ")
                                + dateText(sample?.at, "HH:mm")
                            : L("请求 \(i+1)/\(bars.count)", "Request \(i+1)/\(bars.count)"))
                    }
                } else {
                    Text(L("等待会话用量回传", "Waiting for usage data"))
                    Spacer()
                }
            }
            .font(.system(size: 11.5, weight: .medium))
            .foregroundStyle(ink.note)
            .monospacedDigit()
            .lineLimit(1)
            .minimumScaleFactor(0.84)
            .frame(height: 15)
        }
        .help(
            mode.help
                + L(
                    "\n蓝色为输入，紫粉色为输出。悬停查看明细，柱高按当前最大值等比例缩放。",
                    "\nBlue shows input, pink shows output. Hover for details. Heights scale to the chart maximum."))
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
    private let ink = PanelInk()
    @ObservedObject var model: Model
    var tracksPointer = true
    var offscreenPreview = false
    @Environment(\.colorScheme) private var scheme

    var r: Report { model.report }
    var s: Sample? { r.current }
    var h: Quota? { r.limits[300] }
    var w: Quota? { r.limits[10080] }

    private var quotaSummary: (text: String, color: MeterStyle?) {
        let hRem = h?.remaining
        let wRem = w?.remaining
        if let wRem, wRem <= 10 { return (L("周额度告急", "Weekly critical"), MeterStyle.critical) }
        if let hRem, hRem <= 10 { return (L("5 小时告急", "5h critical"), MeterStyle.critical) }
        if let wRem, wRem <= 20 { return (L("周额度偏低", "Weekly low"), MeterStyle.warning) }
        if let hRem, hRem <= 20 { return (L("5 小时偏低", "5h low"), MeterStyle.warning) }
        if hRem != nil || wRem != nil { return (L("额度充裕", "Healthy"), nil) }
        return (L("等待回传", "Awaiting"), nil)
    }

    private var footerStatusColor: MeterStyle {
        if r.error != nil { return MeterStyle.critical }
        if (s?.occupancy ?? 0) >= 90 || (h?.remaining ?? 100) <= 10 || (w?.remaining ?? 100) <= 10 {
            return MeterStyle.critical
        }
        if s == nil || (s?.occupancy ?? 0) >= 80 || (h?.remaining ?? 100) <= 20 || (w?.remaining ?? 100) <= 20 {
            return MeterStyle.warning
        }
        return .session
    }

    private var latestUpdateDate: Date? {
        [s?.at, h?.at, w?.at].compactMap { $0 }.max()
    }

    func item(_ label: String, _ val: Double?, _ tint: MeterStyle) -> some View {
        HStack(spacing: model.shortVisible ? 2 : 4) {
            Donut(number: val, tint: tint)
            Text(label)
                .font(.system(size: 11, weight: .medium))
                .foregroundStyle(ink.label)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
            Text(pct(val))
                .font(.system(size: 12, weight: ink.figureWeight, design: .rounded))
                .foregroundStyle(ink.gradient(val == nil ? .unavailable : tint, text: true))
                .monospacedDigit()
                .lineLimit(1)
                .minimumScaleFactor(0.85)
                .frame(width: 36, alignment: .leading)
        }
    }

    var grip: some View {
        HoverIconButton(
            symbol: "circle.grid.2x2.fill",
            title: L("单击", "Click to ") + model.lengthAction + L("，按住拖动", " · Drag to move"),
            fontSize: 11,
            action: model.changeLength,
            width: 22, height: 30)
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
                .frame(width: 38, height: 38)
                .contentShape(Circle())
        }
        .buttonStyle(GlassIconFeedback())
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
                        item(L("上下文", "Ctx"), s?.occupancy, MeterStyle.context(s?.occupancy))
                        item(L("缓存", "Hit"), s?.rate, MeterStyle.session)
                    }
                    if !short {
                        Capsule().fill(Color.primary.opacity(0.15)).frame(width: 1, height: 14)
                    }
                    if last {
                        item(
                            short ? L("5 小时", "5 hr") : "5h", h?.remaining,
                            MeterStyle.quota(h?.remaining))
                        item(
                            short ? L("每周", "7d") : L("周", "7d"), w?.remaining,
                            MeterStyle.quota(w?.remaining))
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
        let ctxTint = MeterStyle.context(occ)
        let showCtxBadge = (occ ?? 0) >= 80
        let badgeText = (occ ?? 0) >= 90 ? L("即将满载", "Critical") : L("临近压缩", "High")

        return HStack(alignment: .top, spacing: 12) {
            // Primary focal metric: Context window occupancy (~58% visual weight)
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 6) {
                    Text(L("上下文占用", "Context used"))
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(ink.label)
                    Spacer(minLength: 2)
                    if showCtxBadge {
                        Text(badgeText)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(ink.gradient(ctxTint, text: true))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 1.5)
                            .background(ink.gradient(ctxTint).opacity(0.16), in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    }
                }
                Text(pct(occ, dec: true))
                    .font(.system(size: 30, weight: ink.figureWeight, design: .rounded))
                    .foregroundStyle(ink.gradient(ctxTint, text: true))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                Track(number: occ, tint: ctxTint, height: 6)
                Text(
                    s.map { units($0.context) + " / " + units($0.window) }
                        ?? L("等待请求", "Waiting for request")
                )
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(ink.note)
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
                    .foregroundStyle(ink.label)
                Spacer(minLength: 2)
                Text(pct(s?.rate, dec: true))
                    .font(.system(size: 21, weight: .semibold, design: .rounded))
                    .foregroundStyle(ink.gradient(s?.rate == nil ? .unavailable : .session, text: true))
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                Track(number: s?.rate, tint: MeterStyle.session, height: 4)
                Text(
                    s.map { ($0.cached < 0 ? "—" : units($0.cached)) + " / " + units($0.input) }
                        ?? L("等待请求", "Waiting")
                )
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(ink.note)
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
                        action: model.changeLength
                    )
                }
                if model.isStatusPanel {
                    Button(action: model.toggle) {
                        HStack(spacing: 6) {
                            Image(systemName: "waveform.path.ecg")
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundStyle(ink.gradient(.session, text: true))
                            Text(L("Codex 用量", "Codex Usage"))
                                .font(.system(size: 13.5, weight: .semibold))
                                .foregroundStyle(ink.value)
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
                            .foregroundStyle(ink.gradient(.session, text: true))
                        Text(L("Codex 用量", "Codex Usage"))
                            .font(.system(size: 13.5, weight: .semibold))
                            .foregroundStyle(ink.value)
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
                        .foregroundStyle(ink.label)
                    Spacer()
                    Text(qStatus.text)
                        .font(.system(size: 11.5, weight: qStatus.color == nil ? .medium : .semibold))
                        .foregroundStyle(ink.gradient(qStatus.color ?? .unavailable, text: true))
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
                    .fill(ink.gradient(footerStatusColor))
                    .frame(width: 6, height: 6)
                Text(
                    r.error
                        ?? (r.compacted
                            ? L("压缩后等待请求", "Context compacted")
                            : (r.chat?.model.uppercased() ?? L("等待数据", "Waiting for data")))
                )
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(ink.label)
                .lineLimit(1)
                Spacer()
                Text(L("更新于 ", "Updated ") + updatedClockText(latestUpdateDate))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(ink.note)
                    .monospacedDigit()
            }
            .padding(.horizontal, 6)
            .padding(.top, 1)
        }
        .padding(12)
        .frame(width: 350)
        .appleLiquidGlass(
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
                guard tracksPointer, !model.isStatusPanel, model.pointerInside != inside else { return }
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

// A single glass surface carries the whole panel. The groups use simple fills.
private struct SoftGlassZoneModifier<S: InsettableShape>: ViewModifier {
    let shape: S
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast

    func body(content: Content) -> some View {
        content
            .background(scheme == .dark ? Color.black.opacity(0.25) : Color.white.opacity(0.68), in: shape)
            .overlay(shape.strokeBorder(Color.primary.opacity(contrast == .increased ? 0.28 : 0.06),
                                        lineWidth: 0.65).allowsHitTesting(false))
    }
}

/// Single-layer native Apple Liquid Glass (.regular) used for the panel, strip and return control.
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
    func softGlassZone<S: InsettableShape>(in shape: S) -> some View {
        modifier(SoftGlassZoneModifier(shape: shape))
    }
    func softGlassZone(cornerRadius: CGFloat) -> some View {
        softGlassZone(in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
    }
}
