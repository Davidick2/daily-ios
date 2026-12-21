import SwiftUI

enum CalMode: String, CaseIterable, Identifiable { case day = "День", week = "Тиждень", month = "Місяць"; var id: String { rawValue } }

struct CalendarScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var mode: CalMode = .month
    @State private var selected = DailyFormat.key(Date())
    @State private var anchor = Date()
    @State private var editing: VEvent?
    @State private var showVacation = false

    private var cal: Calendar { var c = Calendar(identifier: .gregorian); c.timeZone = DailyFormat.tz; c.firstWeekday = 2; return c }

    var body: some View {
        NavigationStack {
            let _ = model.tick
            ScrollView {
                VStack(spacing: 12) {
                    Picker("Вигляд", selection: $mode) { ForEach(CalMode.allCases) { Text($0.rawValue).tag($0) } }
                        .pickerStyle(.segmented)
                    switch mode {
                    case .month: MonthGrid(anchor: anchor, selected: $selected)
                    case .week: WeekStrip(anchor: anchor, selected: $selected)
                    case .day: EmptyView()
                    }
                    DayDetail(key: selected, onEdit: { editing = $0 })
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle(mode == .day ? DailyFormat.title(DailyFormat.date(selected)) : DailyFormat.monthYear(anchor))
            .navigationBarTitleDisplayMode(.large)
            .toolbar {
                ToolbarItemGroup(placement: .topBarLeading) {
                    Button { shift(-1) } label: { Image(systemName: "chevron.left") }
                    Button { shift(1) } label: { Image(systemName: "chevron.right") }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("Сьогодні") { anchor = Date(); selected = DailyFormat.key(Date()) }
                    Menu {
                        Button("Нова подія", systemImage: "plus") {
                            editing = VEvent(id: "", name: "", date: selected, s: "18:00", e: "19:00", place: "", note: "", rep: "none", until: nil, skip: [])
                        }
                        Button("Канікули або вихідні", systemImage: "sun.max") { showVacation = true }
                    } label: { Image(systemName: "plus") }
                }
            }
            .sheet(item: $editing) { e in EventEditor(event: e) }
            .sheet(isPresented: $showVacation) { VacationEditor(from: selected) }
            .onChange(of: model.calendarKey) { _, k in if let k { selected = k; anchor = DailyFormat.date(k); mode = .day; model.calendarKey = nil } }
        }
    }

    private func shift(_ n: Int) {
        switch mode {
        case .month: anchor = cal.date(byAdding: .month, value: n, to: anchor) ?? anchor
        case .week: anchor = cal.date(byAdding: .day, value: 7 * n, to: anchor) ?? anchor; selected = DailyFormat.key(cal.date(byAdding: .day, value: 7 * n, to: DailyFormat.date(selected)) ?? anchor)
        case .day:
            let d = cal.date(byAdding: .day, value: n, to: DailyFormat.date(selected)) ?? Date()
            selected = DailyFormat.key(d); anchor = d
        }
    }
}

/// Позначки дня: коледж, іспанська, тренування, свято, екзамен, власна подія.
struct DayMarks {
    let d: VMonthDay
    var symbols: [String] {
        var s: [String] = []
        if !d.college.isEmpty { s.append("graduationcap") }
        if !d.work.isEmpty { s.append("briefcase") }
        if !d.spanish.isEmpty { s.append("character.book.closed") }
        if !d.gym.isEmpty { s.append("dumbbell") }
        if !d.events.isEmpty { s.append("exclamationmark") }
        if !d.own.isEmpty { s.append("circle.fill") }
        return s
    }
}

struct MonthGrid: View {
    @EnvironmentObject var model: AppModel
    let anchor: Date
    @Binding var selected: String

    var body: some View {
        var c = Calendar(identifier: .gregorian); c.timeZone = DailyFormat.tz
        let y = c.component(.year, from: anchor), m = c.component(.month, from: anchor)
        let days = model.engine.month(year: y, month0: m - 1)
        let lead = days.first.map { ($0.info.dow + 6) % 7 } ?? 0
        let today = model.todayKey
        return Card(padding: 12) {
            VStack(spacing: 6) {
                HStack { ForEach(["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Нд"], id: \.self) { Text($0).font(.caption2.weight(.semibold)).foregroundStyle(.secondary).frame(maxWidth: .infinity) } }
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 2), count: 7), spacing: 4) {
                    ForEach(0..<lead, id: \.self) { _ in Color.clear.frame(height: 50) }
                    ForEach(days) { d in
                        let day = Int(d.key.suffix(2)) ?? 0
                        let sel = d.key == selected, isToday = d.key == today, off = d.info.offDay || d.info.weekend
                        Button { withAnimation(.snappy) { selected = d.key } } label: {
                            VStack(spacing: 3) {
                                Text("\(day)").font(.callout.weight(isToday || sel ? .bold : .regular).monospacedDigit())
                                    .foregroundStyle(sel ? DailyPalette.onAccent : off ? .secondary : .primary)
                                    .frame(width: 32, height: 32)
                                    .background(Circle().fill(sel ? DailyPalette.accent : .clear))
                                    .overlay(Circle().stroke(DailyPalette.accent, lineWidth: isToday && !sel ? 1.5 : 0))
                                HStack(spacing: 2) {
                                    ForEach(DayMarks(d: d).symbols.prefix(3), id: \.self) { _ in Circle().fill(DailyPalette.accent).frame(width: 4, height: 4) }
                                    if let h = d.hist, h.t > 0 { Capsule().fill(Color.primary).frame(width: CGFloat(max(2, h.pct / 10)), height: 2) }
                                }
                                .frame(height: 5)
                            }
                            .frame(maxWidth: .infinity, minHeight: 50)
                        }
                        .buttonStyle(.plain)
                        .accessibilityLabel(d.key + ", " + d.info.label)
                    }
                }
            }
        }
    }
}

struct WeekStrip: View {
    @EnvironmentObject var model: AppModel
    let anchor: Date
    @Binding var selected: String

    var body: some View {
        var c = Calendar(identifier: .gregorian); c.timeZone = DailyFormat.tz; c.firstWeekday = 2
        let start = c.dateInterval(of: .weekOfYear, for: anchor)?.start ?? anchor
        let keys = (0..<7).map { DailyFormat.key(c.date(byAdding: .day, value: $0, to: start) ?? start) }
        return VStack(spacing: 8) {
            ForEach(keys, id: \.self) { k in
                let d = model.engine.day(k)
                Button { withAnimation(.snappy) { selected = k } } label: {
                    HStack(spacing: 12) {
                        VStack(spacing: 0) {
                            Text(DailyFormat.date(k).formatted(.dateTime.weekday(.abbreviated).locale(DailyFormat.uk))).font(.caption2).foregroundStyle(.secondary)
                            Text(String(k.suffix(2))).font(.title3.weight(.semibold).monospacedDigit())
                        }
                        .frame(width: 40)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(d?.info.label ?? "").font(.subheadline.weight(.medium))
                            Text(summary(d)).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                        }
                        Spacer()
                        if let p = d?.progress, k <= model.todayKey, p.done + p.missed > 0 { Text("\(p.pct)%").font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
                    }
                    .padding(12)
                    .background(RoundedRectangle(cornerRadius: 16, style: .continuous).fill(k == selected ? DailyPalette.accent.opacity(0.12) : Color(.systemBackground)))
                }
                .buttonStyle(.plain)
            }
        }
    }

    private func summary(_ d: VDay?) -> String {
        guard let d else { return "" }
        var summary = ["Підйом " + DailyFormat.hm(d.wakeMs)]
        let lessons = d.visible.filter { $0.cat == "college" && !$0.brk && $0.lesson >= 0 }
        if let first = lessons.first, let last = lessons.last { summary.append("Коледж " + DailyFormat.hmMin(Int(first.s)) + "–" + DailyFormat.hmMin(Int(last.e))) }
        if let w = d.visible.first(where: { $0.id == "work" }) { summary.append(w.title + " " + DailyFormat.hmMin(Int(w.s)) + "–" + DailyFormat.hmMin(Int(w.e))) }
        if !d.asks.isEmpty { summary.append("Уточнити") }
        summary += d.visible.filter { ["gym", "spanish", "mealprep"].contains($0.id) || $0.cat == "custom" }.map { DailyFormat.hmMin(Int($0.s)) + " " + $0.title }
        return summary.joined(separator: " · ")
    }
}

/// Розклад вибраного дня + власні події з редагуванням.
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
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(DailyFormat.title(DailyFormat.date(key))).font(.headline)
                    Text((d?.info.label ?? "") + ((d?.info.offName ?? "").isEmpty ? "" : " · " + (d?.info.offName ?? ""))).font(.subheadline).foregroundStyle(.secondary)
                }
                Spacer()
                if let p = d?.progress, p.done + p.missed > 0 { Pill(text: "\(p.pct)%", symbol: "checkmark") }
                Button("Змінити день") { editing = IdString(id: key) }.font(.subheadline).buttonStyle(.bordered)
            }
            ForEach(d?.asks ?? []) { a in AskCard(a: a, showDate: false).id(a.key + a.id) }
            ForEach(d?.warn ?? [], id: \.self) { Label($0, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.secondary) }
            if let m, !m.events.isEmpty {
                ForEach(m.events, id: \.self) { e in Label(e, systemImage: "exclamationmark.circle").font(.subheadline.weight(.medium)) }
            }
            if !own.isEmpty {
                Card(padding: 0) {
                    VStack(spacing: 0) {
                        ForEach(own) { e in
                            Button { onEdit(e) } label: {
                                HStack {
                                    Image(systemName: "calendar").foregroundStyle(.secondary)
                                    VStack(alignment: .leading) {
                                        Text(e.name).font(.subheadline.weight(.medium))
                                        Text(e.s + "–" + e.e + ((e.rep ?? "none") == "none" ? "" : " · повторюється")).font(.caption).foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary)
                                }
                                .padding(12)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            if let d {
                DayTimeline(day: d, now: Date(), currentId: key == model.todayKey ? model.engine.view()?.id : nil, onOpen: { selectedBlock = $0 })
            }
        }
        .sheet(item: $editing) { DayEditor(key: $0.id) }
        .sheet(item: $selectedBlock) { BlockSheet(block: $0, key: key).presentationDetents([.medium, .large]) }
    }
}

struct EventEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State var event: VEvent
    @State private var date = Date()
    @State private var hasUntil = false
    @State private var until = Date()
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

/// Режим канікул: діапазон днів без коледжу (розклад вихідного дня).
struct VacationEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var from: Date
    @State private var to: Date
    @State private var name = "Канікули"

    init(from key: String) {
        _from = State(initialValue: DailyFormat.date(key))
        _to = State(initialValue: DailyFormat.date(key))
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Назва", text: $name)
                    DatePicker("З", selection: $from, displayedComponents: .date)
                    DatePicker("По", selection: $to, in: from..., displayedComponents: .date)
                }
                Section {
                    Text("Ці дні йдуть за розкладом вихідного: без коледжу й дороги, підйом і сон як у вихідний. Іспанська та тренування лишаються, якщо їх не вимкнено в Налаштуваннях.")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Section {
                    Button("Прибрати ці дні з канікул", role: .destructive) {
                        model.engine.setOff(from: DailyFormat.key(from), to: DailyFormat.key(to), name: name, remove: true)
                        model.changed("Канікули прибрано"); dismiss()
                    }
                }
            }
            .navigationTitle("Канікули").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Додати") {
                        let r = model.engine.setOff(from: DailyFormat.key(from), to: DailyFormat.key(to), name: name)
                        if r?.ok == false { model.show(r?.err ?? "Не збережено") } else { model.changed("Канікули додано"); dismiss() }
                    }
                }
            }
        }
    }
}
