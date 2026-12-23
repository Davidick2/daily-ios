import SwiftUI

/// Підйом і сон вибраної дати: які години діють, чому саме такі й де їх змінити.
struct SleepScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var key: String
    @State private var scope = "date"
    @State private var reset: ResetAsk?
    @Environment(\.dynamicTypeSize) private var type

    struct ResetAsk: Identifiable { let field: String; let title: String; let r: VReset; var id: String { field } }

    init(start: String) { _key = State(initialValue: start) }

    var body: some View {
        let _ = model.tick
        Form {
            Section {
                HStack {
                    Button { key = shiftKey(key, -1) } label: { Image(systemName: "chevron.left").frame(width: 44, height: 44) }.accessibilityLabel("Попередній день")
                    Spacer()
                    DatePicker("Дата", selection: Binding(get: { DailyFormat.date(key) }, set: { key = DailyFormat.key($0) }), displayedComponents: .date).labelsHidden()
                    Spacer()
                    Button { key = shiftKey(key, 1) } label: { Image(systemName: "chevron.right").frame(width: 44, height: 44) }.accessibilityLabel("Наступний день")
                }
                .buttonStyle(.borderless)
            }
            if let s = model.engine.sleep(key) {
                applied(s)
                editor(s)
                evening(s)
                notions(s)
            }
            always
        }
        .navigationTitle("Підйом і сон").navigationBarTitleDisplayMode(.inline)
        .onChange(of: key, initial: true) { if model.engine.sleep(key)?.canRange != true && scope == "range" { scope = "date" } }
        .confirmationDialog("Скинути \(reset?.title ?? "")?", isPresented: Binding(get: { reset != nil }, set: { if !$0 { reset = nil } }), titleVisibility: .visible, presenting: reset) { a in
            Button("Скинути: \(a.r.from) → \(a.r.to)", role: .destructive) {
                let r = model.engine.resetSleep(key, scope, a.field, apply: true)
                if r?.ok == true { model.changed("Повернуто \(r?.to ?? "")") } else { model.show(r?.err ?? "Не скинуто") }
            }
        } message: { a in Text("Зміниться лише \(a.title) для області «\(scopeName)». Було \(a.r.from), стане \(a.r.to). Решта годин залишиться.") }
    }

    private func applied(_ s: VSleep) -> some View {
        Section {
            VStack(alignment: .leading, spacing: 14) {
                if type.isAccessibilitySize {
                    hour("Підйом", s.wake, "sunrise", .wake)
                    hour("Сон", s.bed, "moon", .sleep)
                    hour("Завтра", s.nextWake, "sunrise", .wake)
                } else {
                    HStack(alignment: .top) {
                        hour("Підйом", s.wake, "sunrise", .wake)
                        Spacer()
                        hour("Сон", s.bed, "moon", .sleep)
                        Spacer()
                        hour("Завтра", s.nextWake, "sunrise", .wake)
                    }
                }
                Text("Сон до завтрашнього підйому: " + DailyFormat.dur(s.sleepMin)).font(.subheadline.weight(.medium).monospacedDigit())
            }
            .padding(.vertical, 6)
            reason("Режим", s.mode + (s.tpl.isEmpty ? "" : " · шаблон «" + s.tpl + "»"))
            reason("Чому підйом о " + s.wake, s.wakeWhy)
            reason("Чому сон о " + s.bed, s.bedWhy)
            reason("Чому завтра о " + s.nextWake, s.nextWhy)
        } header: { Text("Діє на " + DailyFormat.dayMonth(DailyFormat.date(s.key))) }
    }

    private func hour(_ title: String, _ value: String, _ symbol: String, _ tone: DailyTone) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            IconTile(symbol: symbol, tone: tone, size: 34)
            Text(title).font(.caption.weight(.semibold)).foregroundStyle(DailyPalette.quiet)
            Text(value).font(.system(.title, design: .rounded).weight(.semibold).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.6)
        }
        .accessibilityElement(children: .combine)
    }
    private func reason(_ title: String, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title).font(.subheadline)
            Text(text).font(.footnote).foregroundStyle(DailyPalette.quiet)
        }
        .accessibilityElement(children: .combine)
    }

    private var scopeName: String { scope == "date" ? "Тільки ця дата" : scope == "range" ? "Цей період" : "Звичайний тиждень" }

    private func editor(_ s: VSleep) -> some View {
        Section {
            Picker("Що змінити", selection: $scope) {
                Text("Тільки цю дату").tag("date")
                if s.canRange { Text(s.tpl.isEmpty ? "Цей період" : "Ці канікули").tag("range") }
                Text("Звичайний тиждень").tag("week")
            }
            time("Підйом", "wake", current(s, "wake"))
            time("Сон", "bed", current(s, "bed"))
            if scope != "range" || !s.tpl.isEmpty {
                HStack {
                    Picker("Вечірня підготовка", selection: Binding(get: { s.lead }, set: { save("lead", $0) })) {
                        ForEach(Array(Set([15, 30, 45, 60, 90, 120, s.lead])).sorted(), id: \.self) { Text(DailyFormat.dur($0)).tag($0) }
                    }
                    resetButton("lead", "тривалість підготовки")
                }
            }
        } header: { Text("Змінити") } footer: { Text(footer(s)) }
    }

    /// Під час канікул звичайний тиждень показує власні години, а не години шаблону.
    private func current(_ s: VSleep, _ field: String) -> String {
        if scope == "week" {
            let v = model.engine.string("week." + field + "." + String(DailyFormat.calendar.component(.weekday, from: DailyFormat.date(key)) - 1))
            if !v.isEmpty { return v }
        }
        return field == "wake" ? s.wake : s.bed
    }

    private func footer(_ s: VSleep) -> String {
        switch scope {
        case "date": return "Лише \(DailyFormat.dayMonth(DailyFormat.date(key))). Інші дні не зміняться."
        case "range": return "Усі дні періоду «\(s.range)», \(DailyModeText.range(s.rangeFrom, s.rangeTo)), крім дат, які ти змінив окремо."
        default: return "Кожен \(s.weekday) поза канікулами й практикою." + (s.canRange ? " На \(DailyFormat.dayMonth(DailyFormat.date(key))) діє період «\(s.range)», тому ця дата не зміниться." : "")
        }
    }

    private func time(_ title: String, _ field: String, _ value: String) -> some View {
        HStack {
            DatePicker(title, selection: timeBinding({ value }, { save(field, $0) }), displayedComponents: .hourAndMinute)
                .accessibilityIdentifier("sleep." + field)
            resetButton(field, field == "wake" ? "підйом" : "сон")
        }
    }

    @ViewBuilder private func resetButton(_ field: String, _ title: String) -> some View {
        let r = model.engine.resetSleep(key, scope, field, apply: false)
        if let r, r.any {
            Button { reset = ResetAsk(field: field, title: title, r: r) } label: { Image(systemName: "arrow.uturn.backward").frame(width: 36, height: 44) }
                .buttonStyle(.borderless).accessibilityLabel("Скинути \(title)")
        }
    }

    private func save(_ field: String, _ value: Any) { model.finish(model.engine.setSleep(key, scope, field, value), scope == "date" ? "Змінено лише цю дату" : "Збережено") }

    private func evening(_ s: VSleep) -> some View {
        Section {
            ForEach(s.steps) { x in
                HStack(alignment: .firstTextBaseline) {
                    Text(x.s + "–" + x.e).font(.subheadline.monospacedDigit()).foregroundStyle(DailyPalette.quiet)
                    Text(x.t)
                    Spacer(minLength: 4)
                    Text("\(x.min) хв").font(.footnote.monospacedDigit()).foregroundStyle(DailyPalette.quiet)
                }
                .accessibilityElement(children: .combine)
            }
            if (s.lead < 30 && scope != "range") || s.short {
                Toggle("Скорочена вечірня рутина", isOn: Binding(get: { s.short }, set: { save("shortEve", $0) }))
            }
        } header: { Text("Вечір з " + s.eve + " до " + s.bed) } footer: {
            Text(s.lead < 30 && !s.short ? "За \(s.lead) хв усі кроки вміщаються дуже щільно. Можна ввімкнути скорочену рутину: засоби догляду залишаться у списку." : "Кроки діляться всередині вибраного часу, година сну не зсувається.")
        }
    }

    private func notions(_ s: VSleep) -> some View {
        Section {
            ValueRow(title: "Запланований підйом", value: s.wake)
            ValueRow(title: "Нагадування про підйом", value: s.remind ? "увімкнено" : "вимкнено", note: s.remind ? "" : "Плановий підйом від цього не змінюється.")
            ValueRow(title: "Фактично встав", value: s.woke.isEmpty ? "не відмічено" : s.woke)
            if !s.recommended.isEmpty { ValueRow(title: "Радимо під транспорт", value: s.recommended, note: "Лише порада" + (s.leave.isEmpty ? "" : ", вихід о " + s.leave) + ". Твій час вона не змінює.") }
            if key == model.todayKey && s.woke.isEmpty {
                Button("Я вже встав") { model.act("done", "wake") }
            }
        } header: { Text("Час, нагадування й факт") } footer: { Text("Daily не ставить і не змінює будильники в Годиннику.") }
    }

    private var always: some View {
        Group {
            Section {
                Stepper("Ранкова рутина: \(model.engine.int("week.routineMin")) хв", value: Binding(get: { model.engine.int("week.routineMin") }, set: { model.set("week.routineMin", $0) }), in: 15...90, step: 5)
            } header: { Text("Навчальні дні") } footer: { Text("Канікули мають власний ранок у шаблоні.") }
            Section("Миття голови") {
                let days = (model.engine.value("week.hairWashDays") as? [NSNumber])?.map { $0.intValue } ?? []
                ForEach([1, 2, 3, 4, 5, 6, 0], id: \.self) { d in
                    Toggle(weekdayNames[d], isOn: Binding(get: { days.contains(d) }, set: { on in
                        var x = Set(days); if on { x.insert(d) } else { x.remove(d) }
                        model.set("week.hairWashDays", x.sorted())
                    }))
                }
            }
        }
    }
}