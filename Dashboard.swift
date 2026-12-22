import SwiftUI

private func percentLabel(_ value: Double?) -> String {
    pct(value, dec: value != 100)
}

struct OverviewMetrics: View {
    let sample: Sample?
    private let ink = PanelInk()

    private func column(_ isContext: Bool) -> some View {
        let value = isContext ? sample?.occupancy : sample?.rate
        let style = isContext ? MeterStyle.context(value) : (value == nil ? .unavailable : .session)
        let detail = sample.map { s in
            isContext
                ? units(s.context) + " / " + (s.window > 0 ? units(s.window) : "—")
                : (s.rate == nil ? "—" : units(s.cached)) + " / " + units(s.input)
        }
        return VStack(alignment: .leading, spacing: 7) {
            HStack(spacing: 5) {
                Image(systemName: isContext ? "rectangle.stack" : "bolt.fill")
                    .foregroundStyle(ink.gradient(style, text: true))
                Text(isContext ? L("上下文占用", "Context used") : L("缓存命中", "Cache hit"))
                    .foregroundStyle(ink.label)
                if style == .warning || style == .critical {
                    Image(systemName: "exclamationmark.circle")
                        .foregroundStyle(ink.gradient(style, text: true))
                        .accessibilityLabel(L("临近压缩", "High context usage"))
                }
            }
            .font(.system(size: 12.5, weight: .medium))
            Text(percentLabel(value))
                .font(.system(size: 30, weight: .semibold, design: .rounded))
                .foregroundStyle(ink.gradient(style, text: true))
                .monospacedDigit()
            Track(number: value, tint: style)
            Text(detail ?? L("等待请求", "Waiting for request"))
                .font(.system(size: 11.5)).foregroundStyle(ink.note)
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .help(
            isContext
                ? L(
                    "最近一次请求的总用量 ÷ 上下文窗口，达到 80% 时提醒。",
                    "Latest total tokens divided by the context window. Warning at 80%.")
                : L("最近一次请求的缓存输入 ÷ 全部输入", "Cached input divided by total input for the latest request"))
    }

    var body: some View {
        HStack(spacing: 14) {
            column(true)
            Divider().frame(height: 94)
            column(false)
        }
        .padding(.horizontal, 15)
        .frame(height: 122)
        .softGlassZone(cornerRadius: 18)
    }
}

private struct DialTicks: Shape {
    func path(in rect: CGRect) -> Path {
        var result = Path()
        let radius = min(rect.width, rect.height) / 2
        for tick in 0..<60 {
            let angle = CGFloat(tick) * .pi / 30
            func point(_ r: CGFloat) -> CGPoint {
                CGPoint(x: rect.midX + cos(angle) * r, y: rect.midY + sin(angle) * r)
            }
            result.move(to: point(radius - (tick.isMultiple(of: 5) ? 5 : 3)))
            result.addLine(to: point(radius))
        }
        return result
    }
}

private struct Dial: View {
    let occupancy: Double?
    private let ink = PanelInk()

    var body: some View {
        let style = MeterStyle.context(occupancy)
        ZStack {
            DialTicks().stroke(ink.note.opacity(0.54), lineWidth: 1)
            Circle().stroke(Color.primary.opacity(0.095), lineWidth: 9).padding(11)
            Circle().trim(from: 0, to: min(1, max(0, (occupancy ?? 0) / 100)))
                .stroke(ink.gradient(style), style: StrokeStyle(lineWidth: 9, lineCap: .round))
                .rotationEffect(.degrees(-90)).padding(11)
            VStack(spacing: 3) {
                Text(L("上下文占用", "Context used")).font(.system(size: 12)).foregroundStyle(ink.label)
                Text(percentLabel(occupancy))
                    .font(.system(size: 26, weight: .semibold, design: .rounded))
                    .monospacedDigit().foregroundStyle(ink.value)
                    .lineLimit(1).minimumScaleFactor(0.78)
            }
            .frame(width: 99)
        }
        .frame(width: 134, height: 134)
        .accessibilityElement(children: .combine)
    }
}

private struct Segments: Shape {
    func path(in rect: CGRect) -> Path {
        var path = Path()
        let step = (rect.width + 1.5) / 20
        for n in 0..<20 {
            path.addRect(CGRect(x: CGFloat(n) * step, y: 0, width: max(0, step - 1.5), height: rect.height))
        }
        return path
    }
}

private struct SegmentedQuota: View {
    let quota: Quota?
    let weekly: Bool
    private let ink = PanelInk()

    var body: some View {
        let value = quota?.remaining
        let style = MeterStyle.quota(value, weekly: weekly)
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 3) {
                Text(weekly ? L("每周剩余", "Week left") : L("5 小时剩余", "5 hr left"))
                    .font(.system(size: 12, weight: .medium)).foregroundStyle(ink.label)
                Spacer(minLength: 0)
                Text(pct(value)).font(.system(size: 18, weight: .semibold, design: .rounded))
                    .monospacedDigit().foregroundStyle(ink.gradient(style, text: true))
            }
            GeometryReader { proxy in
                ZStack(alignment: .leading) {
                    Color.primary.opacity(0.10)
                    ink.gradient(style).frame(width: proxy.size.width * min(1, max(0, (value ?? 0) / 100)))
                }
                .mask(Segments())
                .clipShape(RoundedRectangle(cornerRadius: 2))
            }.frame(height: 9)
            Text(resetText(quota)).font(.system(size: 11.5)).foregroundStyle(ink.note)
        }
        .lineLimit(1).minimumScaleFactor(0.8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .help(
            L("重置时间  ", "Resets  ") + dateText(quota?.reset) + L("\n数据回传  ", "\nUpdated  ")
                + dateText(quota?.at))
    }
}

struct InstrumentMetrics: View {
    let sample: Sample?
    let hourly: Quota?
    let weekly: Quota?
    private let ink = PanelInk()

    static func remaining(_ sample: Sample?) -> Int? {
        guard let sample, sample.window > 0, sample.context >= 0 else { return nil }
        return max(0, sample.window - sample.context)
    }

    private var details: some View {
        let available = Self.remaining(sample)
        return VStack(alignment: .leading, spacing: 4) {
            Text(L("剩余容量", "Available"))
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(available.map(units) ?? "—")
                    .font(.system(size: 23, weight: .semibold, design: .rounded))
                    .foregroundStyle(ink.value)
                Text("tokens").font(.system(size: 11))
            }
            Text(
                sample.map { units($0.context) + " / " + ($0.window > 0 ? units($0.window) : "—") } ?? "— / —"
            )
            .font(.system(size: 11.5)).foregroundStyle(ink.note)
            Divider().padding(.vertical, 4)
            Label(L("缓存命中", "Cache hit"), systemImage: "bolt.fill")
            Text(percentLabel(sample?.rate))
                .font(.system(size: 22, weight: .semibold, design: .rounded))
                .foregroundStyle(ink.gradient(sample?.rate == nil ? .unavailable : .session, text: true))
                .help(
                    sample.map {
                        ($0.rate == nil ? "—" : $0.cached.formatted()) + " / " + $0.input.formatted()
                    } ?? "—")
        }
        .font(.system(size: 12, weight: .medium)).foregroundStyle(ink.label)
        .lineLimit(1).minimumScaleFactor(0.8)
        .frame(width: 134, alignment: .leading)
    }

    var body: some View {
        VStack(spacing: 0) {
            HStack(spacing: 22) {
                Dial(occupancy: sample?.occupancy)
                details
            }.frame(height: 158)
            HStack(spacing: 22) {
                SegmentedQuota(quota: hourly, weekly: false)
                SegmentedQuota(quota: weekly, weekly: true)
            }
            .frame(height: 108)
            .overlay(alignment: .top) { Divider() }
            .overlay(alignment: .bottom) { Divider() }
        }
        .padding(.horizontal, 7)
    }
}

// Each run ends at an unknown value. Never draw through missing telemetry.
struct UsageCurve: View {
    let bars: [UsageBar?]
    let selected: Int
    let daily: Bool
    private let ink = PanelInk()
    @Environment(\.colorScheme) private var scheme

    var body: some View {
        let peak = CGFloat(max(1, bars.compactMap { $0?.total }.max() ?? 0))
        let color = ink.input
        let surface = Color(rgb: scheme == .dark ? 0x182c48 : 0xe1efff)
        Canvas { context, size in
            let step = size.width / CGFloat(max(bars.count, 1))
            let bottom = size.height - 4
            var line = Path()
            var area = Path()
            var dots = Path()
            var focus = Path()
            var previous: CGPoint?
            var first: CGFloat = 0
            func finish() {
                guard let previous else { return }
                area.addLine(to: CGPoint(x: previous.x, y: bottom))
                area.addLine(to: CGPoint(x: first, y: bottom))
                area.closeSubpath()
            }
            for (index, bar) in bars.enumerated() {
                guard let bar else {
                    finish()
                    previous = nil
                    continue
                }
                let point = CGPoint(
                    x: (CGFloat(index) + 0.5) * step,
                    y: bottom - (bottom - 4) * CGFloat(bar.total) / peak)
                if let last = previous {
                    let mid = (point.x + last.x) / 2
                    let c1 = CGPoint(x: mid, y: last.y)
                    let c2 = CGPoint(x: mid, y: point.y)
                    line.addCurve(to: point, control1: c1, control2: c2)
                    area.addCurve(to: point, control1: c1, control2: c2)
                } else {
                    first = point.x
                    line.move(to: point)
                    area.move(to: point)
                }
                if index == selected {
                    focus.addEllipse(in: CGRect(x: point.x - 4, y: point.y - 4, width: 8, height: 8))
                } else if daily || previous == nil || index == bars.count - 1 || bars[index + 1] == nil {
                    dots.addEllipse(in: CGRect(x: point.x - 2.5, y: point.y - 2.5, width: 5, height: 5))
                }
                previous = point
            }
            finish()
            context.fill(
                area,
                with: .linearGradient(
                    Gradient(colors: [color.opacity(0.32), color.opacity(0.015)]),
                    startPoint: .zero, endPoint: CGPoint(x: 0, y: bottom)))
            context.stroke(line, with: .color(color), lineWidth: 2.2)
            context.fill(dots, with: .color(surface))
            context.stroke(dots, with: .color(color), lineWidth: 1.5)
            context.fill(focus, with: .color(color))
            context.stroke(focus, with: .color(surface), lineWidth: 1.8)
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(L("用量趋势", "Usage trend"))
        .accessibilityValue(bars.map { $0?.total.formatted() ?? "—" }.joined(separator: ", "))
    }
}

struct StripItem: View {
    let label: String
    let val: Double?
    let tint: MeterStyle
    let short: Bool
    private let ink = PanelInk()

    var body: some View {
        HStack(spacing: short ? 2 : 4) {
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
}
