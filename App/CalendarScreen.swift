import SwiftUI

/// День, тиждень і місяць. Дата, яку переглядають, відкриває власний план.
enum CalMode: String, CaseIterable, Identifiable { case day = "День", week = "Тиждень", month = "Місяць"; var id: String { rawValue } }

struct CalendarScreen: View {
    @EnvironmentObject var model: AppModel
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
        case .month: return DailyFormat.monthYear(anchor)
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
    var fill: AnyShapeStyle {
        switch self { case .vacation: return AnyShapeStyle(DailyPalette.accent.opacity(0.20)); case .work: return AnyShapeStyle(Color.primary.opacity(0.13)); case .college: return AnyShapeStyle(Color.primary.opacity(0.05)) }
    }
}

struct MonthGrid: View {
    @EnvironmentObject var model: AppModel
    let anchor: Date
    @Binding var selected: String

    @ViewBuilder private func legend(_ periods: [DayPeriod], _ days: [VMonthDay]) -> some View {
        ForEach(periods, id: \.self) { p in
            HStack(spacing: 5) { RoundedRectangle(cornerRadius: 3).fill(p.fill).frame(width: 16, height: 12); Text(p.rawValue) }
        }
        if days.contains(where: \.ask) { HStack(spacing: 4) { Image(systemName: "questionmark"); Text("Уточнити") } }
        if days.contains(where: \.changed) { HStack(spacing: 4) { Image(systemName: "pencil"); Text("Змінено") } }
    }

    var body: some View {
        let c = DailyFormat.calendar, y = c.component(.year, from: anchor), m = c.component(.month, from: anchor)
        let days = model.engine.month(year: y, month0: m - 1), ranges = model.engine.ranges()
        let lead = days.first.map { ($0.info.dow + 6) % 7 } ?? 0
        let periods = DayPeriod.allCases.filter { p in days.contains { DayPeriod.of($0, ranges) == p } }
        Card(padding: 12) {
            VStack(alignment: .leading, spacing: 8) {
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 6) {
                    ForEach(["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Нд"], id: \.self) { Text($0).font(.caption.weight(.medium)).foregroundStyle(.secondary) }
                    ForEach(0..<lead, id: \.self) { Color.clear.frame(height: 48).id("lead\($0)") }
                    ForEach(days) { d in
                        MonthCell(d: d, period: DayPeriod.of(d, ranges), selected: d.key == selected, today: d.key == model.todayKey) { selected = d.key }
                    }
                }
                .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                ViewThatFits(in: .horizontal) {
                    HStack(spacing: 14) { legend(periods, days) }
                    VStack(alignment: .leading, spacing: 4) { legend(periods, days) }
                }
                .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                .accessibilityHidden(true)
            }
        }
    }
}

private struct MonthCell: View {
    let d: VMonthDay
    let period: DayPeriod?
    let selected: Bool
    let today: Bool
    let tap: () -> Void
    var body: some View {
        Button(action: tap) {
            VStack(spacing: 2) {
                Text(String(Int(d.key.suffix(2)) ?? 0))
                    .font(.callout.weight(today || selected ? .bold : .regular).monospacedDigit())
                    .foregroundStyle(selected ? DailyPalette.onAccent : today ? DailyPalette.accent : .primary)
                    .frame(width: 30, height: 30)
                    .background { if selected { Circle().fill(DailyPalette.accent) } else if today { Circle().strokeBorder(DailyPalette.accent, lineWidth: 1.5) } }
                HStack(spacing: 2) {
                    if d.ask { Image(systemName: "questionmark").foregroundStyle(DailyPalette.accent) }
                    if d.changed { Image(systemName: "pencil") }
                    if !d.gym.isEmpty { Image(systemName: "dumbbell.fill") }
                    if !d.spanish.isEmpty && !d.ask { Image(systemName: "character.book.closed.fill") }
                    if !d.own.isEmpty || !d.events.isEmpty { Image(systemName: "circle.fill").scaleEffect(0.6) }
                }
                .font(.system(size: 8, weight: .semibold)).foregroundStyle(.secondary).frame(height: 10)
            }
            .frame(maxWidth: .infinity).padding(.vertical, 3)
            .background(period?.fill ?? AnyShapeStyle(.clear))
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(DailyFormat.title(DailyFormat.date(d.key)))
        .accessibilityValue(DaySummary.text(d, period).joined(separator: ", "))
        .accessibilityAddTraits(selected ? .isSelected : [])
    }
}

enum DaySummary {
    static func text(_ d: VMonthDay, _ p: DayPeriod?) -> [String] {
        var x: [String] = []
        if !d.work.isEmpty { x.append("Практика " + d.work) }
        if !d.college.isEmpty { x.append("Коледж " + d.college) }
        if !d.gym.isEmpty { x.append(d.gym) }
        if !d.spanish.isEmpty { x.append("Іспанська " + d.spanish + (d.ask ? " · уточнити" : "")) } else if d.ask { x.append("Уточнити") }
        x += d.events
        x += d.own.map { "\($0.name) \($0.s)–\($0.e)" }
        if x.isEmpty { x.append(p == .vacation ? "Без занять" : d.info.label) }
        if d.changed { x.append("є зміни") }
        return x
    }
}

/// Сім днів одним списком: лише головне, без побудови кожного дня.
struct WeekList: View {
    @EnvironmentObject var model: AppModel
    let anchor: Date
    @Binding var selected: String

    var body: some View {
        var c = DailyFormat.calendar; c.firstWeekday = 2
        let start = c.dateInterval(of: .weekOfYear, for: anchor)?.start ?? anchor, first = DailyFormat.key(start)
        let keys = (0..<7).map { shiftKey(first, $0) }, ranges = model.engine.ranges()
        let months = Set(keys.map { String($0.prefix(7)) }).flatMap { m in model.engine.month(year: Int(m.prefix(4)) ?? 2026, month0: (Int(m.suffix(2)) ?? 1) - 1) }
        let days = keys.compactMap { k in months.first { $0.key == k } }
        return Card(padding: 0) {
            VStack(spacing: 0) {
                ForEach(days) { d in
                    let p = DayPeriod.of(d, ranges)
                    Button { selected = d.key } label: {
                        HStack(alignment: .top, spacing: 14) {
                            VStack(spacing: 0) {
                                Text(DailyFormat.weekday(DailyFormat.date(d.key))).font(.caption).foregroundStyle(.secondary)
                                Text(String(Int(d.key.suffix(2)) ?? 0)).font(.title3.weight(.semibold).monospacedDigit())
                                    .foregroundStyle(d.key == model.todayKey ? DailyPalette.accent : .primary)
                            }
                            .frame(minWidth: 34)
                            VStack(alignment: .leading, spacing: 2) {
                                ForEach(DaySummary.text(d, p), id: \.self) { Text($0).font(.subheadline.monospacedDigit()).multilineTextAlignment(.leading) }
                            }
                            Spacer(minLength: 4)
                            if let p { Image(systemName: p.symbol).font(.footnote).foregroundStyle(p == .vacation ? DailyPalette.accent : .secondary).accessibilityLabel(p.rawValue) }
                        }
                        .padding(.horizontal, 16).padding(.vertical, 10)
                        .background(d.key == selected ? DailyPalette.soft : .clear)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(d.key == selected ? .isSelected : [])
                    if d.key != days.last?.key { Divider().padding(.leading, 64) }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: DailySpace.radius, style: .continuous))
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
                    if let i = d?.info { Text(i.label + (i.tpl.isEmpty ? "" : " · шаблон «" + i.tpl + "»")).font(.subheadline).foregroundStyle(.secondary) }
                    if let d { Text("Підйом " + DailyFormat.hm(d.wakeMs) + ", сон " + DailyFormat.hm(d.bedMs)).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary) }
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
                                    RowLabel(title: e.name, symbol: "calendar", note: e.s + "–" + e.e + ((e.rep ?? "none") == "none" ? "" : " · повторюється"))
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

