import SwiftUI

/// День, тиждень і місяць. Дата, яку переглядають, відкриває власний план.
enum CalMode: String, CaseIterable, Identifiable { case day = "День", week = "Тиждень", month = "Місяць"; var id: String { rawValue } }

struct CalendarScreen: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dynamicTypeSize) private var type
    @State private var mode: CalMode = .month
    @State private var selected = DailyFormat.key(DailyClock.now)
    @State private var anchor = DailyClock.now
    @State private var editing: VEvent?
    @State private var showRange = false

    private var cal: Calendar { var c = DailyFormat.calendar; c.firstWeekday = 2; return c }

    var body: some View {
        let _ = model.tick
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DailySpace.gap) {
                    Picker("Вигляд", selection: $mode) { ForEach(CalMode.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                    switch mode {
                    case .month: MonthGrid(anchor: anchor, selected: $selected)
                    case .week: WeekList(anchor: anchor, selected: $selected)
                    case .day: EmptyView()
                    }
                    DayDetail(key: selected, onEdit: { editing = $0 })
                }
                .padding(.horizontal, DailySpace.edge).padding(.bottom, 32)
            }
            .background(DailyPalette.back)
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button("Назад", systemImage: "chevron.left") { shift(-1) }
                    Button("Вперед", systemImage: "chevron.right") { shift(1) }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Сьогодні", systemImage: "sun.max") { anchor = DailyClock.now; selected = model.todayKey }
                    Menu("Додати", systemImage: "plus") {
                        Button("Нова подія", systemImage: "calendar.badge.plus") {
                            editing = VEvent(id: "", name: "", date: selected, s: "18:00", e: "19:00", place: "", note: "", rep: "none", until: nil, skip: [])
                        }
                        Button("Канікули або вихідні", systemImage: "sun.max") { showRange = true }
                    }
                }
            }
            .sheet(item: $editing) { e in EventEditor(event: e) }
            .sheet(isPresented: $showRange) { RangeEditor(range: nil, start: selected) }
            .onChange(of: model.calendarKey, initial: true) { _, k in if let k { selected = k; anchor = DailyFormat.date(k); mode = .day; model.calendarKey = nil } }
        }
    }

    private var title: String {
        switch mode {
        case .month: return type.isAccessibilitySize ? String(DailyFormat.monthYear(anchor).split(separator: " ").first ?? "") : DailyFormat.monthYear(anchor)
        case .week:
            let start = cal.dateInterval(of: .weekOfYear, for: anchor)?.start ?? anchor
            return DailyFormat.shortDay(start) + " – " + DailyFormat.shortDay(cal.date(byAdding: .day, value: 6, to: start) ?? start)
        case .day: return DailyFormat.dayMonth(DailyFormat.date(selected))
        }
    }

    private func shift(_ n: Int) {
        switch mode {
        case .month: anchor = cal.date(byAdding: .month, value: n, to: cal.dateInterval(of: .month, for: anchor)?.start ?? anchor) ?? anchor
        case .week: selected = shiftKey(selected, 7 * n); anchor = DailyFormat.date(selected)
        case .day: selected = shiftKey(selected, n); anchor = DailyFormat.date(selected)
        }
    }
}

/// Період, до якого належить день: смуга під датами й підпис у легенді.
enum DayPeriod: String, CaseIterable {
    case vacation = "Канікули", work = "Практика", college = "Навчання"
    static func of(_ d: VMonthDay, _ ranges: [VRange]) -> DayPeriod? {
        if ranges.contains(where: { $0.kind == "vacation" && $0.from <= d.key && d.key <= $0.to }) { return .vacation }
        if !d.work.isEmpty { return .work }
        return d.college.isEmpty ? nil : .college
    }
    var symbol: String { switch self { case .vacation: return "sun.max.fill"; case .work: return "briefcase.fill"; case .college: return "graduationcap.fill" } }
    var tone: DailyTone { switch self { case .vacation: return .wake; case .work: return .work; case .college: return .study } }
}

extension Engine {
    /// Сім днів тижня від понеділка: лише підсумки, без побудови кожного дня.
    func week(of key: String) -> [VMonthDay] {
        var c = DailyFormat.calendar; c.firstWeekday = 2
        let date = DailyFormat.date(key), first = DailyFormat.key(c.dateInterval(of: .weekOfYear, for: date)?.start ?? date)
        let keys = (0..<7).map { shiftKey(first, $0) }
        let months = Set(keys.map { String($0.prefix(7)) }).flatMap { m in month(year: Int(m.prefix(4)) ?? 2026, month0: (Int(m.suffix(2)) ?? 1) - 1) }
        return keys.compactMap { k in months.first { $0.key == k } }
    }
}

/// Кольорові крапки занять дня. Точний зміст читає VoiceOver і показує вибраний день.
struct DayDots: View {
    let d: VMonthDay
    var plain = false
    static func tones(_ d: VMonthDay) -> [DailyTone] {
        var x: [DailyTone] = []
        if !d.work.isEmpty { x.append(.work) }
        if !d.college.isEmpty || (!d.spanish.isEmpty && !d.ask) { x.append(.study) }
        if !d.gym.isEmpty { x.append(.gym) }
        if !d.own.isEmpty || !d.events.isEmpty { x.append(.custom) }
        return x
    }
    var body: some View {
        HStack(spacing: 3) {
            ForEach(DayDots.tones(d), id: \.self) { t in Circle().fill(plain ? DailyPalette.onAccent : t.color).frame(width: 6, height: 6) }
            if d.ask { Image(systemName: "questionmark").font(.system(size: 9, weight: .heavy)).foregroundStyle(plain ? DailyPalette.onAccent : DailyTone.wake.color) }
            if d.changed { Image(systemName: "pencil").font(.system(size: 8, weight: .heavy)).foregroundStyle(plain ? DailyPalette.onAccent : DailyPalette.quiet) }
        }
        .frame(height: 10)
        .accessibilityHidden(true)
    }
}

struct MonthGrid: View {
    @EnvironmentObject var model: AppModel
    let anchor: Date
    @Binding var selected: String

    @ViewBuilder private func legend(_ periods: [DayPeriod], _ days: [VMonthDay]) -> some View {
        ForEach(periods, id: \.self) { p in
            HStack(spacing: 5) { RoundedRectangle(cornerRadius: 3).fill(p.tone.soft).overlay { RoundedRectangle(cornerRadius: 3).strokeBorder(p.tone.color.opacity(0.5)) }.frame(width: 16, height: 12); Text(p.rawValue) }
        }
        let tones = Set(days.flatMap { DayDots.tones($0) })
        let kinds: [(DailyTone, String)] = [(.gym, "Зал"), (.study, days.contains(where: { !$0.college.isEmpty }) ? "Заняття" : "Іспанська"), (.custom, "Події")]
        ForEach(kinds, id: \.0) { t, name in
            if tones.contains(t) { HStack(spacing: 5) { Circle().fill(t.color).frame(width: 7, height: 7); Text(name) } }
        }
        if days.contains(where: \.ask) { HStack(spacing: 4) { Image(systemName: "questionmark").fontWeight(.heavy).foregroundStyle(DailyTone.wake.color); Text("Уточнити") } }
        if days.contains(where: \.changed) { HStack(spacing: 4) { Image(systemName: "pencil"); Text("Змінено") } }
    }

    var body: some View {
        let c = DailyFormat.calendar, y = c.component(.year, from: anchor), m = c.component(.month, from: anchor)
        let days = model.engine.month(year: y, month0: m - 1), ranges = model.engine.ranges()
        let lead = days.first.map { ($0.info.dow + 6) % 7 } ?? 0
        let periods = DayPeriod.allCases.filter { p in days.contains { DayPeriod.of($0, ranges) == p } }
        Card(padding: 12) {
            VStack(alignment: .leading, spacing: 12) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 6) {
                    ForEach(["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Нд"], id: \.self) { Text($0).font(.caption.weight(.semibold)).foregroundStyle(DailyPalette.quiet) }
                    ForEach(0..<lead, id: \.self) { Color.clear.frame(height: 52).id("lead\($0)") }
                    ForEach(Array(days.enumerated()), id: \.element.id) { i, d in
                        let p = DayPeriod.of(d, ranges), col = (lead + i) % 7
                        MonthCell(d: d, period: p,
                                  first: col == 0 || i == 0 || DayPeriod.of(days[i - 1], ranges) != p,
                                  last: col == 6 || i == days.count - 1 || DayPeriod.of(days[i + 1], ranges) != p,
                                  selected: d.key == selected, today: d.key == model.todayKey) { selected = d.key }
                    }
                }
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                FlowRow(spacing: 12, line: 6) { legend(periods, days) }
                    .font(.caption).foregroundStyle(DailyPalette.quiet)
                    .accessibilityHidden(true)
            }
        }
    }
}

/// Рядок, що переноситься на наступну лінію, коли не вистачає місця.
struct FlowRow: Layout {
    var spacing: CGFloat = 8
    var line: CGFloat = 8
    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let r = place(subviews, proposal.width ?? .infinity)
        return CGSize(width: proposal.width ?? r.width, height: r.height)
    }
    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        for (v, p) in zip(subviews, place(subviews, bounds.width).points) {
            v.place(at: CGPoint(x: bounds.minX + p.x, y: bounds.minY + p.y), proposal: ProposedViewSize(width: min(bounds.width, v.sizeThatFits(.unspecified).width), height: nil))
        }
    }
    private func place(_ views: Subviews, _ width: CGFloat) -> (points: [CGPoint], width: CGFloat, height: CGFloat) {
        var x: CGFloat = 0, y: CGFloat = 0, row: CGFloat = 0, wide: CGFloat = 0, out: [CGPoint] = []
        for v in views {
            let s = v.sizeThatFits(.unspecified), w = min(s.width, width)
            if x > 0 && x + w > width { x = 0; y += row + line; row = 0 }
            out.append(CGPoint(x: x, y: y)); x += w + spacing; row = max(row, s.height); wide = max(wide, x - spacing)
        }
        return (out, wide, y + row)
    }
}

private struct MonthCell: View {
    let d: VMonthDay
    let period: DayPeriod?
    let first: Bool
    let last: Bool
    let selected: Bool
    let today: Bool
    let tap: () -> Void
    var body: some View {
        Button(action: tap) {
            VStack(spacing: 1) {
                Text(String(Int(d.key.suffix(2)) ?? 0))
                    .font(.callout.weight(today || selected ? .bold : .medium).monospacedDigit())
                    .foregroundStyle(selected ? DailyPalette.onAccent : today ? DailyPalette.accent : .primary)
                    .frame(width: 34, height: 34)
                    .background { if selected { Circle().fill(DailyPalette.accent) } else if today { Circle().strokeBorder(DailyPalette.accent, lineWidth: 2) } }
                DayDots(d: d)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 4)
            .background {
                if let period {
                    UnevenRoundedRectangle(topLeadingRadius: first ? 16 : 0, bottomLeadingRadius: first ? 16 : 0, bottomTrailingRadius: last ? 16 : 0, topTrailingRadius: last ? 16 : 0, style: .continuous).fill(period.tone.soft)
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(DailyFormat.title(DailyFormat.date(d.key)))
        .accessibilityValue(DaySummary.text(d, period).joined(separator: ", "))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}
enum DaySummary {
    struct Row: Hashable { let text: String; let tone: DailyTone }
    static func rows(_ d: VMonthDay, _ p: DayPeriod?) -> [Row] {
        var x: [Row] = []
        if !d.work.isEmpty { x.append(Row(text: "Практика " + d.work, tone: .work)) }
        if !d.college.isEmpty { x.append(Row(text: "Коледж " + d.college, tone: .study)) }
        if !d.gym.isEmpty { x.append(Row(text: d.gym, tone: .gym)) }
        if !d.spanish.isEmpty { x.append(Row(text: "Іспанська " + d.spanish + (d.ask ? " · уточнити" : ""), tone: .study)) } else if d.ask { x.append(Row(text: "Уточнити", tone: .wake)) }
        x += d.events.map { Row(text: $0, tone: .custom) }
        x += d.own.map { Row(text: "\($0.name) \($0.s)–\($0.e)", tone: .custom) }
        if x.isEmpty { x.append(Row(text: p == .vacation ? "Без занять" : d.info.label, tone: .free)) }
        if d.changed { x.append(Row(text: "є зміни", tone: .free)) }
        return x
    }
    static func text(_ d: VMonthDay, _ p: DayPeriod?) -> [String] { rows(d, p).map(\.text) }
}

/// Сім днів одним списком: лише головне, без побудови кожного дня.
struct WeekList: View {
    @EnvironmentObject var model: AppModel
    let anchor: Date
    @Binding var selected: String

    var body: some View {
        let days = model.engine.week(of: DailyFormat.key(anchor)), ranges = model.engine.ranges()
        Card(padding: 6) {
            VStack(spacing: 2) {
                ForEach(days) { d in
                    let p = DayPeriod.of(d, ranges), today = d.key == model.todayKey
                    Button { selected = d.key } label: {
                        HStack(alignment: .top, spacing: 14) {
                            VStack(spacing: 0) {
                                Text(DailyFormat.weekday(DailyFormat.date(d.key))).font(.caption.weight(.semibold)).opacity(0.75)
                                Text(String(Int(d.key.suffix(2)) ?? 0)).font(.title3.weight(.bold).monospacedDigit())
                            }
                            .foregroundStyle(today ? DailyPalette.onAccent : .primary)
                            .frame(minWidth: 40).padding(.vertical, 6).padding(.horizontal, 4)
                            .background(today ? DailyPalette.accent : (p?.tone.soft ?? Color.primary.opacity(0.05)), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            VStack(alignment: .leading, spacing: 3) {
                                ForEach(DaySummary.rows(d, p), id: \.text) { x in
                                    HStack(alignment: .firstTextBaseline, spacing: 7) {
                                        Circle().fill(x.tone.color).frame(width: 7, height: 7).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 2 }
                                        Text(x.text).font(.subheadline.monospacedDigit()).multilineTextAlignment(.leading)
                                    }
                                }
                            }
                            .frame(minHeight: 44, alignment: .center)
                            Spacer(minLength: 4)
                            if let p { Image(systemName: p.symbol).font(.footnote).foregroundStyle(p.tone.color).padding(.top, 14).accessibilityLabel(p.rawValue) }
                        }
                        .padding(8)
                        .background(d.key == selected ? DailyPalette.soft : .clear, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(d.key == selected ? .isSelected : [])
                }
            }
        }
    }
}
/// План вибраної дати + власні події.
struct DayDetail: View {
    @EnvironmentObject var model: AppModel
    let key: String
    let onEdit: (VEvent) -> Void
    @State private var selectedBlock: VBlock?
    @State private var editing: IdString?

    var body: some View {
        let d = model.engine.day(key)
        let m = model.engine.month(year: Int(key.prefix(4)) ?? 2026, month0: (Int(key.dropFirst(5).prefix(2)) ?? 1) - 1).first(where: { $0.key == key })
        let own = model.engine.events().filter { e in m?.own.contains(where: { $0.id == e.id }) ?? false }
        VStack(alignment: .leading, spacing: DailySpace.gap) {
            HStack(alignment: .top) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(DailyFormat.title(DailyFormat.date(key))).font(.title2.weight(.bold)).fixedSize(horizontal: false, vertical: true)
                    if let i = d?.info { Text(i.label + (i.tpl.isEmpty ? "" : " · шаблон «" + i.tpl + "»")).font(.subheadline).foregroundStyle(DailyPalette.quiet) }
                    if let d {
                        FlowRow(spacing: 6, line: 6) {
                            Pill(text: "Підйом " + DailyFormat.hm(d.wakeMs), symbol: "sunrise", tone: .wake)
                            Pill(text: "Сон " + DailyFormat.hm(d.bedMs), symbol: "moon", tone: .sleep)
                        }
                        .padding(.top, 4)
                    }
                }
                Spacer(minLength: 8)
                Button("Змінити") { editing = IdString(id: key) }.buttonStyle(DailySecondaryButtonStyle())
                    .accessibilityLabel("Змінити цей день")
            }
            .padding(.top, 8)
            ForEach(d?.asks ?? []) { a in AskCard(a: a, showDate: false).id(a.key + a.id) }
            ForEach(d?.edit.diffs ?? []) { DiffCard(key: key, diff: $0) }
            ForEach(d?.warn ?? [], id: \.self) { WarnRow(text: $0) }
            ForEach(m?.events ?? [], id: \.self) { e in Label(e, systemImage: "exclamationmark.circle").font(.subheadline.weight(.medium)) }
            if !own.isEmpty {
                Card(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(own) { e in
                            Button { onEdit(e) } label: {
                                HStack {
                                    RowLabel(title: e.name, symbol: "calendar", note: e.s + "–" + e.e + ((e.rep ?? "none") == "none" ? "" : " · повторюється"), tone: .custom)
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                                }
                                .padding(.horizontal, 16).padding(.vertical, 12).contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            if let d { DayScale(day: d, currentId: key == model.todayKey ? model.engine.now()?.id : nil, onOpen: { selectedBlock = $0 }).id(key) }
        }
        .sheet(item: $editing) { DayEditor(key: $0.id) }
        .sheet(item: $selectedBlock) { BlockSheet(block: $0, key: key).presentationDetents([.medium, .large]) }
    }
}

struct EventEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State var event: VEvent
    @State private var date = DailyClock.now
    @State private var hasUntil = false
    @State private var until = DailyClock.now
    let originalDay: String

    init(event: VEvent) {
        _event = State(initialValue: event)
        _date = State(initialValue: DailyFormat.date(event.date))
        _hasUntil = State(initialValue: event.until != nil)
        _until = State(initialValue: DailyFormat.date(event.until ?? event.date))
        originalDay = event.date
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Назва", text: $event.name)
                    TextField("Місце", text: Binding(get: { event.place ?? "" }, set: { event.place = $0 }))
                }
                Section {
                    DatePicker("Дата", selection: $date, displayedComponents: .date)
                    DatePicker("Початок", selection: timeBinding({ event.s }, { event.s = $0 }), displayedComponents: .hourAndMinute)
                    DatePicker("Кінець", selection: timeBinding({ event.e }, { event.e = $0 }), displayedComponents: .hourAndMinute)
                }
                Section("Повтор") {
                    Picker("Повторювати", selection: Binding(get: { event.rep ?? "none" }, set: { event.rep = $0 })) {
                        Text("Ніколи").tag("none"); Text("Щодня").tag("daily"); Text("Щотижня").tag("weekly"); Text("У будні").tag("weekdays")
                    }
                    if (event.rep ?? "none") != "none" {
                        Toggle("До дати", isOn: $hasUntil)
                        if hasUntil { DatePicker("Останній день", selection: $until, displayedComponents: .date) }
                    }
                }
                Section("Нотатка") { TextField("Нотатка", text: Binding(get: { event.note ?? "" }, set: { event.note = $0 }), axis: .vertical) }
                if !event.id.isEmpty {
                    Section {
                        if (event.rep ?? "none") != "none" {
                            Button("Видалити лише \(DailyFormat.dayMonth(DailyFormat.date(originalDay)))", role: .destructive) {
                                model.engine.deleteEvent(event.id, onlyDay: originalDay); model.changed("Подію прибрано з цього дня"); dismiss()
                            }
                        }
                        Button("Видалити подію", role: .destructive) { model.engine.deleteEvent(event.id); model.changed("Подію видалено"); dismiss() }
                    }
                }
            }
            .navigationTitle(event.id.isEmpty ? "Нова подія" : "Подія").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Зберегти") {
                        var e = event
                        e.date = DailyFormat.key(date)
                        e.until = (e.rep ?? "none") != "none" && hasUntil ? DailyFormat.key(until) : nil
                        let r = model.engine.saveEvent(e)
                        if r?.ok == false { model.show(r?.err ?? "Не збережено") } else { model.changed("Збережено"); dismiss() }
                    }
                    .disabled(event.name.trimmingCharacters(in: .whitespaces).isEmpty || DailyFormat.minutes(event.e) <= DailyFormat.minutes(event.s))
                }
            }
        }
    }
}

