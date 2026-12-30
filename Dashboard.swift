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

struct LimitScale: View {
    let remaining: Double?
    let style: MeterStyle
    @Environment(\.panelLayout) private var layout
    @Environment(\.colorScheme) private var scheme
    @Environment(\.colorSchemeContrast) private var contrast
    private let ink = PanelInk()

    private var fill: Color {
        guard style == .capacity else { return ink.colors(style)[0] }
        if layout == .braun || contrast == .increased { return ink.value }
        return Color(rgb: scheme == .dark ? 0x88bfa3 : 0x39795b)
    }

    var body: some View {
        Canvas { context, size in
            let width = size.width
            let mid = size.height / 2
            let end = width * min(1, max(0, (remaining ?? 0) / 100))
            let color = fill
            let track = Path(CGRect(x: 0, y: mid - 1.5, width: width, height: 3))
            if layout == .braun {
                context.fill(track, with: .color(ink.note.opacity(0.17)))
                context.fill(Path(CGRect(x: 0, y: mid - 1.5, width: end, height: 3)), with: .color(color))
                context.fill(Path(CGRect(x: width / 2, y: mid - 2, width: 1, height: 4)), with: .color(ink.paper))
            } else {
                let rail = CGRect(x: 0, y: mid - 2.5, width: width, height: 5)
                context.fill(Path(roundedRect: rail, cornerRadius: 2.5), with: .color(ink.note.opacity(0.18)))
                if end > 0 {
                    let bar = CGRect(x: 0, y: rail.minY, width: end, height: rail.height)
                    context.fill(Path(roundedRect: bar, cornerRadius: min(2.5, end / 2)), with: .color(color))
                }
            }
        }.frame(height: layout == .braun ? 4 : 8).accessibilityHidden(true)
    }
}

struct BraunMetrics: View {
    let sample: Sample?
    private let ink = PanelInk()
    private var occupancy: Double? { sample?.occupancy }

    private func figure(_ value: Double?, size: CGFloat) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 1) {
            Text(percentLabel(value).replacingOccurrences(of: "%", with: ""))
                .font(.system(size: size, weight: size > 30 ? .light : .regular))
                .tracking(-size * 0.045)
            if value != nil { Text("%").font(.system(size: size * 0.49)).foregroundStyle(ink.note) }
        }.accessibilityElement(children: .ignore).accessibilityLabel(percentLabel(value))
    }

    var body: some View {
        VStack(spacing: 9) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 6) {
                        Text(L("上下文占用", "Context")).foregroundStyle(ink.note)
                        if let occupancy, occupancy >= 80 {
                            Text(occupancy >= 90 ? L("● 占用过高", "● Critical") : L("● 临近压缩", "● High"))
                                .foregroundStyle(occupancy >= 90 ? ink.colors(.critical, text: true)[0] : ink.signalText)
                        }
                    }
                    figure(occupancy, size: 45)
                }.frame(maxWidth: .infinity, alignment: .leading)
                Divider().frame(height: 60)
                VStack(alignment: .trailing, spacing: 4) {
                    Text(L("缓存命中", "Cache hit")).foregroundStyle(ink.note)
                    figure(sample?.rate, size: 22)
                    Text(sample.map { ($0.rate == nil ? "—" : units($0.cached)) + " / " + units($0.input) } ?? "—")
                        .font(.system(size: 10, design: .monospaced)).foregroundStyle(ink.note)
                }.frame(width: 103, alignment: .trailing)
            }
            GeometryReader { g in
                let width = g.size.width
                let fill = min(1, max(0, (occupancy ?? 0) / 100))
                ZStack(alignment: .leading) {
                    Rectangle().fill(ink.note.opacity(0.16))
                    Rectangle().fill((occupancy ?? 0) >= 90 ? ink.colors(.critical)[0] : ink.signal)
                        .frame(width: width * fill)
                    ForEach(1..<4) { index in
                        Rectangle().fill(ink.paper).frame(width: 1).offset(x: width * CGFloat(index) / 4)
                    }
                }
            }.frame(height: 4)
            HStack {
                Text(sample.map { units($0.context) + " / " + ($0.window > 0 ? units($0.window) : "—") } ?? "—")
                Spacer()
                Text("0 · 25 · 50 · 75 · 100").accessibilityHidden(true)
            }.font(.system(size: 10.5, design: .monospaced)).foregroundStyle(ink.note)
        }
        .font(.system(size: 11.5, weight: .medium)).lineLimit(1).minimumScaleFactor(0.75)
        .frame(height: 134).padding(.horizontal, 7)
        .overlay(alignment: .top) { Divider().padding(.horizontal, 7) }
    }
}
