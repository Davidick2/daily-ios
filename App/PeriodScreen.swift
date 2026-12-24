import SwiftUI

/// Один період канікул: дати, сон, дні й години занять, закупи та заготовки. Зміна діє від сьогодні й до кінця періоду,
/// а минулі дні й дати, змінені окремо, лишаються як були.
struct PeriodScreen: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    @State private var from: String
    @State private var editing: VRange?
    @State private var removed = false
    @State private var day: IdString?

    init(from: String) { _from = State(initialValue: from) }

    var body: some View {
        let _ = model.tick
        let range = model.engine.ranges().first { $0.from == from && $0.kind == "vacation" }
        Form {
            if let range {
                head(range)
                if let p = model.engine.rangePlan(from) { hours(p) }
                else { Section { Text("Період без шаблону: дні йдуть за розкладом вихідного. Щоб задати години сну й занять, вибери шаблон.").foregroundStyle(DailyPalette.quiet) } }
            } else { EmptyNote(symbol: "sun.max", text: "Цього періоду вже немає.").listRowBackground(Color.clear) }
        }
        .navigationTitle(range?.name ?? "Період").navigationBarTitleDisplayMode(.inline)
        .sheet(item: $editing, onDismiss: { if removed { dismiss() } }) { r in
            RangeEditor(range: r, start: r.from) { first in if let first { from = first } else { removed = true } }
        }
        .sheet(item: $day) { DayEditor(key: $0.id) }
    }

    private func head(_ r: VRange) -> some View {
        Section {
            HStack(spacing: 12) {
                IconTile(symbol: "sun.max", tone: .wake, size: 44)
                VStack(alignment: .leading, spacing: 2) {
                    Text(DailyModeText.range(r.from, r.to)).font(.title3.weight(.bold).monospacedDigit())
                    Text(state(r) + (r.tplName.isEmpty ? "" : " · шаблон «" + r.tplName + "»")).font(.subheadline.monospacedDigit()).foregroundStyle(DailyPalette.quiet)
                }
                Spacer(minLength: 0)
            }
            .padding(.vertical, 4)
            .accessibilityElement(children: .combine)
            Button("Змінити дати, назву або шаблон") { editing = r }
        }
    }
    private func state(_ r: VRange) -> String {
        let count = { (a: String, b: String) in (DailyFormat.calendar.dateComponents([.day], from: DailyFormat.date(a), to: DailyFormat.date(b)).day ?? 0) + 1 }
        let today = model.todayKey
        return today < r.from ? "Ще не почався" : today > r.to ? "Минув" : "День \(count(r.from, today)) із \(count(r.from, r.to))"
    }

    @ViewBuilder private func hours(_ p: VRangePlan) -> some View {
        if p.past {
            Section { Text("Період минув, його години вже не змінюються.").foregroundStyle(DailyPalette.quiet) }
        } else {
            if !p.warn.isEmpty { Section { ForEach(p.warn, id: \.self) { Label($0, systemImage: "exclamationmark.triangle").font(.subheadline) } } }
            Section {
                NavigationLink { SleepScreen(start: max(model.todayKey, p.from), scope: "range") } label: {
                    RowLabel(title: "Підйом і сон", symbol: "alarm", note: "Підйом \(p.wake), сон \(p.bed)" + (p.sleepChanged ? " · змінено" : ""), tone: .sleep)
                }
            } footer: { Text(p.from <= model.todayKey ? "Зміни на цьому екрані діють від сьогодні до кінця періоду. Минулі дні лишаються як були." : "Зміни на цьому екрані діють на всі дні періоду.") }
            SlotSection(from: p.from, what: "gym", title: "Тренування", none: "Тренувань цього періоду немає.", tone: .gym, slots: p.gym)
            SlotSection(from: p.from, what: "spanish", title: "Іспанська", none: "Уроків цього періоду немає.", tone: .study, slots: p.spanish)
            ForEach(p.chores) { ChoreSection(from: p.from, chore: $0, week: p.gym) }
            own(p)
        }
    }

    /// Дати з власними годинами або скасуваннями: від змін періоду вони не залежать.
    @ViewBuilder private func own(_ p: VRangePlan) -> some View {
        let names = ["gym": "тренування", "spanish": "іспанська", "shopping": "закупи", "mealprep": "заготовки", "sleep": "підйом або сон"]
        let keys = Array(Set(p.own.map(\.key))).sorted()
        if !keys.isEmpty {
            Section {
                ForEach(keys, id: \.self) { k in
                    Button { day = IdString(id: k) } label: {
                        ValueRow(title: DailyFormat.title(DailyFormat.date(k)), value: p.own.filter { $0.key == k }.compactMap { names[$0.what] }.joined(separator: ", ")).contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } header: { Text("Змінено окремо") } footer: { Text("Ці дати мають власні години або скасування. Дотик відкриває дату.") }
        }
    }
}

extension AppModel {
    /// Зміна годин усього періоду. Якщо сьогоднішня справа вже почалася, рушій пояснює, з якого дня діє зміна.
    func finishRange(_ r: VResult?, _ message: String = "Змінено на весь період") {
        let note = r?.msg ?? ""
        finish(r, note.isEmpty ? message : note)
    }
}

/// Дні тижня та години одного заняття на весь період.
private struct SlotSection: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dynamicTypeSize) private var type
    let from: String
    let what: String
    let title: String
    let none: String
    let tone: DailyTone
    let slots: [VSlot]
    @State private var split = false

    var body: some View {
        let on = slots.filter(\.on), same = Set(on.map { $0.s + $0.e }).count < 2
        Section(title) {
            if type.isAccessibilitySize {
                ForEach(slots) { x in
                    Toggle(x.day, isOn: Binding(get: { x.on }, set: { turn(x, $0) })).accessibilityIdentifier("period.\(what).\(x.dow)")
                }
            } else {
                HStack(spacing: 5) { ForEach(slots) { chip($0) } }.padding(.vertical, 4)
            }
            if on.isEmpty {
                Text(none).foregroundStyle(DailyPalette.quiet)
            } else if same && !split {
                PairPickers(pair: [on[0].s, on[0].e]) { save(on, $0) }
                if what == "gym" { ForEach(on) { name($0) } }
                if on.count > 1 { Button("Різний час за днями") { split = true } }
            } else {
                ForEach(on) { x in
                    if what == "gym" { name(x) } else { Text(x.day).fontWeight(.semibold) }
                    PairPickers(pair: [x.s, x.e]) { save([x], $0) }
                }
                Button(same ? "Один час для всіх днів" : "Поставити всім \(on[0].s)–\(on[0].e)") {
                    if !same { save(on, [on[0].s, on[0].e]) }
                    split = false
                }
            }
            if slots.contains(where: \.changed) {
                Button("Повернути як у шаблоні", systemImage: "arrow.uturn.backward") { model.finishRange(model.engine.resetRange(from, what), "Повернуто як у шаблоні") }
                    .accessibilityIdentifier("period.\(what).reset")
            }
        }
    }

    private func chip(_ x: VSlot) -> some View {
        Button { turn(x, !x.on) } label: {
            Text(["Нд", "Пн", "Вт", "Ср", "Чт", "Пт", "Сб"][x.dow % 7]).font(.subheadline.weight(.semibold))
                .foregroundStyle(x.on ? tone.on : Color.primary)
                .frame(maxWidth: .infinity, minHeight: 44)
                .background(x.on ? tone.color : Color.primary.opacity(0.08), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(x.day)
        .accessibilityValue(x.on ? "Є" : "Немає")
        .accessibilityAddTraits(x.on ? .isSelected : [])
        .accessibilityIdentifier("period.\(what).\(x.dow)")
    }

    private func name(_ x: VSlot) -> some View {
        LabeledContent(x.day) { NameField(name: x.name) { rename(x.dow, $0) } }
    }
    /// Назву могли дописати й одразу вимкнути день: тоді поле зникає, а зберігати вже нічого.
    private func rename(_ dow: Int, _ name: String) {
        let p = model.engine.rangePlan(from), now = (what == "gym" ? p?.gym : p?.spanish) ?? []
        if let x = now.first(where: { $0.dow == dow && $0.on }) { put([x], [x.s, x.e], name) }
    }

    private func turn(_ x: VSlot, _ on: Bool) {
        if on { put([x], [x.s, x.e], x.name) } else { model.finishRange(model.engine.setRange(from, what, [String(x.dow): NSNull()])) }
    }
    private func save(_ list: [VSlot], _ pair: [String]) { put(list, pair, nil) }
    private func put(_ list: [VSlot], _ pair: [String], _ name: String?) {
        var v: [String: Any] = [:]
        for x in list { v[String(x.dow)] = [pair[0], pair[1], name ?? x.name] }
        model.finishRange(model.engine.setRange(from, what, v))
    }
}

/// Закупи або заготовки періоду: чи є, у який день і коли.
private struct ChoreSection: View {
    @EnvironmentObject var model: AppModel
    let from: String
    let chore: VChore
    let week: [VSlot]

    var body: some View {
        let c = chore
        Section(c.title) {
            Toggle(c.title + " цього періоду", isOn: Binding(get: { c.on }, set: { save($0 ? c.day : -1, [c.s, c.e]) })).accessibilityIdentifier("period." + c.id)
            if c.on {
                Picker("День", selection: Binding(get: { c.day }, set: { save($0, [c.s, c.e]) })) {
                    ForEach(week) { Text($0.day).tag($0.dow) }
                    if !week.contains(where: { $0.dow == c.day }) { Text(weekdayNames[c.day % 7]).tag(c.day) }
                }
                PairPickers(pair: [c.s, c.e]) { save(c.day, $0) }
            }
            if c.changed {
                Button("Повернути як у шаблоні", systemImage: "arrow.uturn.backward") { model.finishRange(model.engine.resetRange(from, c.id), "Повернуто як у шаблоні") }
                    .accessibilityIdentifier("period." + c.id + ".reset")
            }
        }
    }
    private func save(_ day: Int, _ pair: [String]) {
        model.finishRange(model.engine.setRange(from, chore.id, day < 0 ? ["day": -1] : ["day": day, "start": pair[0], "end": pair[1]]))
    }
}

/// Назва, яка зберігається один раз, коли поле втрачає фокус, а не після кожної літери.
struct NameField: View {
    let name: String
    var hint = "Назва"
    let save: (String) -> Void
    @State private var text = ""
    @FocusState private var focused: Bool

    var body: some View {
        TextField(hint, text: $text)
            .multilineTextAlignment(.trailing)
            .submitLabel(.done)
            .focused($focused)
            .onSubmit { focused = false }
            .onChange(of: focused) { if !focused { commit() } }
            .onChange(of: name, initial: true) { text = name }
            .onDisappear(perform: commit)
    }
    private func commit() {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if t.isEmpty { text = name } else if t != name { save(t) }
    }
}
