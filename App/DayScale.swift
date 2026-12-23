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

struct DayScaleHeader: View {
    let p: VProgress
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            SectionTitle(text: "Шкала дня")
            if p.total > 0 {
                Text("Виконано \(p.done) з \(p.total)").font(.subheadline.monospacedDigit()).foregroundStyle(.secondary).fixedSize()
            }
        }
    }
}

/// Компактна шкала дня. Минуле згорнуте; вільний час — тихий проміжок без галочок.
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
        VStack(spacing: 8) {
            if !past.isEmpty {
                Button { showPast.toggle() } label: {
                    HStack {
                        Image(systemName: showPast ? "chevron.down" : "chevron.right").font(.footnote.weight(.semibold)).frame(width: 16)
                        Text("Раніше сьогодні")
                        Spacer(minLength: 8)
                        Text(pastText(past)).foregroundStyle(.secondary).multilineTextAlignment(.trailing)
                    }
                    .font(.subheadline)
                    .padding(.horizontal, 16).frame(minHeight: 44)
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityValue(showPast ? "Розгорнуто" : "Згорнуто")
                if showPast { ForEach(past) { row($0, today) } }
            }
            ForEach(rest) { row($0, today) }
        }
    }

    @ViewBuilder private func row(_ item: ScaleItem, _ today: Bool) -> some View {
        switch item {
        case .gap(let b): GapRow(b: b, now: b.id == currentId)
        case .single(let b): Card(padding: 0) { BlockRow(b: b, key: day.key, now: b.id == currentId, today: today, onOpen: onOpen) }
        case .group(let name, let list): GroupCard(name: name, list: list, key: day.key, currentId: currentId, today: today, onOpen: onOpen)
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

/// Вільний час: штрихова лінія й тривалість. Не відмічається і не впливає на статистику.
struct GapRow: View {
    let b: VBlock
    let now: Bool
    var body: some View {
        HStack(spacing: 12) {
            Rectangle().fill(.clear).frame(width: 2, height: 28)
                .overlay { GeometryReader { g in Path { p in p.move(to: .init(x: 1, y: 0)); p.addLine(to: .init(x: 1, y: g.size.height)) }.stroke(Color.secondary.opacity(0.5), style: StrokeStyle(lineWidth: 2, dash: [3, 4])) } }
                .padding(.leading, 22)
            VStack(alignment: .leading, spacing: 1) {
                Text((now ? "Зараз вільно до " : "Вільно до ") + DailyFormat.hmMin(Int(min(b.e, 1439))) + " · " + DailyFormat.dur(Int(b.e - b.s)))
                    .font(.subheadline.monospacedDigit()).foregroundStyle(now ? .primary : .secondary)
                if !b.hint.isEmpty { Text(b.hint).font(.caption).foregroundStyle(.secondary) }
            }
            Spacer(minLength: 0)
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

/// Чекліст суміжних кроків: одна назва, спільний час і час кожного кроку.
struct GroupCard: View {
    let name: String
    let list: [VBlock]
    let key: String
    let currentId: String?
    let today: Bool
    let onOpen: (VBlock) -> Void
    var body: some View {
        Card(padding: 0) {
            VStack(alignment: .leading, spacing: 0) {
                HStack(alignment: .firstTextBaseline) {
                    Text(name).font(.headline)
                    Spacer(minLength: 8)
                    Text(DailyFormat.hmMin(Int(list.first?.s ?? 0)) + "–" + DailyFormat.hmMin(Int(min(list.last?.e ?? 0, 1439))))
                        .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                }
                .padding(.horizontal, 16).padding(.top, 14).padding(.bottom, 4)
                .accessibilityElement(children: .combine).accessibilityAddTraits(.isHeader)
                ForEach(list) { b in
                    BlockRow(b: b, key: key, now: b.id == currentId, today: today, onOpen: onOpen)
                    if b.id != list.last?.id { Divider().padding(.leading, 70) }
                }
            }
        }
    }
}

struct BlockRow: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dynamicTypeSize) private var type
    @ScaledMetric(relativeTo: .subheadline) private var timeWidth: CGFloat = 46
    let b: VBlock
    let key: String
    let now: Bool
    let today: Bool
    let onOpen: (VBlock) -> Void

    var body: some View {
        HStack(spacing: 4) {
            Button { onOpen(b) } label: { content }
                .buttonStyle(.plain)
                .accessibilityIdentifier("row." + b.id)
            if tickable { tick }
        }
        .padding(.leading, 16).padding(.trailing, tickable ? 6 : 16)
        .background(now ? DailyPalette.soft : .clear, in: RoundedRectangle(cornerRadius: DailySpace.radius, style: .continuous))
        .contextMenu { BlockMenu(b: b, key: key) }
    }

    private var content: some View {
        let big = type.isAccessibilitySize
        let layout = big ? AnyLayout(VStackLayout(alignment: .leading, spacing: 2)) : AnyLayout(HStackLayout(alignment: .firstTextBaseline, spacing: 12))
        return layout {
            Text(DailyFormat.hmMin(Int(b.s)))
                .font(.subheadline.weight(now ? .bold : .medium).monospacedDigit())
                .foregroundStyle(now ? DailyPalette.accent : b.isClosed ? .secondary : .primary)
                .lineLimit(1).fixedSize()
                .frame(minWidth: big ? nil : timeWidth, alignment: .leading)
            VStack(alignment: .leading, spacing: 2) {
                Text(b.title).font(.body.weight(now ? .semibold : .regular))
                    .strikethrough(b.st == "skipped" || b.st == "cancelled", color: .secondary)
                    .foregroundStyle(b.isClosed ? .secondary : .primary)
                    .multilineTextAlignment(.leading)
                if !note.isEmpty { Text(note).font(.caption.monospacedDigit()).foregroundStyle(.secondary).multilineTextAlignment(.leading) }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
        .padding(.vertical, 10)
        .frame(minHeight: 44)
        .contentShape(Rectangle())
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
                .font(.title3).foregroundStyle(b.isDone ? DailyPalette.accent : .secondary)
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
    var body: some View {
        let products = model.engine.care()?.products ?? []
        VStack(alignment: .leading, spacing: 0) {
            ForEach(Array(b.items.enumerated()), id: \.offset) { i, s in
                let on = (b.chk ?? []).contains(i)
                Button {
                    model.engine.toggleItem(key, block: b.id, index: i); model.changed()
                } label: {
                    HStack(spacing: 10) {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(on ? DailyPalette.accent : .secondary)
                        Text(s).font(compact ? .subheadline : .body).foregroundStyle(on ? .secondary : .primary).multilineTextAlignment(.leading)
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