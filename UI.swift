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
    guard let q else { return "暂无回传" }
    let seconds = q.reset.timeIntervalSinceNow
    if seconds <= 0 { return "等待新数据" }
    let m = Int(ceil(seconds / 60))
    if m >= 1440 { return "\(m/1440) 天 \(m%1440/60) 小时后重置" }
    if m >= 60 { return "\(m/60) 小时 \(m%60) 分后重置" }
    return "\(m) 分钟后重置"
}
func dateText(_ d: Date?, _ fmt: String = "MM/dd HH:mm") -> String {
    guard let d else { return "—" }
    let f = DateFormatter()
    f.dateFormat = fmt
    return f.string(from: d)
}
let mint = Color(red: 0.05, green: 0.68, blue: 0.59)
let sky = Color(red: 0.24, green: 0.55, blue: 0.98)
let iris = Color(red: 0.57, green: 0.46, blue: 0.98)
let gold = Color(red: 0.95, green: 0.60, blue: 0.18)
let muted = Color.secondary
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
    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule().fill(tint.opacity(0.14))
                Capsule().fill(tint).frame(width: proxy.size.width * max(0, min(1, (number ?? 0) / 100)))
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
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 5) {
                Image(systemName: icon).foregroundStyle(tint)
                Text(label).font(.system(size: 12, weight: .medium))
            }
            Text(pct(value, dec: true)).font(.system(size: 29, weight: .semibold, design: .rounded))
                .monospacedDigit()
            Track(number: value, tint: tint)
            Text(sub).font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8)
        }.frame(maxWidth: .infinity, alignment: .leading)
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
                Text(resetText(q)).font(.system(size: 11)).foregroundStyle(.secondary)
            }
            Text(q != nil && q?.remaining == nil ? "待更新" : pct(q?.remaining)).font(
                .system(size: 15, weight: .semibold, design: .rounded)
            ).monospacedDigit().frame(width: 52, alignment: .trailing)
        }.help("重置时间  " + dateText(q?.reset) + "\n数据回传  " + dateText(q?.at))
    }
}
enum ShortGroup: String, CaseIterable {
    case session, quotas
    var title: String {
        self == .session ? "左半 · 上下文与缓存" : "右半 · 5 小时与周额度"
    }
}
enum UsageMode: String, CaseIterable {
    case fresh, total, days
    var label: String {
        switch self {
        case .fresh: return "新增用量"
        case .total: return "请求总量"
        case .days: return "近 7 天"
        }
    }
    var help: String {
        switch self {
        case .fresh: return "每柱代表一次请求。柱高为未命中缓存的输入加输出，不等于订阅扣费。最右侧是最新请求。"
        case .total: return "每柱代表一次请求。柱高为全部输入（含缓存）加输出。最右侧是最新请求。"
        case .days: return "每柱代表一天。按本地日期汇总未归档主会话的输入和输出，含缓存输入。最右侧是今天。"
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
                                if bar.output > 0 { mint.frame(height: outHeight) }
                                if bar.input > 0 {
                                    (dayMode ? mint : sky).frame(height: max(0, height - outHeight))
                                }
                            }
                            .frame(width: width, height: height, alignment: .bottom)
                            .clipShape(RoundedRectangle(cornerRadius: min(2.5, height * 0.35)))
                            .opacity(n == selected ? 1 : 0.67)
                        } else {
                            Text("–").font(.caption2).foregroundStyle(.secondary)
                        }
                    }.frame(width: width, height: barHeight, alignment: .bottom)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel(
                            (dayMode ? "第 \(n+1) 天" : "第 \(n+1) 次请求")
                                + (bar.map { "，\($0.total) tokens" } ?? "，暂无记录"))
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
                Text("暂无请求").font(.caption).foregroundStyle(.secondary)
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
                ForEach(UsageMode.allCases, id: \.self) { tab in
                    Button {
                        point.hover = nil
                        select(tab)
                    } label: {
                        Text(tab.label)
                            .font(.system(size: 11.5, weight: mode == tab ? .semibold : .medium))
                            .padding(.horizontal, 5).frame(height: 22)
                            .background(
                                mode == tab ? Color.primary.opacity(0.09) : Color.clear,
                                in: RoundedRectangle(cornerRadius: 6)
                            )
                            .foregroundStyle(mode == tab ? Color.primary : muted)
                            .contentShape(Rectangle())
                    }.buttonStyle(.plain).help(tab.help)
                }
                Spacer(minLength: 2)
                Text(current.map { $0.total.formatted() + " tokens" } ?? "—")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .foregroundStyle(.primary).monospacedDigit().lineLimit(1).minimumScaleFactor(0.78)
            }
            chart(bars, selected: i)
            HStack {
                if dayMode {
                    let date = Calendar.current.date(byAdding: .day, value: i - 6, to: Date())
                    Text(i == 6 ? "今天" : dateText(date, "MM/dd"))
                    Spacer()
                    Text("本机主会话 · 含缓存输入")
                    Spacer()
                    Text("合计 " + units(report.days.reduce(0, +)))
                } else {
                    legend(sky, mode == .fresh ? "未命中输入" : "输入（含缓存）", current?.input)
                    Spacer()
                    legend(mint, "输出", sample?.output)
                    Spacer()
                    Text("命中率 " + pct(sample?.rate, dec: true))
                }
            }.frame(height: 15)
            HStack {
                if dayMode {
                    Text("每天一柱，左早右晚")
                    Spacer()
                    Text("悬停查看当日用量")
                } else if let sample {
                    Text("请求 \(i+1)/\(bars.count)   " + dateText(sample.at, "HH:mm:ss"))
                    Spacer()
                    if i > 0 {
                        let diff = sample.context - recent[i - 1].context
                        Text("上下文 " + (diff >= 0 ? "+" : "−") + units(abs(diff)))
                    }
                } else {
                    Text("等待会话用量回传")
                }
            }.frame(height: 13)
        }.font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.82)
            .help(mode.help + "\n悬停查看明细，柱高按当前图中的最大值等比例缩放。")
    }
}
final class Model: ObservableObject {
    @Published var report = Report()
    @Published var compact = true
    @Published var shortened = false
    @Published var shortGroup = ShortGroup.session
    @Published var chart = UsageMode.fresh
    var changeLength: () -> Void = {}
    var selectGroup: (ShortGroup) -> Void = { _ in }
    var selectChart: (UsageMode) -> Void = { _ in }
    var shortVisible: Bool { compact && shortened }
    var lengthAction: String { shortVisible ? "恢复完整状态条" : "缩为短条" }
    var toggle: () -> Void = {}, options: () -> Void = {}, pick: () -> Void = {}, hide: () -> Void = {}
}
struct Viewer: View {
    @ObservedObject var model: Model
    @Environment(\.colorScheme) var scheme
    var r: Report { model.report }
    var s: Sample? { r.current }
    var h: Quota? { r.limits[300] }
    var w: Quota? { r.limits[10080] }
    func item(_ label: String, _ val: Double?, _ tint: Color) -> some View {
        HStack(spacing: model.shortVisible ? 2 : 4) {
            Donut(number: val, tint: tint)
            Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
            Text(pct(val)).font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit()
                .lineLimit(1).minimumScaleFactor(0.85)
                .frame(width: 36, alignment: .leading)
        }
    }
    func icon(_ symbol: String, _ title: String, _ action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol).frame(width: 22, height: 24).contentShape(Rectangle())
        }
        .buttonStyle(.plain).foregroundStyle(.secondary).help(title).accessibilityLabel(title)
    }
    var grip: some View {
        Button(action: model.changeLength) {
            Image(systemName: "circle.grid.2x2.fill").font(.system(size: 11))
                .foregroundStyle(model.shortVisible ? mint : muted)
                .frame(width: 22, height: 30).contentShape(Rectangle())
        }.buttonStyle(.plain).accessibilityLabel(model.lengthAction)
            .help("单击" + model.lengthAction + "，按住拖动，双击恢复贴靠")
    }
    var strip: some View {
        let short = model.shortVisible
        let first = !short || model.shortGroup == .session
        let last = !short || model.shortGroup == .quotas
        let label = short ? (first ? "上下文占用、缓存命中率" : "5 小时剩余、周剩余") : "上下文占用、缓存命中率、5 小时剩余、周剩余"
        let hint = "\(r.chat?.title ?? "等待会话") · \(r.mode)\n\(label)\n单击展开，双击恢复贴靠"
        return HStack(spacing: short ? 3 : 6) {
            grip
            Button(action: model.toggle) {
                HStack(spacing: short ? 3 : 6) {
                    if first {
                        item("上下文", s?.occupancy, contextColor(s?.occupancy))
                        item("缓存", s?.rate, sky)
                    }
                    if !short { Divider().frame(height: 14) }
                    if last {
                        item(short ? "5 小时" : "5h", h?.remaining, quotaColor(h?.remaining, iris))
                        item(short ? "每周" : "周", w?.remaining, quotaColor(w?.remaining, gold))
                    }
                    if !short {
                        Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold))
                            .foregroundStyle(.secondary)
                    }
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
                .help(hint)
        }.padding(.leading, short ? 5 : 7).padding(.trailing, short ? 6 : 14).frame(
            width: short ? 210 : nil, height: 38)
    }
    var card: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 4) {
                grip
                Image(systemName: "waveform.path.ecg").font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(mint)
                Text("Codex 用量").font(.system(size: 15, weight: .semibold))
                Spacer()
                icon("ellipsis.circle", "设置", model.options)
                icon("chevron.up", "收起", model.toggle)
                icon("xmark", "隐藏悬浮窗", model.hide)
            }
            Button(action: model.pick) {
                HStack(spacing: 6) {
                    Image(systemName: r.mode == "已锁定" ? "pin.fill" : "bubble.left").foregroundStyle(
                        .secondary)
                    Text(r.chat?.title ?? "选择对话").lineLimit(1)
                    Spacer()
                    Text(r.mode).font(.system(size: 11)).foregroundStyle(.secondary)
                    Image(systemName: "chevron.down").font(.system(size: 10)).foregroundStyle(.secondary)
                }.padding(.horizontal, 10).frame(height: 32).background(
                    Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 9))
            }.buttonStyle(.plain).help("选择会话或恢复自动跟随")
            HStack(spacing: 18) {
                Tile(
                    label: "上下文占用", value: s?.occupancy, tint: contextColor(s?.occupancy),
                    sub: s.map { units($0.context) + " / " + units($0.window) } ?? "等待请求",
                    icon: "rectangle.stack"
                )
                .help("最近一次请求的总 Token 数 ÷ 实际上下文窗口。压缩和待发消息可能造成差异。")
                Divider().frame(height: 91)
                Tile(
                    label: "缓存命中率", value: s?.rate, tint: sky,
                    sub: s.map { ($0.cached < 0 ? "—" : units($0.cached)) + " / " + units($0.input) }
                        ?? "等待请求", icon: "bolt.fill"
                )
                .help("最近一次请求的缓存输入 ÷ 全部输入")
            }
            Divider()
            HStack {
                Text("账号剩余额度").fontWeight(.semibold)
                Spacer()
                Text("回传 " + dateText([h?.at, w?.at].compactMap { $0 }.max())).foregroundStyle(.secondary)
                    .font(.system(size: 11))
            }
            LimitLine(name: "5 小时", q: h, tint: iris)
            LimitLine(name: "每周", q: w, tint: gold)
            Divider()
            Trend(report: r, mode: model.chart, select: model.selectChart).id(r.chat?.id)
            Divider()
            HStack(spacing: 5) {
                Circle().fill(s == nil ? gold : mint).frame(width: 6, height: 6)
                Text(r.error ?? (r.compacted ? "压缩后等待请求" : (r.chat?.model.uppercased() ?? "等待数据"))).lineLimit(
                    1)
                Spacer()
                Text("请求 " + dateText(s?.at))
            }.font(.system(size: 11, weight: .medium)).foregroundStyle(.secondary)
        }.padding(.horizontal, 18).padding(.vertical, 14).frame(width: 350)
    }
    var body: some View {
        Group { if model.compact { strip } else { card } }
            .font(.system(size: 13)).fixedSize()
            .background(
                (scheme == .dark
                    ? Color(red: 0.095, green: 0.11, blue: 0.145) : Color(red: 0.983, green: 0.989, blue: 1))
                    .opacity(0.99)
            )
            .clipShape(RoundedRectangle(cornerRadius: 19, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 19, style: .continuous).strokeBorder(
                    Color.primary.opacity(0.14), lineWidth: 1)
            )
            .contextMenu {
                Button(model.lengthAction, action: model.changeLength)
                Menu("短条保留") {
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
                Button("选择会话", action: model.pick)
                Button(model.compact ? "展开" : "收起", action: model.toggle)
                Button("隐藏悬浮窗", action: model.hide)
            }
    }
}
