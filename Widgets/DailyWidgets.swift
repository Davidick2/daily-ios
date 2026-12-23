import ActivityKit
import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Дані

struct DailyEntry: TimelineEntry {
    let date: Date
    let v: VView?
    let next: Int
    let button: Bool
}

/// Знімки на 26 годин наперед: новий запис лише тоді, коли змінюється те, що видно.
/// Перехід після опівночі, зміна режиму й літній час уже враховані в рушії (Europe/Madrid).
struct DailyProvider: TimelineProvider {
    private static let lock = NSLock()
    nonisolated(unsafe) private static var last: (made: Date, revision: Int, views: [VView])?

    func placeholder(in context: Context) -> DailyEntry { DailyEntry(date: DailyClock.now, v: nil, next: 2, button: true) }

    func getSnapshot(in context: Context, completion: @escaping (DailyEntry) -> Void) {
        guard let e = ready() else { completion(placeholder(in: context)); return }
        completion(DailyEntry(date: DailyClock.now, v: e.view(), next: settingNext(e), button: e.bool("app.widgetButton")))
    }

    func getTimeline(in context: Context, completion: @escaping (Timeline<DailyEntry>) -> Void) {
        guard let e = ready() else {
            // Після імпорту застосунок сам попросить оновлення, тому часті спроби не потрібні.
            completion(Timeline(entries: [placeholder(in: context)], policy: .after(DailyClock.now.addingTimeInterval(6 * 3600))))
            return
        }
        KeychainBridge.markWidgetSeen()
        let now = DailyClock.now, n = settingNext(e), btn = e.bool("app.widgetButton"), views = snapshots(e, now)
        var entries = views.map { DailyEntry(date: max(now, $0.date0), v: $0, next: n, button: btn) }
        if entries.isEmpty { entries = [DailyEntry(date: now, v: nil, next: n, button: btn)] }
        // Нові знімки потрібні, коли закінчаться ці. Зміни даних перезавантажують віджет окремо.
        completion(Timeline(entries: entries, policy: .after(max(now.addingTimeInterval(1800), entries.last?.date ?? now))))
    }

    /// Віджети головного екрана й екрана блокування часто просять ті самі знімки одночасно.
    private func snapshots(_ e: Engine, _ now: Date) -> [VView] {
        Self.lock.lock(); defer { Self.lock.unlock() }
        if let l = Self.last, l.revision == e.revision, now.timeIntervalSince(l.made) < 5, let first = l.views.first, first.untilMs > DailyFormat.ms(now) { return l.views }
        var views = e.timeline(from: now, count: 48)
        if views.isEmpty, let v = e.view(now) { views = [v] }
        Self.last = (now, e.revision, views)
        return views
    }

    private func ready() -> Engine? {
        guard DailyShared.isShared else { return nil }
        let e = Engine.shared
        e.refreshIfNeeded()
        return e.hasPersonalData ? e : nil
    }
    private func settingNext(_ e: Engine) -> Int { min(3, max(2, e.int("app.widgetNext"))) }
}

// MARK: - Головний екран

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
                    Image(systemName: "calendar").font(.title3).accessibilityHidden(true)
                    Text("Daily").font(.headline)
                    Text(DailyShared.isShared ? "Відкрий Daily та імпортуй свій розклад" : "Спільне сховище недоступне. Перевір підпис Daily.").font(.caption).foregroundStyle(.secondary)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .widgetURL(URL(string: "daily://today"))
            }
        }
        .containerBackground(for: .widget) { WidgetBackdrop(v: entry.v) }
    }
}

struct DailyWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DailyWidget", provider: DailyProvider()) { DailyWidgetView(entry: $0) }
            .configurationDisplayName("Daily")
            .description("Що зараз, скільки лишилося й коли виходити.")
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
                    if v.curEnd > v.curStart {
                        ProgressView(timerInterval: v.curStart...v.curEnd, countsDown: true) { Text(v.title) } currentValueLabel: { Image(systemName: v.symbol).font(.title3) }
                            .progressViewStyle(.circular).widgetAccentable()
                            .accessibilityLabel(v.title)
                    } else { Image(systemName: v.symbol).font(.title2) }
                case .accessoryInline:
                    if v.leaveSoon { Label(v.leaveT, systemImage: "figure.walk") }
                    else if let n = v.next { Text((n.at.isEmpty ? "" : n.at + " ") + n.t) } else { Text(v.title) }
                default: LockRectView(v: v)
                }
            } else { Text("Daily") }
        }
        .widgetURL(URL(string: entry.v.map { "daily://block/" + $0.id } ?? "daily://today"))
        .containerBackground(for: .widget) { Color.clear }
    }
}

struct DailyLockWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "DailyLockWidget", provider: DailyProvider()) { LockView(entry: $0) }
            .configurationDisplayName("Daily: зараз і далі")
            .description("Поточна справа, залишок часу та вихід.")
            .supportedFamilies([.accessoryRectangular, .accessoryCircular, .accessoryInline])
    }
}

// MARK: - Live Activity і Dynamic Island

private func activityTone(_ ctx: ActivityViewContext<DailyActivityAttributes>) -> DailyTone { DailyTone.of(ctx.state.cat ?? ctx.attributes.kind) }

private struct ActivityTimer: View {
    let s: DailyActivityAttributes.ContentState
    var body: some View {
        Text(timerInterval: s.start...max(s.start.addingTimeInterval(1), s.end), countsDown: true).monospacedDigit().multilineTextAlignment(.trailing).lineLimit(1)
    }
}

private struct ActivityButton: View {
    let s: DailyActivityAttributes.ContentState
    let tone: DailyTone
    var body: some View {
        if !s.action.isEmpty {
            Button(intent: BlockActionIntent(action: s.action, arg: s.arg, expectedDay: s.day)) {
                Text(s.actionTitle).font(.subheadline.weight(.bold)).foregroundStyle(tone.on).lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 38).background(tone.color, in: Capsule()).contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }
}

struct DailyLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: DailyActivityAttributes.self) { ctx in
            let tone = activityTone(ctx)
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .center, spacing: 10) {
                    Image(systemName: ctx.state.icon).font(.headline).foregroundStyle(tone.on).frame(width: 38, height: 38)
                        .background(tone.color, in: RoundedRectangle(cornerRadius: 12, style: .continuous)).accessibilityHidden(true)
                    VStack(alignment: .leading, spacing: 1) {
                        Text(ctx.state.title).font(.headline).lineLimit(1)
                        if !ctx.state.sub.isEmpty { Text(ctx.state.sub).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                    }
                    Spacer(minLength: 8)
                    VStack(alignment: .trailing, spacing: 0) {
                        ActivityTimer(s: ctx.state).font(.system(.title2, design: .rounded).weight(.bold)).foregroundStyle(tone.color).frame(maxWidth: 110, alignment: .trailing)
                        Text(ctx.state.caption).font(.caption2).foregroundStyle(.secondary)
                    }
                }
                ProgressView(timerInterval: ctx.state.start...max(ctx.state.start.addingTimeInterval(1), ctx.state.end), countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }.tint(tone.color)
                if !ctx.state.next.isEmpty { Text("Далі " + ctx.state.next).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                ActivityButton(s: ctx.state, tone: tone)
            }
            .fontDesign(.rounded)
            .padding(16)
            .activityBackgroundTint(Color(.systemBackground))
            .widgetURL(URL(string: "daily://block/" + ctx.state.blockId))
        } dynamicIsland: { ctx in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) { Image(systemName: ctx.state.icon).font(.title2).foregroundStyle(activityTone(ctx).color) }
                DynamicIslandExpandedRegion(.trailing) { ActivityTimer(s: ctx.state).font(.title3.weight(.semibold)).frame(width: 90) }
                DynamicIslandExpandedRegion(.center) { Text(ctx.state.title).font(.headline).lineLimit(1) }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(alignment: .leading, spacing: 6) {
                        if !ctx.state.next.isEmpty { Text("Далі " + ctx.state.next).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
                        ActivityButton(s: ctx.state, tone: activityTone(ctx))
                    }
                }
            } compactLeading: {
                Image(systemName: ctx.state.icon).foregroundStyle(activityTone(ctx).color)
            } compactTrailing: {
                ActivityTimer(s: ctx.state).frame(width: 52)
            } minimal: {
                Image(systemName: ctx.state.icon).foregroundStyle(activityTone(ctx).color)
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