import SwiftUI

/// Рядок шкали: вільний проміжок, окрема справа або короткий чекліст суміжних кроків.
enum ScaleItem: Identifiable {
    case gap(VBlock)
    case single(VBlock)
    case group(String, [VBlock])

    var blocks: [VBlock] {
        switch self { case .gap(let b), .single(let b): return [b]; case .group(_, let list): return list }
    }
    var id: String { (blocks.first?.id ?? "") + "." + String(blocks.count) }

    static func build(_ blocks: [VBlock]) -> [ScaleItem] {
        var out: [ScaleItem] = [], run: [VBlock] = []
        func flush() {
            if run.count > 1 { out.append(.group(run[0].card, run)) } else if let b = run.first { out.append(.single(b)) }
            run = []
        }
        for b in blocks {
            if b.gap { flush(); out.append(.gap(b)); continue }
            if b.card.isEmpty { flush(); out.append(.single(b)); continue }
            if let last = run.last, last.card != b.card { flush() }
            run.append(b)
        }
        flush()
        return out
    }
}

// MARK: - Стрічка дня

/// Ліва «рейка»: кольорова капсула справи, висота якої залежить від тривалості, і лінія до наступної.
enum DayRail {
    static let width: CGFloat = 44
    static func height(_ minutes: Double) -> CGFloat { min(112, max(44, 44 + (minutes - 20) * 0.45)) }
}

private struct RailLine: Shape {
    func path(in r: CGRect) -> Path { Path { $0.move(to: CGPoint(x: r.midX, y: r.minY)); $0.addLine(to: CGPoint(x: r.midX, y: r.maxY)) } }
}

private struct RailBack: View {
    var dashed = false
    var body: some View {
        RailLine()
            .stroke(Color.primary.opacity(dashed ? 0.32 : 0.14), style: StrokeStyle(lineWidth: dashed ? 3 : 2, lineCap: .round, dash: dashed ? [0.5, 8] : []))
            .frame(width: DayRail.width)
            .accessibilityHidden(true)
    }
}

private struct RailCapsule: View {
    let symbol: String
    let tone: DailyTone
    let height: CGFloat
    var closed = false
    var body: some View {
        Image(systemName: symbol)
            .font(.system(size: 17, weight: .semibold))
            .foregroundStyle(closed ? tone.color : tone.on)
            .frame(width: DayRail.width, height: height)
            .background { Capsule().fill(DailyPalette.back); Capsule().fill(closed ? tone.soft : tone.color) }
            .accessibilityHidden(true)
    }
}

/// Стрічка дня. Минуле згорнуте; вільний час — тихий проміжок без галочок.
struct DayScale: View {
    @EnvironmentObject var model: AppModel
    @State private var showPast = false
    let day: VDay
    let currentId: String?
    let onOpen: (VBlock) -> Void

    var body: some View {
        let today = day.key == model.todayKey
        let items = ScaleItem.build(day.blocks)
        let past = today ? items.filter(isPast) : []
        let rest = today ? items.filter { !isPast($0) } : items
        VStack(alignment: .leading, spacing: 0) {
            if !past.isEmpty {
                Button { showPast.toggle() } label: {
                    HStack(spacing: 12) {
                        Image(systemName: showPast ? "chevron.up" : "chevron.down").font(.footnote.weight(.bold)).frame(width: DayRail.width)
                        Text("Раніше сьогодні").fontWeight(.semibold)
                        Spacer(minLength: 8)
                        Text(pastText(past)).foregroundStyle(DailyPalette.quiet).multilineTextAlignment(.trailing)
                    }
                    .font(.subheadline)
                    .padding(.trailing, 14).frame(minHeight: 44)
                    .background(DailyPalette.surface, in: Capsule())
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .padding(.bottom, 10)
                .accessibilityValue(showPast ? "Розгорнуто" : "Згорнуто")
                if showPast { ForEach(past) { row($0, today) } }
            }
            ForEach(rest) { row($0, today) }
        }
    }

    @ViewBuilder private func row(_ item: ScaleItem, _ today: Bool) -> some View {
        switch item {
        case .gap(let b): GapRow(b: b, now: b.id == currentId)
        case .single(let b): BlockRow(b: b, key: day.key, now: b.id == currentId, today: today, onOpen: onOpen)
        case .group(let name, let list): GroupRow(name: name, list: list, key: day.key, currentId: currentId, today: today, onOpen: onOpen)
        }
    }

    private func isPast(_ item: ScaleItem) -> Bool {
        item.blocks.allSatisfy { ($0.isClosed || $0.end <= model.now) && $0.id != currentId }
    }
    private func pastText(_ items: [ScaleItem]) -> String {
        let all = items.flatMap(\.blocks).filter(\.counted), done = all.filter(\.isDone).count
        let open = all.filter { !$0.isClosed }.count
        return "виконано \(done)" + (open > 0 ? " · без відмітки \(open)" : "")
    }
}

/// Вільний час: крапки замість капсули й тривалість. Не відмічається і не впливає на статистику.
struct GapRow: View {
    let b: VBlock
    let now: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 1) {
            Text((now ? "Зараз вільно до " : "Вільно до ") + DailyFormat.hmMin(Int(min(b.e, 1439))) + " · " + DailyFormat.dur(Int(b.e - b.s)))
                .font(.subheadline.weight(now ? .semibold : .regular).monospacedDigit()).foregroundStyle(now ? Color.primary : DailyPalette.quiet)
            if !b.hint.isEmpty { Text(b.hint).font(.footnote).foregroundStyle(DailyPalette.quiet) }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(.leading, DayRail.width + 12).padding(.vertical, 4)
        .background(alignment: .leading) { RailBack(dashed: true) }
        .accessibilityElement(children: .combine)
    }
}

/// Суміжні кроки під однією капсулою: назва, спільний час і час кожного кроку.
struct GroupRow: View {
    let name: String
    let list: [VBlock]
    let key: String
    let currentId: String?
    let today: Bool
    let onOpen: (VBlock) -> Void
    var body: some View {
        let first = list.first, closed = list.allSatisfy(\.isClosed), now = list.contains { $0.id == currentId }
        let tone = (list.first { $0.id == currentId } ?? first)?.tone ?? .care
        HStack(alignment: .top, spacing: 12) {
            RailCapsule(symbol: closed ? "checkmark" : (first?.symbol ?? "circle"), tone: tone, height: DayRail.height((list.last?.e ?? 0) - (first?.s ?? 0)), closed: closed)
            VStack(alignment: .leading, spacing: 0) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(DailyFormat.hmMin(Int(first?.s ?? 0)) + "–" + DailyFormat.hmMin(Int(min(list.last?.e ?? 0, 1439))))
                        .font(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(now ? tone.color : DailyPalette.quiet)
                    Text(name).font(.headline)
                }
                .padding(.horizontal, 14).padding(.top, 12).padding(.bottom, 2)
                .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                ForEach(list) { b in BlockRow(b: b, key: key, now: b.id == currentId, today: today, inGroup: true, onOpen: onOpen) }
            }
            .padding(.bottom, 6)
            .background(DailyPalette.surface, in: RoundedRectangle(cornerRadius: DailySpace.radius, style: .continuous))
        }
        .padding(.bottom, 10)
        .background(alignment: .leading) { RailBack() }
    }
}

struct BlockRow: View {
    @EnvironmentObject var model: AppModel
    let b: VBlock
    let key: String
    let now: Bool
    let today: Bool
    var inGroup = false
    let onOpen: (VBlock) -> Void

    var body: some View {
        if inGroup { line } else {
            HStack(alignment: .top, spacing: 12) {
                RailCapsule(symbol: b.isDone ? "checkmark" : b.isClosed ? "minus" : b.symbol, tone: b.tone, height: DayRail.height(["night", "sleep"].contains(b.id) ? 40 : b.e - b.s), closed: b.isClosed)
                line
                    .padding(.vertical, now ? 2 : 0)
                    .background(now ? b.tone.soft : .clear, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            }
            .padding(.bottom, 10)
            .background(alignment: .leading) { RailBack() }
        }
    }

    private var line: some View {
        HStack(spacing: 0) {
            Button { onOpen(b) } label: { inGroup ? AnyView(step) : AnyView(content) }
                .buttonStyle(.plain)
                .accessibilityIdentifier("row." + b.id)
            if tickable { tick }
        }
        .contextMenu { BlockMenu(b: b, key: key) }
    }

    /// Окрема справа: час над назвою, пояснення під нею.
    private var content: some View {
        VStack(alignment: .leading, spacing: 1) {
            HStack(spacing: 6) {
                Text(timeText).font(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(now ? b.tone.color : DailyPalette.quiet)
                if now { Text("зараз").font(.caption2.weight(.bold)).foregroundStyle(b.tone.on).padding(.horizontal, 7).padding(.vertical, 2).background(b.tone.color, in: Capsule()) }
            }
            title.font(.body.weight(.semibold))
            if !note.isEmpty { Text(note).font(.footnote.monospacedDigit()).foregroundStyle(DailyPalette.quiet).multilineTextAlignment(.leading) }
        }
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .padding(.leading, now ? 12 : 2)
        .contentShape(Rectangle())
    }

    /// Крок усередині групи: коротка лінія «час — назва».
    private var step: some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Text(DailyFormat.hmMin(Int(b.s))).font(.subheadline.weight(now ? .bold : .medium).monospacedDigit()).foregroundStyle(now ? b.tone.color : DailyPalette.quiet).fixedSize()
            VStack(alignment: .leading, spacing: 1) {
                title.font(.subheadline.weight(now ? .semibold : .regular))
                if !note.isEmpty { Text(note).font(.caption.monospacedDigit()).foregroundStyle(DailyPalette.quiet).multilineTextAlignment(.leading) }
            }
            Spacer(minLength: 0)
        }
        .padding(.leading, 14)
        .frame(maxWidth: .infinity, minHeight: 44, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var title: some View {
        Text(b.title)
            .strikethrough(b.st == "skipped" || b.st == "cancelled", color: .secondary)
            .foregroundStyle(b.isClosed ? DailyPalette.quiet : Color.primary)
            .multilineTextAlignment(.leading)
    }

    private var timeText: String {
        let a = DailyFormat.hmMin(Int(b.s))
        guard b.e - b.s >= 5, !["night", "sleep"].contains(b.id) else { return a }
        return a + "–" + DailyFormat.hmMin(Int(min(b.e, 1439)))
    }

    /// Один рядок пояснення: тривалість, стан або місце.
    private var note: String {
        var x: [String] = []
        if b.e > b.s && b.e - b.s >= 20 && !["night", "sleep"].contains(b.id) { x.append(DailyFormat.dur(Int(b.e - b.s))) }
        if b.ask { x.append("Уточнити") }
        else if ["skipped", "cancelled", "moved"].contains(b.st) { x.append(StatusText.names[b.st] ?? "") }
        else if b.moved { x.append("Перенесено") }
        if !b.pause.isEmpty { x.append("Пауза · " + b.pause) }
        if ["night", "sleep", "gym", "gym-go", "work", "work-go"].contains(b.id), !b.sub.isEmpty { x.append(b.sub) }
        if !b.hint.isEmpty { x.append(b.hint) }
        return x.joined(separator: " · ")
    }

    /// Заняття можна завершити лише після початку: дотик до майбутнього тренування не має зсунути день.
    private var tickable: Bool { today && b.counted && (b.isClosed || (b.type != "fixed" && (b.type != "manual" || b.start <= model.now))) }

    private var tick: some View {
        Button {
            if b.isClosed { model.act("reopen", b.id) } else { model.act(b.type == "manual" || b.id == "gym" ? "finish" : "done", b.id) }
        } label: {
            Image(systemName: b.isDone ? "checkmark.circle.fill" : b.isClosed ? "minus.circle" : "circle")
                .font(.title2).foregroundStyle(b.isDone ? b.tone.color : DailyPalette.quiet)
                .frame(width: 44, height: 44).contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(b.isClosed ? "Повернути: " + b.title : "Виконано: " + b.title)
    }
}
/// Меню справи: виконано, пропустити, перенести.
struct BlockMenu: View {
    @EnvironmentObject var model: AppModel
    let b: VBlock
    let key: String
    var body: some View {
        if key == model.todayKey && !b.gap && b.type != "fixed" {
            if b.isClosed {
                Button("Повернути", systemImage: "arrow.uturn.backward") { model.act("reopen", b.id) }
            } else {
                Button("Виконано", systemImage: "checkmark") { model.act(b.type == "manual" ? "finish" : "done", b.id) }
                Button("Пропустити", systemImage: "forward.end") { model.act("skip", b.id) }
                Button("+10 хв", systemImage: "clock") { model.act("snooze", b.id, n: 10) }
                Button("+30 хв", systemImage: "clock.arrow.circlepath") { model.act("snooze", b.id, n: 30) }
            }
        }
    }
}

/// Кроки справи, які можна відмічати окремо.
struct CheckRows: View {
    @EnvironmentObject var model: AppModel
    let b: VBlock
    let key: String
    var compact = false
    var tone: DailyTone = .care
    var body: some View {
        let products = model.engine.care()?.products ?? []
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(b.items.enumerated()), id: \.offset) { i, s in
                let on = (b.chk ?? []).contains(i)
                Button {
                    model.engine.toggleItem(key, block: b.id, index: i); model.changed()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(on ? tone.color : DailyPalette.quiet)
                        Text(s).font(compact ? .subheadline : .body).foregroundStyle(on ? DailyPalette.quiet : Color.primary).multilineTextAlignment(.leading)
                        Spacer(minLength: 4)
                        if let photo = DailyPhotos.thumb(products.first(where: { !$0.name.isEmpty && ($0.short == s || $0.name == s) })?.photo) {
                            Image(uiImage: photo).resizable().scaledToFill().frame(width: 36, height: 36).clipShape(RoundedRectangle(cornerRadius: 8)).accessibilityHidden(true)
                        }
                    }
                    .frame(minHeight: 40).contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .disabled(key != model.todayKey)
                .accessibilityAddTraits(on ? .isSelected : [])
            }
        }
    }
}