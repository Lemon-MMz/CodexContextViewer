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
extension Report {
    var quotaHelp: String {
        var lines = [String]()
        switch quotaState {
        case .current: break
        case .syncing: lines.append(L("正在同步额度…", "Refreshing limits…"))
        case .fallback: lines.append(L("额度同步未完成，显示最近记录", "Sync incomplete · Last known limits"))
        }
        for span in [300, 10080] {
            guard let q = limits[span] else { continue }
            let name = span == 300 ? L("5 小时", "5h") : L("每周", "Week")
            let state = q.remaining == nil ? L("已过期，上次更新", "Expired · Updated") : L("更新于", "Updated")
            lines.append("\(name) · \(state) \(dateText(q.at))")
        }
        return lines.map { "\n" + $0 }.joined()
    }
}

func updatedClockText(_ d: Date?) -> String {
    guard let d else { return "—" }
    return dateText(d, Calendar.current.isDateInToday(d) ? "HH:mm" : "MM/dd HH:mm")
}

enum PanelLayout: String, CaseIterable {
    case overview, braun

    var title: String {
        switch self {
        case .overview: return L("原生概览", "Overview")
        case .braun: return L("博朗刻度", "Braun scale")
        }
    }

    static let menuTitle = L("面板布局", "Panel layout")
    static let chartTop: CGFloat = 366

    static func saved(in store: UserDefaults) -> Self {
        PanelLayout(rawValue: store.string(forKey: "panelLayout") ?? "") ?? .overview
    }
}

// Command Line Tools builds do not ship the SwiftUI @Entry macro plugin.
private enum PanelLayoutKey: EnvironmentKey {
    static let defaultValue = PanelLayout.overview
}

extension EnvironmentValues {
    var panelLayout: PanelLayout {
        get { self[PanelLayoutKey.self] }
        set { self[PanelLayoutKey.self] = newValue }
    }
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

extension Color {
    init(rgb: UInt32) {
        self.init(red: Double((rgb >> 16) & 255) / 255, green: Double((rgb >> 8) & 255) / 255,
                  blue: Double(rgb & 255) / 255)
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

    @Environment(\.panelLayout) private var layout
    private var dark: Bool { scheme == .dark }
    var signal: Color { contrast == .increased ? .primary : Color(rgb: dark ? 0xff8149 : 0xe54815) }
    var signalText: Color { dark ? signal : Color(rgb: 0xb33810) }
    var paper: Color { Color(rgb: dark ? 0x191918 : 0xfafaf8) }
    var value: Color { layout == .braun ? .primary : tone(Color(red: 0.085, green: 0.12, blue: 0.18), dark: 1) }
    var label: Color { tone(Color(red: 0.26, green: 0.31, blue: 0.39), dark: 0.87) }
    var note: Color { layout == .braun && contrast != .increased ? Color(rgb: dark ? 0xbdbdb6 : 0x666660) : tone(Color(red: 0.32, green: 0.37, blue: 0.45), dark: 0.73) }
    var input: Color { layout == .braun ? value : dark ? Color(rgb: 0x68a4ff) : Color(rgb: 0x2977ef) }
    var peak: Color { layout == .braun ? value : dark ? Color(rgb: 0x8abaff) : Color(rgb: 0x519cfd) }
    var output: Color {
        if layout == .braun { return signal }
        return dark ? Color(rgb: 0x49ceb1) : Color(rgb: 0x11b48d)
    }

    func colors(_ style: MeterStyle, text: Bool = false) -> [Color] {
        if contrast == .increased { return [.primary, .primary] }
        func palette(_ label: UInt32, _ first: UInt32, _ last: UInt32) -> [Color] {
            text ? [Color(rgb: label), Color(rgb: label)] : [Color(rgb: first), Color(rgb: last)]
        }
        if layout == .braun && (style == .session || style == .capacity) {
            let tone = text ? value : signal
            return [tone, tone]
        }
        switch style {
        case .session:
            let color = Color(rgb: dark ? 0x89bcff : 0x155fc9)
            return text ? [color, color] : [peak, input]
        case .capacity:
            return dark ? palette(0x68dcc3, 0x70e1be, 0x49ceb1) : palette(0x05735d, 0x43cda4, 0x11b48d)
        case .warning:
            return dark ? palette(0xffb570, 0xffc18d, 0xf7a461) : palette(0xad4805, 0xffad42, 0xf47e21)
        case .critical:
            return dark ? palette(0xff6054, 0xff493b, 0xff5344) : palette(0xbd273e, 0xff6376, 0xf34961)
        case .unavailable: return [note, note]
        }
    }

    func gradient(_ style: MeterStyle, text: Bool = false) -> LinearGradient {
        LinearGradient(colors: colors(style, text: text), startPoint: .leading, endPoint: .trailing)
    }

    var figureWeight: Font.Weight {
        scheme == .light && contrast != .increased ? .semibold : .bold
    }
}

struct Donut: View {
    let number: Double?
    private let ink = PanelInk()
    let tint: MeterStyle

    private func meter<S: Shape>(_ shape: S) -> some View {
        ZStack {
            shape.stroke(Color.primary.opacity(0.13), lineWidth: 2.7)
            shape.trim(from: 0, to: min(1, max(0, (number ?? 0) / 100)))
                .stroke(ink.gradient(tint), style: StrokeStyle(lineWidth: 2.7, lineCap: .round))
        }
        .rotationEffect(.degrees(-90))
        .frame(width: 14, height: 14).padding(2)
        .accessibilityHidden(true)
    }

    var body: some View {
        meter(Circle())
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
        .buttonStyle(GlassIconFeedback(neutral: symbol == "ellipsis" || symbol == "xmark" || symbol == "chevron.up"))
        .help(title)
        .accessibilityLabel(title)
    }
}

// Only change the symbol and its local highlight. The parent owns the glass.
private struct GlassIconFeedback: ButtonStyle {
    var neutral = false
    private let ink = PanelInk()
    @StateObject private var hover = HoverFlag()
    @Environment(\.colorScheme) private var scheme

    func makeBody(configuration: Configuration) -> some View {
        let pressed = configuration.isPressed
        let hovered = hover.active
        let emphasis = scheme == .dark ? 0.13 : 0.085
        return configuration.label
            .foregroundStyle(ink.gradient(neutral && !hovered ? .unavailable : .session, text: true))
            .brightness(hovered && scheme == .dark ? 0.07 : 0)
            .background(Circle().fill(Color.primary).opacity(pressed ? emphasis * 2 : hovered ? emphasis : 0))
            .scaleEffect(pressed && !Motion.reduced ? 0.96 : 1)
            .animation(Motion.reduced ? nil : .easeOut(duration: 0.11), value: hovered)
            .onHover { hover.active = $0 }
    }
}

private struct TitleButtonStyle: ButtonStyle {
    @StateObject private var titleHover = HoverFlag()

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .background {
                RoundedRectangle(cornerRadius: 8, style: .continuous)
                    .fill(Color.primary.opacity(configuration.isPressed ? 0.10 : titleHover.active ? 0.05 : 0))
                    .padding(.vertical, 4)
            }
            .onHover { inside in
                withAnimation(Motion.reduced ? nil : .easeOut(duration: 0.10)) { titleHover.active = inside }
            }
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
    @Environment(\.panelLayout) private var layout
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
                    .padding(layout == .braun ? 4 : 0)
                    .background(Color.primary.opacity(layout == .braun ? 0.055 : 0), in: RoundedRectangle(cornerRadius: 4))
                Image(systemName: "chevron.down")
                    .font(.system(size: 9.5, weight: .semibold))
                    .foregroundStyle(ink.note)
            }
            .padding(.horizontal, 12)
            .frame(height: 32)
            .background(
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color.primary)
                    .opacity(hover.active ? 0.18 : (layout == .braun ? 0 : 0.085))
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
    @Environment(\.panelLayout) private var layout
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
                LimitScale(remaining: remaining, style: barColor)
                Text(resetText(q))
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(ink.note)
            }
            Text(q != nil && remaining == nil ? L("待更新", "—") : pct(remaining))
                .font(.system(size: 15, weight: ink.figureWeight, design: .rounded))
                .foregroundStyle(barColor == .capacity ? ink.value : ink.colors(barColor, text: true)[0])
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
                "每个数据点代表一次请求，用量为新增输入（未命中缓存）加输出，不等于订阅扣费。最右侧是最新请求。",
                "Uncached input plus output per request. Newest on the right. This is not a billing metric.")
        case .total:
            return L(
                "每个数据点代表一次请求，用量为全部输入（含缓存）加输出。最右侧是最新请求。",
                "Input including cached tokens, plus output per request. Newest on the right.")
        case .days:
            return L(
                "每个数据点代表一天。按本地日期汇总未归档主会话的输入和输出，含缓存输入。最右侧是今天。",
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
    @Environment(\.panelLayout) private var layout
    private var barHeight: CGFloat { layout == .braun && dayMode ? 44 : 61 }

    private func weekdayLabel(_ day: Date?) -> String {
        guard let day else { return "—" }
        let names = useChinese ? ["日", "一", "二", "三", "四", "五", "六"] : ["Sun", "Mon", "Tue", "Wed", "Thu", "Fri", "Sat"]
        return names[Calendar.current.component(.weekday, from: day) - 1]
    }

    var dayMode: Bool { mode == .days }
    var recent: [Sample] { Array(report.samples.suffix(24)) }

    func chart(_ bars: [UsageBar?], selected: Int) -> some View {
        let maximum = CGFloat(max(1, bars.compactMap { $0?.total }.max() ?? 0))
        let spacing: CGFloat = dayMode ? 8 : 3.5
        return GeometryReader { geo in
            let pitch = (geo.size.width + spacing) / CGFloat(max(bars.count, 1))
            let width = min(dayMode ? 42 : 14, pitch - spacing)
            columns(bars, selected: selected, maximum: maximum, spacing: spacing, width: width)
            .frame(width: geo.size.width, height: barHeight, alignment: .bottomTrailing)
            .background {
                VStack(spacing: 0) {
                    ForEach(0..<3) { i in
                        if i > 0 { Spacer() }
                        Rectangle().fill(ink.note.opacity(0.13)).frame(height: 0.5)
                    }
                }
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

    private func columns(_ bars: [UsageBar?], selected: Int, maximum: CGFloat, spacing: CGFloat, width: CGFloat) -> some View {
        HStack(alignment: .bottom, spacing: spacing) {
            ForEach(bars.indices, id: \.self) { n in
                let bar = bars[n]
                let height = max(bar == nil ? 0 : 3, barHeight * CGFloat(bar?.total ?? 0) / maximum)
                let isSelected = n == selected
                ZStack(alignment: .bottom) {
                    if let bar, bar.total > 0 {
                        let shape = RoundedRectangle(cornerRadius: layout == .braun ? 1 : min(3.5, width * 0.36), style: .continuous)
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
                        .overlay(shape.strokeBorder(isSelected ? ink.input : Color.clear, lineWidth: 1))
                        .opacity(isSelected ? 1 : (layout == .braun ? 0.18 : 0.94))
                        .overlay(alignment: .top) {
                            if layout == .braun && isSelected { ink.signal.frame(height: min(2, height)) }
                        }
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
    }

    var body: some View {
        let bars = UsageBar.series(report, mode: mode)
        let i = point.hover.flatMap { bars.indices.contains($0) ? $0 : nil } ?? max(0, bars.count - 1)
        let current = bars.isEmpty ? nil : bars[i]
        let sum = bars.compactMap { $0 }.reduce(UsageBar(input: 0, output: 0)) {
            UsageBar(input: $0.input + $1.input, output: $0.output + $1.output)
        }
        let incomplete = bars.contains(where: { $0 == nil })
        let displayed = point.hover == nil && !bars.isEmpty ? (incomplete ? nil : sum) : current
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
                                    if layout == .braun && isActive {
                                        RoundedRectangle(cornerRadius: 3).fill(ink.value)
                                    } else if isActive {
                                        Capsule().fill(scheme == .dark ? Color.white.opacity(0.18) : Color.white)
                                            .shadow(color: .black.opacity(0.10), radius: 1, y: 1)
                                            .overlay(
                                                Capsule().strokeBorder(
                                                    Color.white.opacity(scheme == .dark ? 0.20 : 0.70),
                                                    lineWidth: 0.5)
                                            )
                                    }
                                }
                                .foregroundStyle(isActive ? (layout == .braun ? ink.paper : ink.value) : ink.note)
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .help(tab.help)
                    }
                }
                .padding(2)
                .background(Color.primary.opacity(scheme == .dark ? 0.08 : 0.055), in: Capsule())
                .layoutPriority(layout == .braun ? 1 : 0)
                Spacer(minLength: 4)
                Text(displayed.map { (point.hover == nil && (layout != .braun || !useChinese) ? units($0.total) : $0.total.formatted()) + " tokens" } ?? "—")
                    .help(displayed.map { $0.total.formatted() + " tokens" } ?? "—")
                    .font(.system(size: 12.5, weight: .semibold, design: .rounded))
                    .foregroundStyle(ink.value)
                    .monospacedDigit()
                    .lineLimit(1)
                    .minimumScaleFactor(0.80)
            }
            VStack(spacing: 3) {
                chart(bars, selected: i)
                if layout == .braun && dayMode {
                    HStack(spacing: 8) {
                        ForEach(0..<7) { index in
                            let day = Calendar.current.date(byAdding: .day, value: index - 6, to: Date())
                            Text(index == 6 ? L("今", "Now") : weekdayLabel(day))
                                .font(.system(size: 10, weight: .medium))
                                .foregroundStyle(index == i ? ink.signalText : ink.note)
                                .frame(maxWidth: .infinity)
                        }
                    }.frame(height: 14)
                }
            }
            HStack(spacing: 6) {
                if let current = displayed {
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
                        Text(point.hover == nil ? L("今日 ", "Today ") + units(report.days.last ?? 0)
                            : (i == 6 ? L("今天", "Today") : dateText(date, "MM/dd")))
                    } else {
                        Text(point.hover != nil ? "#\(i+1) · " + dateText(sample?.at, "HH:mm")
                            : L("近 \(bars.count) 次", "Last \(bars.count)"))
                    }
                } else {
                    Text(incomplete ? L("缺少缓存数据", "Cache data unavailable") : L("等待会话用量回传", "Waiting for usage data"))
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
        .help(mode.help + L("\n悬停查看明细。", "\nHover for details."))
    }
}

final class Model: ObservableObject {
    @Published var report = Report()
    @Published var compact = true
    var isStatusPanel = false
    @Published var menuContentVisible = true
    @Published var detached = false
    @Published var pointerInside = false
    var showsReturn: Bool { detached && pointerInside && !isStatusPanel }
    @Published var shortened = false
    @Published var shortGroup = ShortGroup.session
    @Published var layout = PanelLayout.overview
    var selectLayout: (PanelLayout) -> Void = { _ in }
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
    var holdingCard = false
    var offscreenPreview = false
    @Environment(\.colorScheme) private var scheme

    @Environment(\.accessibilityReduceTransparency) private var reduceTransparency

    private var frostedBraun: Bool {
        model.layout == .braun && !reduceTransparency
    }

    private var panelTint: Color {
        switch model.layout {
        case .braun:
            return ink.paper.opacity(frostedBraun ? (scheme == .dark ? 0.50 : 0.54) : 1)
        case .overview:
            return Color(rgb: scheme == .dark ? 0x151b29 : 0xecf1f9).opacity(0.44)
        }
    }

    var r: Report { model.report }
    var s: Sample? { r.current }
    var h: Quota? { r.limits[300] }
    var w: Quota? { r.limits[10080] }

    private var quotaSummary: (text: String, color: MeterStyle?) {
        switch r.quotaState {
        case .current: break
        case .syncing: return (L("同步中", "Syncing"), .unavailable)
        case .fallback: return (L("上次记录", "Last known"), .unavailable)
        }
        let hRem = h?.remaining
        let wRem = w?.remaining
        if let wRem, wRem <= 10 { return (L("周额度告急", "Weekly critical"), MeterStyle.critical) }
        if let hRem, hRem <= 10 { return (L("5 小时告急", "5h critical"), MeterStyle.critical) }
        if let wRem, wRem <= 20 { return (L("周额度偏低", "Weekly low"), MeterStyle.warning) }
        if let hRem, hRem <= 20 { return (L("5 小时偏低", "5h low"), MeterStyle.warning) }
        if hRem != nil && wRem != nil { return (L("额度充裕", "Healthy"), nil) }
        return (L("等待回传", "Awaiting"), .unavailable)
    }

    private var footerStatusColor: MeterStyle {
        if r.error != nil { return MeterStyle.critical }
        if (s?.occupancy ?? 0) >= 90 || (h?.remaining ?? 100) <= 10 || (w?.remaining ?? 100) <= 10 {
            return MeterStyle.critical
        }
        if s == nil || (s?.occupancy ?? 0) >= 80 || (h?.remaining ?? 100) <= 20 || (w?.remaining ?? 100) <= 20 {
            return MeterStyle.warning
        }
        return .capacity
    }

    private var latestUpdateDate: Date? {
        [s?.at, h?.at, w?.at].compactMap { $0 }.max()
    }

    func item(_ label: String, _ val: Double?, _ tint: MeterStyle) -> some View {
        StripItem(label: label, val: val, tint: tint, short: model.shortVisible)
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
            + (last ? r.quotaHelp : "")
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

    private var titleHelp: String {
        if model.isStatusPanel { return L("收起", "Dismiss") }
        if model.detached {
            return L("单击返回浮条，拖动移动，双击恢复贴靠", "Click to collapse · Drag to move · Double-click to reattach")
        }
        return L("单击返回浮条，拖动移动", "Click to collapse · Drag to move")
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
                Button(action: model.toggle) {
                    HStack(spacing: 6) {
                        Image(systemName: "waveform.path.ecg")
                            .font(.system(size: 14, weight: .semibold))
                            .foregroundStyle(model.layout == .braun ? Color.primary : ink.colors(.session, text: true)[0])
                        Text(L("Codex 用量", "Codex Usage"))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(ink.value)
                            .lineLimit(1)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                    .padding(.horizontal, model.isStatusPanel ? 4 : 2)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .frame(height: 36)
                    .contentShape(Rectangle())
                }
                .buttonStyle(TitleButtonStyle())
                .padding(.vertical, -5)
                .accessibilityHint(model.isStatusPanel ? L("收起", "Dismiss") : L("返回浮条", "Return to strip"))
                .help(titleHelp)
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

            .overlay(alignment: .bottom) {
                if model.layout == .braun { Rectangle().frame(height: 1).padding(.horizontal, 7).offset(y: 5) }
            }
            // Subtle embedded session selector (no hard border cage)
            SessionRowButton(
                title: r.chat?.title ?? L("选择对话", "Choose session"),
                mode: r.mode,
                pinned: r.mode == L("已锁定", "Pinned"),
                action: model.pick
            )

            if model.layout == .braun { BraunMetrics(sample: s) }
            else { OverviewMetrics(sample: s) }
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(L("账号剩余额度", "Remaining limits"))
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(ink.value)
                    Spacer()
                    HStack(spacing: 5) {
                        if model.layout == .braun && qStatus.color == nil {
                            Circle().fill(Color(rgb: 0x2b7a54)).frame(width: 5, height: 5)
                        }
                        Text(qStatus.text).font(.system(size: 11, weight: .medium))
                            .foregroundStyle(qStatus.color.map { ink.colors($0, text: true)[0] } ?? ink.note)
                    }
                }
                LimitLine(name: L("5 小时", "5 hr"), q: h)
                LimitLine(name: L("每周", "Week"), q: w)
            }
            .padding(.horizontal, model.layout == .braun ? 7 : 15)
            .frame(height: model.layout == .braun ? 122 : 134)
            .background {
                if model.layout == .braun {
                    VStack { Divider(); Spacer(); Divider() }.padding(.horizontal, 7)
                } else { Color.clear.softGlassZone(cornerRadius: 18) }
            }

            Trend(report: r, mode: model.chart, select: model.selectChart)
                .id(r.chat?.id)
                .padding(.horizontal, model.layout == .overview ? 15 : 7)
                .padding(.vertical, 12)
                .frame(height: 146)
                .background {
                    if model.layout == .overview {
                        Color.clear.softGlassZone(cornerRadius: 18)
                    } else {
                        VStack { Spacer(); Divider() }.padding(.horizontal, 7)
                    }
                }

            // Unified single footer floating cleanly inside the clear outer shell
            HStack(spacing: 6) {
                Circle()
                    .fill(model.layout == .braun && footerStatusColor != .critical ? ink.signal : ink.colors(footerStatusColor)[0])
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
        .padding(.vertical, 12)
        .padding(.horizontal, 14)
        .frame(width: 350)
        // Let the card's glass finish travelling after its labels have faded.
        .opacity(holdingCard ? 0 : 1)
        .animation(Motion.reduced ? nil : .easeInOut(duration: Motion.close * 0.43), value: holdingCard)
        .opacity(model.menuContentVisible ? 1 : 0)
        .background {
            RoundedRectangle(cornerRadius: 28, style: .continuous)
                .fill(panelTint)
        }
        .appleLiquidGlass(
            in: RoundedRectangle(cornerRadius: 28, style: .continuous),
            offscreenPreview: offscreenPreview)
        .overlay {
            if frostedBraun {
                let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
                let rim = scheme == .dark ? Color.white : Color.black
                let strength = scheme == .dark ? 0.21 : 0.085
                let reflection = LinearGradient(stops: [
                    .init(color: rim.opacity(strength), location: 0),
                    .init(color: rim.opacity(strength * 0.15), location: 0.055),
                    .init(color: rim.opacity(strength * 0.15), location: 0.945),
                    .init(color: rim.opacity(strength), location: 1)
                ], startPoint: .top, endPoint: .bottom)
                shape.strokeBorder(reflection, lineWidth: 0.7)
                    .background {
                        if scheme == .dark {
                            shape.strokeBorder(reflection, lineWidth: 3)
                                .blur(radius: 3).opacity(0.48).clipShape(shape)
                        }
                    }
                    .allowsHitTesting(false)
                    .accessibilityHidden(true)
            }
        }
    }

    var body: some View {
        Group { if model.compact && !holdingCard { strip } else { card } }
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
            .environment(\.panelLayout, model.layout)
            .contextMenu {
                Menu(PanelLayout.menuTitle) {
                    ForEach(PanelLayout.allCases, id: \.self) { layout in
                        Button { model.selectLayout(layout) } label: {
                            if model.layout == layout { Label(layout.title, systemImage: "checkmark") }
                            else { Text(layout.title) }
                        }
                    }
                }
                Divider()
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
            .background(scheme == .dark ? Color.white.opacity(0.075) : Color.white.opacity(0.83), in: shape)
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
