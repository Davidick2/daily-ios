import SwiftUI

// MARK: - Зміна одного дня

extension AppModel {
    /// Правка лише однієї дати: шаблон тижня й період не змінюються.
    func setDay(_ key: String, _ field: String, _ value: Any, _ message: String? = nil) {
        finish(engine.setDay(key, field, value), message)
    }
    func flag(_ key: String, _ flag: String, _ on: Bool) {
        setDay(key, "flag", ["f": flag, "on": on] as [String: Any])
    }
    func answer(_ a: VAsk, _ choice: String, _ s: String = "", _ e: String = "") {
        finish(engine.answer(a, choice, s, e))
    }
}

/// Початок зсувається разом із кінцем, щоб тривалість лишалася тією самою.
private func movedStart(_ pair: [String], _ start: String) -> [String] {
    guard pair.count >= 2 else { return pair }
    let length = max(5, DailyFormat.minutes(pair[1]) - DailyFormat.minutes(pair[0]))
    let end = min(1439, DailyFormat.minutes(start) + length)
    return [start, DailyFormat.hmMin(end)]
}

struct PairPickers: View {
    let pair: [String]
    let set: ([String]) -> Void
    var body: some View {
        if pair.count >= 2 {
            DatePicker("Початок", selection: timeBinding({ pair[0] }, { set(movedStart(pair, $0)) }), displayedComponents: .hourAndMinute)
            DatePicker("Кінець", selection: timeBinding({ pair[1] }, { set([pair[0], $0]) }), displayedComponents: .hourAndMinute)
        }
    }
}

// MARK: - Питання, на які потрібна відповідь

struct AskCard: View {
    @EnvironmentObject var model: AppModel
    let a: VAsk
    var showDate = true
    @State private var custom = false
    @State private var pair: [String] = []

    var body: some View {
        let work = a.id == "work"
        VStack(alignment: .leading, spacing: 10) {
            Label(showDate ? "Уточнити · " + DailyFormat.dayMonth(DailyFormat.date(a.key)) : "Уточнити", systemImage: "questionmark.circle")
                .font(.subheadline.weight(.semibold)).foregroundStyle(DailyPalette.accent)
            Text(a.s.isEmpty || a.title.contains(a.s) ? a.title : "\(a.title), \(a.s)–\(a.e)").font(.headline)
            Text(a.text).font(.subheadline).foregroundStyle(DailyPalette.quiet).fixedSize(horizontal: false, vertical: true)
            if custom {
                PairPickers(pair: pair) { pair = $0 }
                Button { model.answer(a, "time", pair[0], pair[1]); custom = false } label: { Text("Зберегти для цього дня").frame(maxWidth: .infinity) }.buttonStyle(DailyPrimaryButtonStyle())
            } else {
                Button { if a.kind == "time" { model.answer(a, "time", a.s, a.e) } else { model.answer(a, "ok") } } label: {
                    Text(a.kind == "time" ? a.s + "–" + a.e : work ? "Зміна є" : "Підтвердити").frame(maxWidth: .infinity)
                }
                .buttonStyle(DailyPrimaryButtonStyle())
                HStack(spacing: 8) {
                    Button { pair = [a.s, a.e]; custom = true } label: { Text("Змінити час").frame(maxWidth: .infinity) }
                    Button { model.answer(a, "skip") } label: { Text(work ? "Вихідний" : "Пропустити").frame(maxWidth: .infinity) }
                }
                .buttonStyle(DailySecondaryButtonStyle())
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DailyPalette.surface, in: RoundedRectangle(cornerRadius: DailySpace.radius, style: .continuous))
    }
}

// MARK: - Редактор дня

struct DayEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let key: String

    var body: some View {
        let _ = model.tick
        NavigationStack {
            Form {
                if let d = model.engine.day(key) {
                    content(d)
                }
            }
            .navigationTitle(DailyFormat.title(DailyFormat.date(key))).navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
        }
    }

    @ViewBuilder private func content(_ d: VDay) -> some View {
        let e = d.edit
        Section {
            LabeledContent("Режим дня", value: d.info.label)
            if !d.info.tpl.isEmpty { LabeledContent("Шаблон", value: d.info.tpl) }
        } footer: { Text("Зміни діють лише на цю дату. Інші дні лишаються без змін.") }
        ForEach(d.asks) { a in
            Section { AskCard(a: a, showDate: false).listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }
        }
        ForEach(e.diffs) { x in
            Section { DiffCard(key: key, diff: x).listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }
        }
        Section("Підйом і сон") {
            DatePicker("Підйом", selection: timeBinding({ e.wake }, { model.setDay(key, "wake", $0) }), displayedComponents: .hourAndMinute)
            DatePicker("Сон", selection: timeBinding({ e.bed }, { over("bed", $0) }), displayedComponents: .hourAndMinute)
            if !e.leave.isEmpty {
                DatePicker("Вихід із дому", selection: timeBinding({ e.leave }, { over("leave", $0) }), displayedComponents: .hourAndMinute)
            }
            NavigationLink("Чому такі години") { SleepScreen(start: key) }
        }
        WorkDaySection(key: key, d: d)
        SessionDaySection(key: key, id: "spanish", flag: "noSpanish", title: "Іспанська", pair: e.spanish, off: d.info.flags.contains("noSpanish"), fallback: ["18:00", "19:00"])
        SessionDaySection(key: key, id: "gym", flag: "noGym", title: "Тренування", pair: e.gym, off: d.info.flags.contains("noGym"), fallback: ["17:00", "19:00"])
        if d.info.college || d.info.flags.contains("noCollege") {
            Section("Коледж") {
                Toggle("Іду в коледж", isOn: Binding(get: { !d.info.flags.contains("noCollege") }, set: { model.flag(key, "noCollege", !$0) }))
            }
        }
        if !e.changed.isEmpty {
            Section {
                Button("Повернути звичайний план дня", role: .destructive) { model.setDay(key, "plan", NSNull(), "План дня повернуто") }
            } footer: { Text("Відмітки «Виконано» лишаються.") }
        }
    }

    private func over(_ field: String, _ value: Any) { model.setDay(key, "over", [field: value]) }
}

private struct SessionDaySection: View {
    @EnvironmentObject var model: AppModel
    let key: String
    let id: String
    let flag: String
    let title: String
    let pair: [String]
    let off: Bool
    let fallback: [String]

    var body: some View {
        Section(title) {
            Toggle(title + " цього дня", isOn: Binding(get: { !pair.isEmpty }, set: { on in
                if on {
                    if off { model.flag(key, flag, false) } else { model.setDay(key, "over", [id: fallback]) }
                } else { model.flag(key, flag, true) }
            }))
            PairPickers(pair: pair) { model.setDay(key, "over", [id: $0]) }
        }
    }
}

private struct WorkDaySection: View {
    @EnvironmentObject var model: AppModel
    let key: String
    let d: VDay

    var body: some View {
        let e = d.edit, off = d.info.flags.contains("noWork")
        if !e.work.isEmpty || e.planned || off {
            Section {
                Toggle(e.extra ? "Відпрацювання" : "Практика цього дня", isOn: Binding(get: { !e.work.isEmpty }, set: { on in
                    if e.extra && !on { model.setDay(key, "over", ["work": NSNull()]) } else { model.flag(key, "noWork", !on) }
                }))
                if !e.work.isEmpty {
                    PairPickers(pair: e.work) { model.setDay(key, "over", ["work": $0]) }
                    breakRow("Час перекусу", "snack1", e.breakSnack, "11:00")
                    breakRow("Час обіду", "lunch", e.breakLunch, "13:30")
                    DatePicker("Удома", selection: timeBinding({ e.home }, { model.setDay(key, "home", $0) }), displayedComponents: .hourAndMinute)
                }
            } header: { Text("Практика за планом") } footer: { Text("Перерви без часу лишаються в чеклісті зміни й не віднімаються від годин.") }
            if !e.work.isEmpty {
                Section {
                    Toggle("Зміну відпрацьовано", isOn: Binding(get: { e.done }, set: { on in
                        model.setDay(key, "fact", on ? (["s": e.factS, "e": e.factE] as Any) : (NSNull() as Any))
                    }))
                    if e.done { PairPickers(pair: [e.factS, e.factE]) { model.setDay(key, "fact", ["s": $0[0], "e": $0[1]]) } }
                } header: { Text("Фактичний час") } footer: { Text("Години рахуються лише після цієї відмітки або кнопки «Закінчив практику».") }
            }
        } else if let w = model.engine.work() {
            Section {
                Button("Додати відпрацювання практики") {
                    let base = "periods." + w.id
                    model.setDay(key, "over", ["work": [model.engine.string(base + ".start"), model.engine.string(base + ".end")]], "Відпрацювання додано")
                }
            } footer: { Text("Рахується окремо від плану.") }
        }
    }

    @ViewBuilder private func breakRow(_ title: String, _ slot: String, _ value: String, _ start: String) -> some View {
        Toggle(title, isOn: Binding(get: { !value.isEmpty }, set: { save(slot, $0 ? start : "") }))
        if !value.isEmpty {
            DatePicker("Початок", selection: timeBinding({ value }, { save(slot, $0) }), displayedComponents: .hourAndMinute)
        }
    }

    private func save(_ slot: String, _ value: String) {
        var breaks = ["snack1": d.edit.breakSnack, "lunch": d.edit.breakLunch]
        breaks[slot] = value
        model.setDay(key, "over", ["breaks": breaks])
    }
}

// MARK: - Практика: план, факт і параметри періоду

struct WorkSummaryCard: View {
    let w: VWork
    var body: some View {
        NavigationLink { WorkView(id: w.id) } label: {
            Card {
                HStack(spacing: 14) {
                    ProgressRing(value: w.planMin > 0 ? Double(w.actMin) / Double(w.planMin) : 0, line: 6).frame(width: 44, height: 44)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(w.over ? "Підсумок практики" : "Практика · " + w.name).font(.subheadline.weight(.semibold)).multilineTextAlignment(.leading)
                        Text("Відпрацьовано " + DailyFormat.dur(w.actMin) + " із " + DailyFormat.dur(w.planMin)).font(.footnote.monospacedDigit()).foregroundStyle(DailyPalette.quiet)
                        Text("Змін: \(w.done) із \(w.planned)" + (w.unmarked > 0 ? " · без відмітки \(w.unmarked)" : "")).font(.caption).foregroundStyle(DailyPalette.quiet)
                    }
                    Spacer()
                    Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                }
            }
        }
        .buttonStyle(.plain)
    }
}

struct WorkView: View {
    @EnvironmentObject var model: AppModel
    var id: String? = nil
    @State private var day: IdString?

    var body: some View {
        let _ = model.tick
        List {
            if let w = model.engine.work(id) { WorkContent(w: w, open: { day = IdString(id: $0) }) }
            else { Text("Періодів практики немає").foregroundStyle(DailyPalette.quiet) }
        }
        .navigationTitle("Практика").navigationBarTitleDisplayMode(.inline)
        .sheet(item: $day) { DayEditor(key: $0.id) }
    }
}

private struct WorkContent: View {
    let w: VWork
    let open: (String) -> Void

    var body: some View {
        Section {
            Text(w.official.isEmpty ? w.name : w.official).font(.headline)
            if !w.place.isEmpty { LabeledContent("Місце", value: w.place) }
            if !w.via.isEmpty { LabeledContent("Через", value: w.via) }
        }
        Section {
            ForEach(w.months) { m in LabeledContent(m.name, value: DailyFormat.shifts(m.n) + " · " + DailyFormat.dur(m.min)) }
            LabeledContent("Усього за планом", value: DailyFormat.shifts(w.planned) + " · " + DailyFormat.dur(w.planMin))
        } header: { Text("План") }
        Section {
            LabeledContent("Відпрацьовано", value: DailyFormat.shifts(w.done) + " · " + DailyFormat.dur(w.actMin))
            if w.extraMin > 0 { LabeledContent("З них відпрацювання", value: DailyFormat.dur(w.extraMin)) }
            if w.off > 0 { LabeledContent("Скасовано", value: "\(w.off)") }
            if w.unmarked > 0 { LabeledContent("Без відмітки", value: "\(w.unmarked)") }
        } header: { Text("Факт") } footer: { Text("Незавершені й пропущені зміни не зараховуються.") }
        WorkSettings(w: w)
        Section("Зміни") {
            ForEach(w.rows) { r in
                Button { open(r.key) } label: { WorkRow(r: r) }.buttonStyle(.plain)
            }
        }
    }
}

private struct WorkRow: View {
    let r: VWorkRow
    var body: some View {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(DailyFormat.title(DailyFormat.date(r.key))).font(.subheadline)
                Text(note).font(.caption).foregroundStyle(DailyPalette.quiet)
            }
            Spacer()
            if r.act > 0 { Text(DailyFormat.dur(r.act)).font(.subheadline.monospacedDigit()) }
            Image(systemName: icon).foregroundStyle(r.st == "done" ? DailyPalette.accent : DailyPalette.quiet)
        }
        .contentShape(Rectangle())
    }
    private var note: String {
        let names: [String: String] = ["done": "Відпрацьовано \(r.s)–\(r.e)", "off": "Без практики", "ask": "Уточнити зміну", "unmarked": "Не відмічено", "planned": "За планом \(r.s)–\(r.e)"]
        return (r.extra ? "Відпрацювання · " : "") + (names[r.st] ?? "")
    }
    private var icon: String {
        switch r.st { case "done": return "checkmark.circle.fill"; case "off": return "minus.circle"; case "ask": return "questionmark.circle"; case "unmarked": return "exclamationmark.circle"; default: return "circle" }
    }
}

/// Параметри всього періоду. Вихід і підйом перераховуються самі.
private struct WorkSettings: View {
    @EnvironmentObject var model: AppModel
    let w: VWork
    private var base: String { "periods." + w.id }

    var body: some View {
        let e = model.engine, start = e.string(base + ".start"), end = e.string(base + ".end")
        Section {
            dayPicker("Перша зміна", w.from) { setDates(from: $0, to: max($0, w.to), back: w.back) }
            dayPicker("Остання зміна", w.to) { setDates(from: min(w.from, $0), to: $0, back: next(w.to) == w.back || w.back <= $0 ? next($0) : w.back) }
            dayPicker("Повернення до коледжу", w.back.isEmpty ? next(w.to) : w.back) { setDates(from: w.from, to: w.to, back: max(next(w.to), $0)) }
            PairPickers(pair: [start, end]) { set([ "start": $0[0], "end": $0[1] ]) }
        } header: { Text("Увесь період") } footer: { Text("Дні, які ти змінив окремо, зберігають свої правки.") }
        Section {
            minutes("Дорога туди", "walkTo", 5...90)
            minutes("Дорога назад", "walkBack", 5...90)
            minutes("Запас до зміни", "spare", 0...40)
            minutes("Ранкова рутина", "routine", 15...60)
            minutes("Сніданок", "breakfast", 5...40)
        } header: { Text("Час і дорога") } footer: { Text("Якщо змінити ці значення, Daily перерахує час виходу й підйому.") }
        Section("Перерви") {
            breakRow("Час перекусу", "snack1", "11:00")
            breakRow("Час обіду", "lunch", "13:30")
        }
        gymSection
        if e.value(base + ".diary") != nil {
            Section {
                Toggle("Щоденник практики", isOn: Binding(get: { !e.bool(base + ".diary.off") }, set: { model.set(base + ".diary.off", !$0) }))
            } footer: { Text("Лише нагадування. Daily нікуди не входить і нічого не надсилає.") }
        }
    }

    @ViewBuilder private var gymSection: some View {
        let gym = model.engine.value(base + ".gym") as? [String: [String]] ?? [:]
        if !gym.isEmpty {
            Section {
                ForEach(gym.keys.sorted(), id: \.self) { k in
                    Text(weekdayNames[(Int(k) ?? 0) % 7]).font(.subheadline.weight(.semibold))
                    PairPickers(pair: gym[k] ?? []) { model.set(base + ".gym." + k, $0) }
                }
            } header: { Text("Тренування в дні практики") } footer: { Text("Звичайний час тренувань у шаблоні не змінюється.") }
        }
    }

    private func dayPicker(_ title: String, _ key: String, _ save: @escaping (String) -> Void) -> some View {
        DatePicker(title, selection: Binding(get: { DailyFormat.date(key) }, set: { save(DailyFormat.key($0)) }), displayedComponents: .date)
    }
    private func minutes(_ title: String, _ field: String, _ range: ClosedRange<Int>) -> some View {
        let value = model.engine.int(base + "." + field)
        return Stepper("\(title): \(value) хв", value: Binding(get: { value }, set: { model.set(base + "." + field, $0) }), in: range, step: 5)
    }
    @ViewBuilder private func breakRow(_ title: String, _ slot: String, _ start: String) -> some View {
        let path = base + ".breaks." + slot, value = model.engine.string(path)
        Toggle(title, isOn: Binding(get: { !value.isEmpty }, set: { model.set(path, $0 ? start : "") }))
        if !value.isEmpty {
            DatePicker("Початок", selection: timeBinding({ value }, { model.set(path, $0) }), displayedComponents: .hourAndMinute)
        }
    }
    private func next(_ key: String) -> String {
        DailyFormat.key(DailyFormat.calendar.date(byAdding: .day, value: 1, to: DailyFormat.date(key)) ?? DailyFormat.date(key))
    }
    private func setDates(from: String, to: String, back: String) { set(["from": from, "to": to, "back": back]) }
    /// Кілька полів періоду одним збереженням, щоб проміжний стан не відхилила перевірка.
    private func set(_ fields: [String: String]) {
        var p = model.engine.value(base) as? [String: Any] ?? [:]
        for (k, v) in fields { p[k] = v }
        model.set(base, p)
    }
}

/// Виправлений вручну час виходу до коледжу за днями тижня.
struct LeaveFixEditor: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let _ = model.tick
        let fix = model.engine.value("transport.leaveFix") as? [String: String] ?? [:]
        Form {
            Section {
                ForEach([1, 2, 3, 4, 5], id: \.self) { d in
                    let k = String(d), value = fix[k]
                    Toggle(weekdayNames[d], isOn: Binding(get: { value != nil }, set: { on in
                        model.set("transport.leaveFix." + k, on ? ("06:45" as Any) : (NSNull() as Any))
                    }))
                    if let value {
                        DatePicker("Вихід", selection: timeBinding({ value }, { model.set("transport.leaveFix." + k, $0) }), displayedComponents: .hourAndMinute)
                    }
                }
            } footer: { Text("Використай, якщо розклад автобусів застарів. Для однієї дати час виходу змінюється в Календарі.") }
        }
        .navigationTitle("Вихід до коледжу").navigationBarTitleDisplayMode(.inline)
    }
}

/// Закупи й заготовки: спершу найближчі дати, якщо діє шаблон канікул, далі звичайний тиждень.
struct ChoresEditor: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let _ = model.tick
        let mode = model.engine.mode(), own = mode?.kind == "vacation" && model.engine.rangePlan(mode?.from ?? "") != nil
        Form {
            if own, let mode { ActiveSessions(kind: "chores", mode: mode) }
            chore("Закупи", "chores.shopping", own)
            chore("Заготовки", "chores.mealprep", own)
        }
        .navigationTitle("Закупи й заготовки").navigationBarTitleDisplayMode(.inline)
    }
    @ViewBuilder private func chore(_ title: String, _ base: String, _ own: Bool) -> some View {
        if model.engine.value(base) != nil {
            Section(own ? title + " · звичайний тиждень" : title) {
                Picker("День", selection: Binding(get: { model.engine.int(base + ".day") }, set: { model.set(base + ".day", $0) })) {
                    ForEach([1, 2, 3, 4, 5, 6, 0], id: \.self) { Text(weekdayNames[$0]).tag($0) }
                }
                PairPickers(pair: [model.engine.string(base + ".start"), model.engine.string(base + ".end")]) { save(base, $0) }
            }
        }
    }
    private func save(_ base: String, _ pair: [String]) {
        var c = model.engine.value(base) as? [String: Any] ?? [:]
        c["start"] = pair[0]; c["end"] = pair[1]
        model.set(base, c)
    }
}
