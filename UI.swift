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
final class FocusPoint: ObservableObject {
    @Published var dayMode = false
    @Published var hover: Int?
}
struct Trend: View {
    var report: Report
    @StateObject private var point = FocusPoint()
    var dayMode: Bool {
        get { point.dayMode }
        nonmutating set { point.dayMode = newValue }
    }
    var hover: Int? {
        get { point.hover }
        nonmutating set { point.hover = newValue }
    }
    var body: some View {
        let recent = Array(report.samples.suffix(24))
        let values = dayMode ? report.days.map(Double.init) : recent.map { $0.rate ?? 0 }
        let maxVal = dayMode ? max(1, values.max() ?? 0) : 100
        let i = hover.flatMap { values.indices.contains($0) ? $0 : nil } ?? max(0, values.count - 1)
        VStack(spacing: 8) {
            HStack {
                Button("请求缓存") {
                    dayMode = false
                    hover = nil
                }.foregroundStyle(dayMode ? muted : Color.primary)
                Divider().frame(height: 11)
                Button("近 7 天") {
                    dayMode = true
                    hover = nil
                }.foregroundStyle(dayMode ? Color.primary : muted)
                Spacer()
                if dayMode {
                    let date = Calendar.current.date(byAdding: .day, value: i - 6, to: Date())
                    Text(
                        (i == 6 ? "今天" : dateText(date, "MM/dd")) + "   " + units(report.days[i]) + " tokens")
                } else if !recent.isEmpty {
                    Text(dateText(recent[i].at, "HH:mm:ss") + "   " + pct(recent[i].rate, dec: true))
                }
            }.font(.system(size: 12, weight: .medium)).buttonStyle(.plain)
            HStack(alignment: .bottom, spacing: dayMode ? 9 : 4) {
                if values.isEmpty { Text("暂无请求").foregroundStyle(.secondary) }
                ForEach(values.indices, id: \.self) { n in
                    ZStack(alignment: .bottom) {
                        RoundedRectangle(cornerRadius: 3).fill(Color.primary.opacity(0.04)).frame(height: 36)
                        RoundedRectangle(cornerRadius: 3).fill(dayMode ? mint : sky).opacity(
                            i == n ? 1 : 0.43
                        )
                        .frame(height: max(1, 36 * values[n] / maxVal))
                    }.contentShape(Rectangle()).onHover { inside in
                        if inside { hover = n } else if hover == n { hover = nil }
                    }
                }
            }.frame(height: 36)
            HStack {
                if dayMode {
                    Text("本机主会话 · 含缓存输入")
                    Spacer()
                    Text("合计 " + units(report.days.reduce(0, +)))
                } else if !recent.isEmpty {
                    let s = recent[i]
                    Text("输入 " + units(s.input))
                    Spacer()
                    Text("命中 " + (s.cached >= 0 ? units(s.cached) : "—"))
                    Spacer()
                    Text("输出 " + units(s.output))
                    if i > 0 {
                        let change = s.context - recent[i - 1].context
                        Spacer()
                        Text("上下文 " + (change >= 0 ? "+" : "−") + units(abs(change)))
                    }
                }
            }.font(.system(size: 11)).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8).frame(
                height: 15)
        }.help(dayMode ? "按本地日期统计未归档主会话的输入和输出，含重复缓存，不代表额度消耗。" : "最近 24 次请求，悬停查看时间和明细。命中率为缓存输入除以输入。")
    }
}
final class Model: ObservableObject {
    @Published var report = Report()
    @Published var compact = true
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
        HStack(spacing: 4) {
            Donut(number: val, tint: tint)
            Text(label).font(.system(size: 11)).foregroundStyle(.secondary)
            Text(pct(val)).font(.system(size: 12, weight: .semibold, design: .rounded)).monospacedDigit()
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
        Image(systemName: "circle.grid.2x2.fill").font(.system(size: 11)).foregroundStyle(.secondary)
            .frame(width: 21, height: 30).contentShape(Rectangle()).help("按住任意位置拖动，双击恢复贴靠")
    }
    var strip: some View {
        HStack(spacing: 7) {
            grip
            Button(action: model.toggle) {
                HStack(spacing: 6) {
                    item("上下文", s?.occupancy, contextColor(s?.occupancy))
                    item("缓存", s?.rate, sky)
                    Divider().frame(height: 14)
                    item("5h", h?.remaining, quotaColor(h?.remaining, iris))
                    item("周", w?.remaining, quotaColor(w?.remaining, gold))
                    Image(systemName: "chevron.down").font(.system(size: 10, weight: .bold)).foregroundStyle(
                        .secondary)
                }.contentShape(Rectangle())
            }.buttonStyle(.plain)
                .help((r.chat?.title ?? "等待会话") + " · " + r.mode + "\n上下文占用、缓存命中率、5 小时剩余、周剩余\n单击展开，双击恢复贴靠")
        }.padding(.leading, 7).padding(.trailing, 14).frame(height: 38)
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
            Trend(report: r).id(r.chat?.id)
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
                Button("选择会话", action: model.pick)
                Button(model.compact ? "展开" : "收起", action: model.toggle)
                Button("隐藏悬浮窗", action: model.hide)
            }
    }
}
