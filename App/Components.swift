import SwiftUI
import UIKit

// MARK: - Мова дизайну
// Кожна категорія має свій колір (DailyTone), дві площини (тло й картка), відступи кратні 4, округлий шрифт.

enum DailyPalette {
    static let accent = Color(uiColor: UIColor { traits in
        let dark = traits.userInterfaceStyle == .dark, strong = traits.accessibilityContrast == .high
        return dark
            ? UIColor(red: strong ? 0.56 : 0.40, green: strong ? 0.95 : 0.85, blue: strong ? 0.85 : 0.73, alpha: 1)
            : UIColor(red: 0.0, green: strong ? 0.32 : 0.43, blue: strong ? 0.28 : 0.38, alpha: 1)
    })
    static let onAccent = Color(uiColor: UIColor { traits in
        traits.userInterfaceStyle == .dark ? .black : .white
    })
    static let surface = Color(.secondarySystemGroupedBackground)
    static let back = Color(.systemGroupedBackground)
    static let soft = accent.opacity(0.13)
    static let line = ink(0.10, 0.45)
    /// Другорядний текст: темніший за системний, контраст від 4,5:1 на обох площинах. З «Підвищеним контрастом» — майже як основний.
    static let quiet = ink(0.64, 0.9)
    private static func ink(_ normal: CGFloat, _ strong: CGFloat) -> Color {
        Color(uiColor: UIColor { t in UIColor.label.resolvedColor(with: t).withAlphaComponent(t.accessibilityContrast == .high ? strong : normal) })
    }
}

enum DailySpace {
    static let edge: CGFloat = 16
    static let gap: CGFloat = 12
    static let radius: CGFloat = 24
}

/// Головна дія екрана: на всю ширину, під великий палець.
struct DailyPrimaryButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var enabled
    var tone: DailyTone? = nil
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.body.weight(.semibold))
            .multilineTextAlignment(.center)
            .foregroundStyle(tone?.on ?? DailyPalette.onAccent)
            .padding(.horizontal, 16).padding(.vertical, 8)
            .frame(minHeight: 54)
            .background((tone?.color ?? DailyPalette.accent).opacity(!enabled ? 0.4 : configuration.isPressed ? 0.75 : 1), in: Capsule())
            .contentShape(Rectangle())
    }
}

/// Другорядна дія поруч із головною.
struct DailySecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.subheadline.weight(.medium))
            .multilineTextAlignment(.center)
            .foregroundStyle(.primary)
            .padding(.horizontal, 12).padding(.vertical, 6)
            .frame(minHeight: 44)
            .background(Color.primary.opacity(configuration.isPressed ? 0.16 : 0.08), in: Capsule())
            .contentShape(Rectangle())
    }
}

struct Card<Content: View>: View {
    var padding: CGFloat = 16
    @ViewBuilder var content: Content
    var body: some View {
        content
            .padding(padding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DailyPalette.surface, in: RoundedRectangle(cornerRadius: DailySpace.radius, style: .continuous))
    }
}

struct SectionTitle: View {
    let text: String
    var body: some View {
        Text(text).font(.title3.weight(.bold))
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 12)
            .accessibilityAddTraits(.isHeader)
    }
}

/// Рядок «підпис зліва, значення справа», який на великому тексті стає двома рядками.
struct ValueRow: View {
    let title: String
    let value: String
    var note = ""
    @Environment(\.dynamicTypeSize) private var type
    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            if type.isAccessibilitySize {
                Text(title).foregroundStyle(DailyPalette.quiet)
                Text(value).font(.body.weight(.semibold).monospacedDigit())
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text(title)
                    Spacer(minLength: 12)
                    Text(value).font(.body.weight(.semibold).monospacedDigit()).multilineTextAlignment(.trailing)
                }
            }
            if !note.isEmpty { Text(note).font(.caption).foregroundStyle(DailyPalette.quiet) }
        }
        .accessibilityElement(children: .combine)
    }
}

struct StatusText: View {
    let st: String
    static let names: [String: String] = ["done": "Виконано", "skipped": "Пропущено", "overdue": "Не відмічено", "past": "Не відмічено", "moved": "Перенесено", "cancelled": "Скасовано", "now": "Зараз", "ask": "Уточнити"]
    var body: some View {
        if let t = StatusText.names[st] { Text(t).font(.caption).foregroundStyle(DailyPalette.quiet) }
    }
}

/// Кругова шкала прогресу.
struct ProgressRing: View {
    let value: Double
    var line: CGFloat = 6
    var color: Color = DailyPalette.accent
    var body: some View {
        ZStack {
            Circle().stroke(DailyPalette.line, lineWidth: line)
            if value > 0 {
                Circle().trim(from: 0, to: max(0.001, min(1, value)))
                    .stroke(color, style: StrokeStyle(lineWidth: line, lineCap: .round))
                    .rotationEffect(.degrees(-90))
            }
        }
        .padding(line / 2)
        .accessibilityHidden(true)
    }
}

struct Pill: View {
    let text: String
    var symbol: String? = nil
    var strong = false
    var tone: DailyTone? = nil
    var body: some View {
        HStack(spacing: 5) {
            if let s = symbol { Image(systemName: s).font(.caption2.weight(.semibold)) }
            Text(text).font(.footnote.weight(.medium))
        }
        .foregroundStyle(tone?.color ?? (strong ? DailyPalette.accent : .primary))
        .padding(.horizontal, 10).padding(.vertical, 5)
        .background(tone?.soft ?? (strong ? DailyPalette.soft : Color.primary.opacity(0.07)), in: Capsule())
    }
}

struct EmptyNote: View {
    let symbol: String
    let text: String
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: symbol).font(.largeTitle).foregroundStyle(DailyPalette.quiet).accessibilityHidden(true)
            Text(text).font(.subheadline).foregroundStyle(DailyPalette.quiet).multilineTextAlignment(.center)
        }
        .frame(maxWidth: .infinity).padding(.vertical, 40).padding(.horizontal, 24)
    }
}

/// Кольоровий значок категорії: однаковий у шкалі, розділах і налаштуваннях.
struct IconTile: View {
    let symbol: String
    let tone: DailyTone
    var solid = true
    @ScaledMetric private var side: CGFloat
    init(symbol: String, tone: DailyTone, size: CGFloat = 34, solid: Bool = true) {
        self.symbol = symbol; self.tone = tone; self.solid = solid
        _side = ScaledMetric(wrappedValue: size, relativeTo: .body)
    }
    var body: some View {
        let w = min(side, 64)
        Image(systemName: symbol)
            .font(.system(size: w * 0.46, weight: .semibold))
            .foregroundStyle(solid ? tone.on : tone.color)
            .frame(width: w, height: w)
            .background(solid ? tone.color : tone.soft, in: RoundedRectangle(cornerRadius: w * 0.32, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Рядок-вхід до розділу: значок, назва, короткий живий підпис.
struct RowLabel: View {
    let title: String
    let symbol: String
    var note = ""
    var tone: DailyTone = .care
    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: symbol, tone: tone)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).foregroundStyle(Color.primary)
                if !note.isEmpty { Text(note).font(.footnote.monospacedDigit()).foregroundStyle(DailyPalette.quiet) }
            }
        }
        .padding(.vertical, 2)
    }
}

/// Плитка розділу: великий кольоровий значок, назва, що там сьогодні.
struct SectionTile: View {
    let title: String
    let symbol: String
    let tone: DailyTone
    var note = ""
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            IconTile(symbol: symbol, tone: tone, size: 38)
            VStack(alignment: .leading, spacing: 2) {
                Text(title).font(.headline).foregroundStyle(Color.primary).multilineTextAlignment(.leading)
                if !note.isEmpty { Text(note).font(.footnote.monospacedDigit()).foregroundStyle(DailyPalette.quiet).multilineTextAlignment(.leading).lineLimit(3) }
            }
            Spacer(minLength: 0)
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 118, maxHeight: .infinity, alignment: .topLeading)
        .background(DailyPalette.surface, in: RoundedRectangle(cornerRadius: DailySpace.radius, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

/// Сітка з рівними колонками; висота рядка — за найвищою клітинкою.
/// Плиток небагато, тож розміри всіх клітинок рахуються одразу. Довгі списки складаються з окремих рядків у LazyVStack.
struct EvenGrid: Layout {
    var columns = 2
    var gap: CGFloat = 10
    var line: CGFloat = 10
    struct Cache { var width: CGFloat = -1; var rows: [CGFloat] = [] }
    func makeCache(subviews: Subviews) -> Cache { Cache() }
    func updateCache(_ cache: inout Cache, subviews: Subviews) { cache = Cache() }

    private func column(_ width: CGFloat) -> CGFloat { max(0, (width - gap * CGFloat(columns - 1)) / CGFloat(columns)) }
    private func rows(_ views: Subviews, _ width: CGFloat, _ cache: inout Cache) -> [CGFloat] {
        if cache.width == width { return cache.rows }
        let cell = ProposedViewSize(width: column(width), height: nil)
        var out: [CGFloat] = []
        for start in stride(from: 0, to: views.count, by: columns) {
            var top: CGFloat = 0
            for i in start..<min(start + columns, views.count) { top = max(top, views[i].sizeThatFits(cell).height) }
            out.append(top)
        }
        cache.width = width; cache.rows = out
        return out
    }
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) -> CGSize {
        var width: CGFloat = 320
        if let w = proposal.width, w.isFinite { width = w }
        let r = rows(subviews, width, &cache)
        return CGSize(width: width, height: r.reduce(0, +) + line * CGFloat(max(0, r.count - 1)))
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout Cache) {
        let w = column(bounds.width), r = rows(subviews, bounds.width, &cache)
        var y = bounds.minY
        for (n, height) in r.enumerated() {
            for c in 0..<columns where n * columns + c < subviews.count {
                let x = bounds.minX + CGFloat(c) * (w + gap) + w / 2
                subviews[n * columns + c].place(at: CGPoint(x: x, y: y), anchor: .top, proposal: ProposedViewSize(width: w, height: height))
            }
            y += height + line
        }
    }
}

/// Дві колонки, а на великому тексті одна.
struct TileGrid<Content: View>: View {
    @Environment(\.dynamicTypeSize) private var type
    @ViewBuilder var content: Content
    var body: some View {
        EvenGrid(columns: type.isAccessibilitySize ? 1 : 2) { content }
    }
}

/// Горизонтальний вибір: дні тижня, типи страв.
struct ChoiceChips<T: Hashable>: View {
    let items: [(T, String)]
    @Binding var pick: T
    var tone: DailyTone = .care
    var body: some View {
        ScrollViewReader { proxy in
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(items, id: \.0) { value, name in
                        Button { pick = value } label: {
                            Text(name).font(.subheadline.weight(.semibold))
                                .foregroundStyle(pick == value ? tone.on : .primary)
                                .padding(.horizontal, 14).frame(minWidth: 44, minHeight: 40)
                                .background(pick == value ? tone.color : DailyPalette.surface, in: Capsule())
                                .contentShape(Capsule())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(pick == value ? .isSelected : [])
                        .id(value)
                    }
                }
                .padding(.horizontal, DailySpace.edge)
            }
            .onAppear { proxy.scrollTo(pick, anchor: .center) }
        }
        .padding(.horizontal, -DailySpace.edge)
    }
}
/// Режим дня коротко: канікули, практика, навчання.
enum DailyModeText {
    static func tone(_ kind: String) -> DailyTone {
        switch kind { case "vacation", "holiday": return .wake; case "work": return .work; case "college": return .study; default: return .care }
    }
    static func symbol(_ kind: String) -> String {
        switch kind { case "vacation": return "sun.max"; case "work": return "briefcase"; case "college": return "graduationcap"; default: return "calendar" }
    }
    static func range(_ from: String, _ to: String) -> String {
        guard !from.isEmpty, !to.isEmpty else { return "" }
        let a = DailyFormat.dayMonth(DailyFormat.date(from))
        return from == to ? a : a + " – " + DailyFormat.dayMonth(DailyFormat.date(to))
    }
    static func next(_ m: VMode) -> String {
        guard !m.nextKey.isEmpty else { return "" }
        let day = DailyFormat.dayMonth(DailyFormat.date(m.nextKey)), wake = m.wake.isEmpty ? "" : ", підйом о " + m.wake
        return "З \(day): \(m.next)\(wake)"
    }
}

/// Час у хвилинах ↔ Date для DatePicker.
func timeBinding(_ get: @escaping () -> String, _ set: @escaping (String) -> Void) -> Binding<Date> {
    Binding(
        get: { DailyFormat.date(DailyFormat.key(DailyClock.now), minute: DailyFormat.minutes(get())) },
        set: { d in
            let x = DailyFormat.calendar.dateComponents([.hour, .minute], from: d)
            set(String(format: "%02d:%02d", x.hour ?? 0, x.minute ?? 0))
        })
}

func shiftKey(_ key: String, _ days: Int) -> String {
    DailyFormat.key(DailyFormat.calendar.date(byAdding: .day, value: days, to: DailyFormat.date(key)) ?? DailyFormat.date(key))
}