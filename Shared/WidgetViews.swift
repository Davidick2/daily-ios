import AppIntents
import SwiftUI
import WidgetKit

// Вигляд віджетів. Файл спільний: ті самі екрани показує попередній перегляд у Налаштуваннях.
// Одна думка на віджет: що зараз, скільки лишилося, коли виходити. Час відлічує система.

private let widgetAccent = Color(uiColor: UIColor { $0.userInterfaceStyle == .dark ? UIColor(red: 0.40, green: 0.85, blue: 0.73, alpha: 1) : UIColor(red: 0, green: 0.43, blue: 0.38, alpha: 1) })

/// Що саме головне цієї миті: за годину до виходу — вихід, інакше поточна справа.
struct WidgetFocus {
    let symbol: String, label: String, title: String, caption: String
    let end: Date?
    /// Підпис для малого віджета, де довгий рядок не вміщається.
    var short: String { symbol == "figure.walk" && caption.hasPrefix("до виходу") ? "до виходу" : caption }
    init(_ v: VView) {
        if v.leaveSoon, let leave = v.leave {
            symbol = "figure.walk"; label = "Скоро виходити"; title = v.leaveT; end = leave
            let now = String(v.title.prefix(1)).lowercased() + String(v.title.dropFirst())
            caption = v.free ? "до виходу" : "до виходу · зараз " + now
        } else {
            symbol = v.symbol; label = v.label; title = v.title
            end = v.isSleep || v.ask ? nil : v.target
            caption = v.isSleep ? v.sub : v.ask ? v.time + " · уточни" : v.targetText
        }
    }
}

struct WidgetDigits: View {
    let from: Date
    let end: Date
    var size: CGFloat
    var body: some View {
        Text(timerInterval: min(from, end)...end, countsDown: true)
            .font(.system(size: size, weight: .semibold, design: .rounded).monospacedDigit())
            .lineLimit(1).minimumScaleFactor(0.6)
            .multilineTextAlignment(.leading)
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetAccentable()
    }
}

struct WidgetActionButton: View {
    @Environment(\.widgetRenderingMode) private var mode
    let v: VView
    var body: some View {
        if let a = v.mainAction {
            Button(intent: BlockActionIntent(action: a.id, arg: a.arg, minutes: a.n, expectedDay: v.key)) {
                ViewThatFits(in: .horizontal) {
                    Label(a.t, systemImage: DailySymbols.safe(a.icon)).lineLimit(1)
                    Text(a.t).lineLimit(1).minimumScaleFactor(0.75)
                }
                    .font(.system(size: 14, weight: .semibold))
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .foregroundStyle(mode == .fullColor ? Color(.systemBackground) : .primary)
                    .background { if mode == .fullColor { Capsule().fill(widgetAccent) } else { Capsule().fill(.primary.opacity(0.14)) } }
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }
}

struct WidgetHead: View {
    let f: WidgetFocus
    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: f.symbol).accessibilityHidden(true)
            Text(f.label).lineLimit(1).minimumScaleFactor(0.8)
        }
        .font(.system(size: 12, weight: .semibold)).foregroundStyle(widgetAccent).widgetAccentable()
    }
}

private func blockURL(_ id: String) -> URL { URL(string: "daily://block/" + (id.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? "")) ?? URL(string: "daily://today")! }

struct SmallView: View {
    let v: VView
    var body: some View {
        let f = WidgetFocus(v)
        VStack(alignment: .leading, spacing: 0) {
            WidgetHead(f: f)
            Text(f.title).font(.system(size: 17, weight: .bold)).lineLimit(2).minimumScaleFactor(0.8).padding(.top, 4)
            Spacer(minLength: 2)
            if let end = f.end, end > v.date0 { WidgetDigits(from: v.date0, end: end, size: 28) }
            Text(f.short).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(1)
            Spacer(minLength: 2)
            if let n = v.next, !v.leaveSoon {
                Text((n.at.isEmpty ? "" : n.at + " ") + n.t).font(.system(size: 12, weight: .medium)).lineLimit(2).minimumScaleFactor(0.9)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .widgetURL(blockURL(v.id))
    }
}

struct MediumView: View {
    let v: VView
    let next: Int
    let button: Bool
    var body: some View {
        let f = WidgetFocus(v)
        HStack(alignment: .top, spacing: 16) {
            ViewThatFits(in: .vertical) {
                left(f, lines: 2)
                left(f, lines: 1)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            right.frame(width: 134, alignment: .leading)
        }
        .frame(maxHeight: .infinity, alignment: .top)
        .widgetURL(blockURL(v.id))
    }

    private func left(_ f: WidgetFocus, lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            WidgetHead(f: f)
            Text(f.title).font(.system(size: 17, weight: .bold)).lineLimit(lines).minimumScaleFactor(0.85).padding(.top, 3)
            if let end = f.end, end > v.date0 { WidgetDigits(from: v.date0, end: end, size: 28).padding(.top, 1) }
            Text(f.caption).font(.system(size: 12)).foregroundStyle(.secondary).lineLimit(lines).minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            if button { WidgetActionButton(v: v) }
        }
    }

    private var right: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(DailyFormat.weekday(v.date0).capitalized + ", " + DailyFormat.shortDay(v.date0)).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary).lineLimit(1)
            ForEach(Array(v.up.prefix(next).enumerated()), id: \.offset) { _, b in
                Link(destination: blockURL(b.id)) {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(DailyFormat.hmMin(Int(b.s))).font(.system(size: 13, weight: .semibold).monospacedDigit())
                        Text(b.title).font(.system(size: 13)).lineLimit(next > 2 ? 1 : 2).multilineTextAlignment(.leading)
                    }
                    .foregroundStyle(Color.primary)
                }
            }
            if v.up.isEmpty { Text(v.next.map { $0.at + " " + $0.t } ?? "На сьогодні все").font(.system(size: 13)).foregroundStyle(.secondary) }
            Spacer(minLength: 0)
        }
    }
}

struct LargeView: View {
    let v: VView
    let button: Bool
    var body: some View {
        let f = WidgetFocus(v)
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                WidgetHead(f: f)
                Spacer()
                Text(DailyFormat.weekday(v.date0).capitalized + ", " + DailyFormat.shortDay(v.date0)).font(.system(size: 12, weight: .semibold)).foregroundStyle(.secondary)
            }
            Text(f.title).font(.system(size: 20, weight: .bold)).lineLimit(2)
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                if let end = f.end, end > v.date0 { WidgetDigits(from: v.date0, end: end, size: 34).frame(maxWidth: 140) }
                Text(f.caption).font(.system(size: 13)).foregroundStyle(.secondary).lineLimit(2)
            }
            if button { WidgetActionButton(v: v) }
            Divider()
            VStack(spacing: 0) {
                ForEach(Array(v.up.prefix(5).enumerated()), id: \.offset) { _, b in
                    HStack(spacing: 10) {
                        Link(destination: blockURL(b.id)) {
                            HStack(spacing: 10) {
                                Text(DailyFormat.hmMin(Int(b.s))).font(.system(size: 14, weight: .semibold).monospacedDigit())
                                Text(b.title).font(.system(size: 14)).lineLimit(1).frame(maxWidth: .infinity, alignment: .leading)
                            }
                            .foregroundStyle(Color.primary)
                        }
                        if b.counted && b.type != "fixed" && b.type != "manual" {
                            Button(intent: BlockActionIntent(action: "done", arg: b.id, minutes: 0, expectedDay: v.key)) {
                                Image(systemName: "circle").font(.system(size: 18)).frame(width: 34, height: 34).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain).accessibilityLabel("Виконано: " + b.title)
                        }
                    }
                    .frame(height: 36)
                }
            }
            if v.up.isEmpty { Text("Далі на сьогодні нічого").font(.system(size: 14)).foregroundStyle(.secondary) }
            Spacer(minLength: 0)
        }
        .widgetURL(blockURL(v.id))
    }
}

struct LockRectView: View {
    let v: VView
    var body: some View {
        let f = WidgetFocus(v)
        VStack(alignment: .leading, spacing: 1) {
            Text(f.title).font(.headline).lineLimit(1).widgetAccentable()
            if let end = f.end, end > v.date0 {
                HStack(spacing: 4) { Text(timerInterval: v.date0...end, countsDown: true).monospacedDigit().frame(maxWidth: 64, alignment: .leading); Text(v.leaveSoon ? "до виходу" : v.targetText).lineLimit(1) }.font(.caption)
            } else { Text(f.caption).font(.caption).lineLimit(1) }
            if let n = v.next { Text((n.at.isEmpty ? "" : n.at + " ") + n.t).font(.caption).foregroundStyle(.secondary).lineLimit(1) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}