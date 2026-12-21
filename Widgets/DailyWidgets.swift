import WidgetKit
import SwiftUI
import AppIntents
import ActivityKit

// MARK: - Дані

struct DailyEntry: TimelineEntry {
    let date: Date
    let v: VView?
    let next: Int
    let button: Bool
}

/// Знімки на 26 годин наперед: новий запис щоразу, коли змінюється поточна справа.
/// Перехід після опівночі та зміна літнього часу обчислюються в Europe/Madrid.
struct DailyProvider: TimelineProvider {
    func placeholder(in context: Context) -> DailyEntry { DailyEntry(date: Date(), v: nil, next: 3, button: true) }

    func getSnapshot(in context: Context, completion: @escaping (DailyEntry) -> Void) {
        guard DailyShared.isShared else { completion(placeholder(in: context)); return }
        let e = Engine.shared
        e.refreshIfNeeded()
        guard e.hasPersonalData else { completion(placeholder(in: context)); return }
        completion(DailyEntry(date: Date(), v: e.view(), next: settingNext(e), button: e.bool("app.widgetButton")))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DailyEntry>) -> Void) {
        guard DailyShared.isShared else {
            completion(Timeline(entries: [placeholder(in: context)], policy: .after(Date().addingTimeInterval(3600))))
            return
        }
        let e = Engine.shared
        e.refreshIfNeeded()
        guard e.hasPersonalData else {
            completion(Timeline(entries: [placeholder(in: context)], policy: .after(Date().addingTimeInterval(3600))))
            return
        }
        KeychainBridge.markWidgetSeen()
        let now = Date(), n = settingNext(e), btn = e.bool("app.widgetButton")
        var views = e.timeline(from: now, count: 40)
        if views.isEmpty, let v = e.view(now) { views = [v] }
        var entries = views.map { DailyEntry(date: max(now, $0.date0), v: $0, next: n, button: btn) }
        if entries.isEmpty { entries = [DailyEntry(date: now, v: nil, next: n, button: btn)] }
        // Наступне оновлення: після останнього знімка або щонайпізніше через 6 годин.
        let last = entries.last?.date ?? now
        completion(Timeline(entries: entries, policy: .after(min(last.addingTimeInterval(60), now.addingTimeInterval(6 * 3600)))))
    }

    private func settingNext(_ e: Engine) -> Int { min(3, max(2, e.int("app.widgetNext"))) }
}

// MARK: - Спільні частини

struct WRing: View {
    let pct: Int
    var line: CGFloat = 3.5
    var body: some View {
        ZStack {
            Circle().stroke(Color.primary.opacity(0.18), lineWidth: line)
            Circle().trim(from: 0, to: max(0.001, CGFloat(pct) / 100)).stroke(Color.primary, style: StrokeStyle(lineWidth: line, lineCap: .round)).rotationEffect(.degrees(-90))
            Text("\(pct)%").font(.system(size: 9, weight: .bold).monospacedDigit()).minimumScaleFactor(0.7)
        }
        .widgetAccentable()
        .accessibilityLabel("Виконано \(pct)%")
    }
}

/// «ще 12 хв» або «через 12 хв»: живий текст, оновлюється системою без перезавантаження.
struct Countdown: View {
    let v: VView
    var body: some View {
        if let end = v.countdown, end > v.date0 {
            HStack(spacing: 3) { Text(v.cd); Text(end, style: .relative) }
        } else if v.next != nil, v.nextDate > Date() {
            HStack(spacing: 3) { Text("через"); Text(v.nextDate, style: .relative) }
        } else if v.curEnd > Date() && v.curEnd.timeIntervalSince(v.curStart) > 60 && v.timerMs > 0 {
            HStack(spacing: 3) { Text("ще"); Text(v.curEnd, style: .relative) }
        }
    }
}

struct DoneButton: View {
    @Environment(\.widgetRenderingMode) private var renderingMode
    let v: VView
    var body: some View {
        if let a = v.mainAction {
            Button(intent: BlockActionIntent(action: a.id, arg: a.arg, minutes: a.n, expectedDay: v.key)) {
                Label(a.t, systemImage: a.icon.isEmpty ? "checkmark" : a.icon)
                    .font(.system(size: 12, weight: .semibold))
                    .labelStyle(.titleAndIcon)
                    .lineLimit(1)
                    .minimumScaleFactor(0.72)
                    .padding(.horizontal, 7)
                    .frame(maxWidth: .infinity, minHeight: 32)
                    .foregroundStyle(.primary)
                    .background {
                        if renderingMode == .fullColor { Capsule().fill(Color.primary.opacity(0.08)) }
                    }
                    .overlay { Capsule().strokeBorder(Color.primary.opacity(0.42), lineWidth: 1) }
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(a.t)
        }
    }
}

func dayHeader(_ d: Date) -> String {
    let f = DateFormatter(); f.locale = DailyFormat.uk; f.timeZone = DailyFormat.tz; f.dateFormat = "EEE, d MMM"
    return f.string(from: d).uppercased()
}

func timeRange(_ b: VBlock) -> String { DailyFormat.hmMin(Int(b.s)) }

// MARK: - Малий

struct SmallView: View {
    let v: VView
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            HStack(alignment: .top) {
                Image(systemName: v.symbol).font(.system(size: 15, weight: .semibold))
                Spacer()
                WRing(pct: v.progress.pct).frame(width: 26, height: 26)
            }
            Spacer(minLength: 4)
            Text(v.label.uppercased()).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
            Text(v.title).font(.system(size: 16, weight: .bold)).lineLimit(2).minimumScaleFactor(0.85).widgetAccentable()
            Countdown(v: v).font(.system(size: 12, weight: .medium).monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: 4)
            if let n = v.next {
                Text((n.at.isEmpty ? "" : n.at + " ") + n.t).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            }
        }
        .widgetURL(URL(string: "daily://block/" + v.id))
    }
}

// MARK: - Середній 4×2

struct MediumView: View {
    let v: VView
    let next: Int
    let button: Bool
    var body: some View {
        HStack(alignment: .top, spacing: 14) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(spacing: 5) {
                    Image(systemName: v.symbol).font(.system(size: 11, weight: .semibold))
                    Text(v.label.uppercased()).font(.system(size: 10, weight: .semibold)).lineLimit(1)
                }
                .foregroundStyle(.secondary)
                Text(v.title).font(.system(size: 17, weight: .bold)).lineLimit(2).minimumScaleFactor(0.85).padding(.top, 3).widgetAccentable()
                VStack(alignment: .leading, spacing: 2) {
                    if v.countdown != nil && !v.sub.isEmpty { Text(v.sub) }
                    if !v.time.isEmpty { Text(v.time).monospacedDigit() }
                    Countdown(v: v)
                }
                .font(.system(size: 11, weight: .medium).monospacedDigit()).foregroundStyle(.secondary).lineLimit(1).minimumScaleFactor(0.8).padding(.top, 3)
                Spacer(minLength: 6)
                if button, v.mainAction != nil { DoneButton(v: v) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetURL(URL(string: "daily://block/" + v.id))

            VStack(alignment: .leading, spacing: 0) {
                HStack {
                    Text(dayHeader(v.date0)).font(.system(size: 10, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
                    Spacer()
                    WRing(pct: v.progress.pct, line: 3).frame(width: 24, height: 24)
                }
                Spacer(minLength: 4)
                VStack(alignment: .leading, spacing: 7) {
                    ForEach(Array(v.up.prefix(next).enumerated()), id: \.offset) { _, b in
                        Link(destination: URL(string: "daily://block/" + b.id)!) {
                            HStack(alignment: .firstTextBaseline, spacing: 6) {
                                Text(timeRange(b)).font(.system(size: 12, weight: .semibold).monospacedDigit())
                                Text(b.title).font(.system(size: 12)).lineLimit(2).minimumScaleFactor(0.85)
                            }
                        }
                    }
                    if v.up.isEmpty { Text("На сьогодні все").font(.system(size: 12)).foregroundStyle(.secondary) }
                }
                Spacer(minLength: 0)
            }
            .frame(width: 128, alignment: .leading)
        }
    }
}

// MARK: - Великий

struct LargeView: View {
    let v: VView
    let button: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(dayHeader(v.date0)).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
                Spacer()
                Text("\(v.progress.done) з \(v.progress.total)").font(.system(size: 12).monospacedDigit()).foregroundStyle(.secondary)
                WRing(pct: v.progress.pct).frame(width: 28, height: 28)
            }
            VStack(alignment: .leading, spacing: 3) {
                Label(v.label, systemImage: v.symbol).font(.system(size: 11, weight: .semibold)).foregroundStyle(.secondary)
                Text(v.title).font(.system(size: 20, weight: .bold)).lineLimit(2).widgetAccentable()
                HStack(spacing: 6) {
                    if !v.time.isEmpty { Text(v.time) }
                    Countdown(v: v)
                }
                    .font(.system(size: 13, weight: .medium).monospacedDigit()).foregroundStyle(.secondary).lineLimit(1)
                if v.countdown != nil && !v.sub.isEmpty { Text(v.sub).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1) }
                else if let first = v.items.first { Text(first).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1) }
                if button, v.mainAction != nil { DoneButton(v: v).padding(.top, 4) }
            }
            .widgetURL(URL(string: "daily://block/" + v.id))
            Divider()
            VStack(spacing: 0) {
                ForEach(Array(v.up.prefix(5).enumerated()), id: \.offset) { _, b in
                    HStack(spacing: 10) {
                        Text(timeRange(b)).font(.system(size: 13, weight: .semibold).monospacedDigit()).frame(width: 42, alignment: .leading)
                        Image(systemName: b.symbol).font(.system(size: 12)).frame(width: 16).foregroundStyle(.secondary)
                        Link(destination: URL(string: "daily://block/" + b.id)!) {
                            Text(b.title).font(.system(size: 14)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                        }
                        if b.type != "fixed" && !b.gap {
                            Button(intent: BlockActionIntent(action: b.type == "manual" ? "finish" : "done", arg: b.id, minutes: 0, expectedDay: v.key)) {
                                Image(systemName: "circle").font(.system(size: 18)).frame(width: 32, height: 32)
                            }
                            .buttonStyle(.plain)
                            .accessibilityLabel("Виконано, " + b.title)
                        } else {
                            Color.clear.frame(width: 32, height: 32)
                        }
                    }
                    .frame(height: 36)
                }
                if v.up.isEmpty { Text("Далі на сьогодні нічого").font(.system(size: 13)).foregroundStyle(.secondary).frame(maxWidth: .infinity, alignment: .leading) }
            }
            Spacer(minLength: 0)
        }
    }
}

// MARK: - Віджет головного екрана

struct DailyWidgetView: View {
    @Environment(\.widgetFamily) var family
    let entry: DailyEntry
    var body: some View {
        Group {
            if let v = entry.v {
                switch family {
                case .systemSmall: SmallView(v: v)
                case .systemLarge, .systemExtraLarge: LargeView(v: v, button: entry.button)
                default: MediumView(v: v, next: entry.next, button: entry.button)
                }
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    Image(systemName: "sun.max").font(.title3)
                    Text("Daily").font(.headline)
                    Text(DailyShared.isShared ? "Імпортуй свої дані в Daily" : "Спільне сховище недоступне. Перевір підпис Daily.").font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .widgetURL(URL(string: "daily://today"))
            }
        }
        .containerBackground(for: .widget) { Color(.systemBackground) }
    }
}

struct DailyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DailyWidget", provider: DailyProvider()) { DailyWidgetView(entry: $0) }
            .configurationDisplayName("Daily")
            .description("Поточна справа, наступні справи й прогрес дня.")
            .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}

// MARK: - Екран блокування

struct LockView: View {
    @Environment(\.widgetFamily) var family
    let entry: DailyEntry
    var body: some View {
        Group {
            if let v = entry.v {
                switch family {
                case .accessoryCircular:
                    Gauge(value: Double(v.progress.pct), in: 0...100) { Image(systemName: v.symbol) } currentValueLabel: { Text("\(v.progress.pct)") }
                        .gaugeStyle(.accessoryCircularCapacity)
                case .accessoryInline:
                    if let n = v.next { Text((n.at.isEmpty ? "" : n.at + " ") + n.t) } else { Text(v.title) }
                default:
                    VStack(alignment: .leading, spacing: 1) {
                        if let n = v.next {
                            HStack(spacing: 4) {
                                Text("Далі").font(.caption2.weight(.semibold))
                                if v.nextDate > Date() { Text(v.nextDate, style: .relative).font(.caption2.monospacedDigit()) }
                            }
                            .foregroundStyle(.secondary)
                            Text(n.t).font(.headline).lineLimit(1).widgetAccentable()
                            Text((n.at.isEmpty ? "" : n.at + " · ") + "виконано \(v.progress.pct)%").font(.caption).lineLimit(1)
                        } else {
                            Text(v.title).font(.headline).lineLimit(2)
                            Text("виконано \(v.progress.pct)%").font(.caption)
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            } else {
                Text("Daily")
            }
        }
        .widgetURL(URL(string: "daily://today"))
        .containerBackground(for: .widget) { Color.clear }
    }
}

struct DailyLockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DailyLockWidget", provider: DailyProvider()) { LockView(entry: $0) }
            .configurationDisplayName("Daily: наступна справа")
            .description("Наступна подія, час до неї та прогрес дня.")
            .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

// MARK: - Live Activity і Dynamic Island

struct DailyLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DailyActivityAttributes.self) { ctx in
            HStack(spacing: 14) {
                Image(systemName: ctx.state.icon).font(.title2.weight(.semibold)).frame(width: 34)
                VStack(alignment: .leading, spacing: 2) {
                    Text(ctx.state.title).font(.headline).lineLimit(1)
                    if !ctx.state.sub.isEmpty { Text(ctx.state.sub).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                    ProgressView(timerInterval: ctx.state.start...ctx.state.end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }.tint(.primary)
                    if !ctx.state.next.isEmpty { Text("Далі: " + ctx.state.next).font(.caption2).foregroundStyle(.secondary).lineLimit(1) }
                }
                Text(timerInterval: ctx.state.start...ctx.state.end, countsDown: true).font(.title3.weight(.semibold).monospacedDigit()).frame(width: 70, alignment: .trailing)
            }
            .padding(16)
            .activityBackgroundTint(Color(.systemBackground))
            .widgetURL(URL(string: "daily://block/" + ctx.state.blockId))
        } dynamicIsland: { ctx in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: ctx.state.icon).font(.title2) }
                DynamicIslandExpandedRegion(.trailing) {
                    Text(timerInterval: ctx.state.start...ctx.state.end, countsDown: true).font(.title3.monospacedDigit()).frame(width: 70)
                }
                DynamicIslandExpandedRegion(.center) { Text(ctx.state.title).font(.headline).lineLimit(1) }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 4) {
                        if !ctx.state.sub.isEmpty { Text(ctx.state.sub).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                        if !ctx.state.next.isEmpty { Text("Далі: " + ctx.state.next).font(.caption).lineLimit(1) }
                    }
                }
            } compactLeading: {
                Image(systemName: ctx.state.icon)
            } compactTrailing: {
                Text(timerInterval: ctx.state.start...ctx.state.end, countsDown: true).monospacedDigit().frame(width: 44)
            } minimal: {
                Image(systemName: ctx.state.icon)
            }
            .widgetURL(URL(string: "daily://block/" + ctx.state.blockId))
        }
    }
}

@main
struct DailyWidgetBundle: WidgetBundle {
    var body: some Widget {
        DailyWidget()
        DailyLockWidget()
        DailyLiveActivity()
    }
}
