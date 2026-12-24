import AppIntents
import SwiftUI
import WidgetKit

// Вигляд віджетів. Файл спільний: ті самі екрани показує попередній перегляд у Налаштуваннях.
// Одна думка на віджет: що зараз, скільки лишилося, коли виходити. Час відлічує система.

/// Тло віджета: ледь помітний відтінок категорії поточної справи. У прозорому й тонованому режимі iOS його прибирає.
struct WidgetBackdrop: View {
    let v: VView?
    var body: some View {
        ZStack {
            Color(.systemBackground)
            if let v {
                let tone = WidgetFocus(v).tone
                tone.wash
            }
        }
    }
}
/// Що саме головне цієї миті: за годину до виходу — вихід, інакше поточна справа.
struct WidgetFocus {
    let symbol: String, label: String, title: String, caption: String
    let end: Date?
    let tone: DailyTone
    /// Підпис для малого віджета, де довгий рядок не вміщається.
    var short: String { symbol == "figure.walk" && caption.hasPrefix("до виходу") ? "до виходу" : caption }
    init(_ v: VView) {
        if v.leaveSoon, let leave = v.leave {
            symbol = "figure.walk"; label = "Скоро виходити"; title = v.leaveT; end = leave; tone = .road
            let now = String(v.title.prefix(1)).lowercased() + String(v.title.dropFirst())
            caption = v.free ? "до виходу" : "до виходу · зараз " + now
        } else {
            symbol = v.symbol; label = v.label; title = v.title; tone = v.tone
            end = v.isSleep || v.ask ? nil : v.target
            caption = v.isSleep ? v.sub : v.ask ? v.time + " · уточни" : v.overdue ? "план минув" : v.targetText
        }
    }
}

struct WidgetDigits: View {
    let from: Date
    let end: Date
    var size: CGFloat
    var body: some View {
        Text(timerInterval: min(from, end)...end, countsDown: true)
            .font(.system(size: size, weight: .bold, design: .rounded).monospacedDigit())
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
                    HStack(spacing: 6) { Image(systemName: DailySymbols.safe(a.icon)); Text(a.t).lineLimit(1) }
                    Text(a.t).lineLimit(1).minimumScaleFactor(0.75)
                }
                    .font(.system(size: 14, weight: .bold, design: .rounded))
                    .padding(.horizontal, 8)
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .foregroundStyle(mode == .fullColor ? v.tone.on : .primary)
                    .background { if mode == .fullColor { Capsule().fill(v.tone.color) } else { Capsule().fill(.primary.opacity(0.14)) } }
                    .contentShape(Capsule())
            }
            .buttonStyle(.plain)
        }
    }
}

struct WidgetHead: View {
    @Environment(\.widgetRenderingMode) private var mode
    let f: WidgetFocus
    var body: some View {
        HStack(spacing: 6) {
            if mode == .fullColor {
                Image(systemName: f.symbol).font(.system(size: 11, weight: .bold)).foregroundStyle(f.tone.on)
                    .frame(width: 22, height: 22).background(f.tone.color, in: RoundedRectangle(cornerRadius: 7, style: .continuous)).accessibilityHidden(true)
            } else { Image(systemName: f.symbol).accessibilityHidden(true) }
            Text(f.label).lineLimit(1).minimumScaleFactor(0.8)
        }
        .font(.system(size: 12, weight: .bold, design: .rounded)).foregroundStyle(f.tone.color).widgetAccentable()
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
            Text(f.short).font(.system(size: 12)).foregroundStyle(DailyTone.quiet).lineLimit(1)
            Spacer(minLength: 2)
            if let n = v.next, !v.leaveSoon {
                Text((n.at.isEmpty ? "" : n.at + " ") + n.t).font(.system(size: 12, weight: .medium)).lineLimit(2).minimumScaleFactor(0.9)
            }
        }
        .fontDesign(.rounded)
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
        .fontDesign(.rounded)
        .frame(maxHeight: .infinity, alignment: .top)
        .widgetURL(blockURL(v.id))
    }

    private func left(_ f: WidgetFocus, lines: Int) -> some View {
        VStack(alignment: .leading, spacing: 0) {
            WidgetHead(f: f)
            Text(f.title).font(.system(size: 17, weight: .bold)).lineLimit(lines).minimumScaleFactor(0.85).padding(.top, 3)
            if let end = f.end, end > v.date0 { WidgetDigits(from: v.date0, end: end, size: 28).padding(.top, 1) }
            Text(f.caption).font(.system(size: 12)).foregroundStyle(DailyTone.quiet).lineLimit(lines).minimumScaleFactor(0.85)
            Spacer(minLength: 4)
            if button { WidgetActionButton(v: v) }
        }
    }

    /// Довгі назви переносяться, доки вистачає висоти: спершу в усіх справ, потім лише в найближчої.
    private var right: some View {
        ViewThatFits(in: .vertical) {
            rightColumn(wrapped: next)
            rightColumn(wrapped: 2)
            rightColumn(wrapped: 1)
            rightColumn(wrapped: 0)
        }
    }

    private func rightColumn(wrapped: Int) -> some View {
        VStack(alignment: .leading, spacing: next > 2 ? 6 : 8) {
            Text(DailyFormat.weekday(v.date0).capitalized + ", " + DailyFormat.shortDay(v.date0)).font(.system(size: 12, weight: .semibold)).foregroundStyle(DailyTone.quiet).lineLimit(1)
            ForEach(Array(v.up.prefix(next).enumerated()), id: \.offset) { i, b in
                Link(destination: blockURL(b.id)) {
                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                        Text(DailyFormat.hmMin(Int(b.s))).font(.system(size: 13, weight: .bold).monospacedDigit()).foregroundStyle(b.tone.color)
                        Text(b.title).font(.system(size: 13)).lineLimit(i < wrapped ? 2 : 1).multilineTextAlignment(.leading)
                    }
                    .foregroundStyle(Color.primary)
                }
            }
            if v.up.isEmpty { Text(v.next.map { ($0.at.isEmpty ? "" : $0.at + " ") + $0.t } ?? "На сьогодні все").font(.system(size: 13)).foregroundStyle(DailyTone.quiet) }
        }
        .frame(maxHeight: .infinity, alignment: .top)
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
                Text(DailyFormat.weekday(v.date0).capitalized + ", " + DailyFormat.shortDay(v.date0)).font(.system(size: 12, weight: .semibold)).foregroundStyle(DailyTone.quiet)
            }
            Text(f.title).font(.system(size: 20, weight: .bold)).lineLimit(2)
            VStack(alignment: .leading, spacing: 0) {
                if let end = f.end, end > v.date0 { WidgetDigits(from: v.date0, end: end, size: 34) }
                Text(f.caption).font(.system(size: 13)).foregroundStyle(DailyTone.quiet).lineLimit(1)
            }
            if button { WidgetActionButton(v: v) }
            Divider()
            VStack(spacing: 0) {
                ForEach(Array(v.up.prefix(5).enumerated()), id: \.offset) { _, b in
                    HStack(spacing: 10) {
                        Link(destination: blockURL(b.id)) {
                            HStack(spacing: 10) {
                                Image(systemName: b.symbol).font(.system(size: 12, weight: .semibold)).foregroundStyle(b.tone.color).frame(width: 26, height: 26).background(b.tone.soft, in: Circle()).accessibilityHidden(true)
                                Text(DailyFormat.hmMin(Int(b.s))).font(.system(size: 14, weight: .bold).monospacedDigit())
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
                    .frame(height: 34)
                }
            }
            if v.up.isEmpty { Text("Далі на сьогодні нічого").font(.system(size: 14)).foregroundStyle(DailyTone.quiet) }
            Spacer(minLength: 0)
        }
        .fontDesign(.rounded)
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