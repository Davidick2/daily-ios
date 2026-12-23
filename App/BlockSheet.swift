import SwiftUI

/// Подробиці справи: час, чекліст, кроки дороги, дії. Для іншої дати змінюється лише та дата.
struct BlockSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let block: VBlock
    let key: String
    enum Pick: String, Identifiable { case move, finished; var id: String { rawValue } }
    @State private var pick: Pick?
    @State private var time = DailyClock.now
    @State private var editing: IdString?

    var body: some View {
        let _ = model.tick
        let day = model.engine.day(key)
        let b = day?.blocks.first(where: { $0.id == block.id }) ?? block
        let today = key == model.todayKey
        NavigationStack {
            List {
                Section { header(b, today) }
                if b.ask, let a = day?.asks.first(where: { $0.id == b.id }) {
                    Section { AskCard(a: a, showDate: false).listRowInsets(EdgeInsets()).listRowBackground(Color.clear) }
                }
                details(b)
                if !b.gap && !b.pend && !b.ask {
                    Section { if today { todayActions(b, day) } else { dateActions(b) } } footer: {
                        if !today { Text("Зміна діє лише на \(DailyFormat.dayMonth(DailyFormat.date(key))). Сьогоднішній план не змінюється.") }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
            .sheet(item: $pick) { timeSheet($0, b, today) }
            .sheet(item: $editing) { DayEditor(key: $0.id) }
        }
    }

    private func timeLine(_ b: VBlock, _ today: Bool) -> String {
        let day: String = today ? "" : DailyFormat.dayMonth(DailyFormat.date(key)) + ", "
        let from = DailyFormat.hmMin(Int(b.s)), to = DailyFormat.hmMin(Int(min(b.e, 1439))), length = DailyFormat.dur(Int(b.e - b.s))
        return "\(day)\(from)–\(to) · \(length)"
    }

    private func header(_ b: VBlock, _ today: Bool) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                IconTile(symbol: b.symbol, tone: b.tone, size: 40)
                Text(b.label).font(.subheadline.weight(.bold)).foregroundStyle(b.tone.color)
            }
            .padding(.bottom, 4)
            Text(b.title).font(.title2.weight(.bold))
            Text(timeLine(b, today))
                .font(.subheadline.monospacedDigit()).foregroundStyle(DailyPalette.quiet)
            if !b.sub.isEmpty { Text(b.sub).font(.subheadline) }
            if !b.hint.isEmpty { Text(b.hint).font(.footnote).foregroundStyle(DailyPalette.quiet) }
            if b.st != "planned" && !b.gap { StatusText(st: b.st) }
        }
        .padding(.vertical, 4)
    }

    @ViewBuilder private func details(_ b: VBlock) -> some View {
        if !b.steps.isEmpty {
            Section("Маршрут") {
                ForEach(Array(b.steps.enumerated()), id: \.offset) { _, s in LegRow(s: s) }
                Text("Плановий розклад, збережений у застосунку. Даних про затримки немає.").font(.caption).foregroundStyle(DailyPalette.quiet)
            }
        } else if b.cat == "meal", let meal = model.engine.meals(dow: DailyFormat.calendar.component(.weekday, from: DailyFormat.date(key)) - 1)?.menu.first(where: { $0.id == b.meal }) {
            recipe(b)
            Section("Інгредієнти") { ForEach(meal.rows, id: \.self) { Text($0) } }
        } else if !b.items.isEmpty {
            recipe(b)
            Section("Чекліст") { CheckRows(b: b, key: key, tone: b.tone) }
            let products = (model.engine.care()?.products ?? []).filter { p in !p.name.isEmpty && b.items.contains { $0 == p.short || $0 == p.name } }
            if !products.isEmpty {
                Section("Засоби") { ForEach(products) { p in NavigationLink(p.short ?? p.name) { ProductDetail(p: p) } } }
            }
        } else { recipe(b) }
    }

    /// Рецепти цієї їжі або того, що готується.
    @ViewBuilder private func recipe(_ b: VBlock) -> some View {
        let ids = b.dishes ?? [], list = model.engine.dishes().filter { ids.contains($0.id) }
        if !list.isEmpty {
            Section("Рецепт") {
                ForEach(list) { x in NavigationLink { DishView(d: x) } label: { DishLabel(d: x) } }
            }
        }
    }

    private func button(_ title: String, _ symbol: String, role: ButtonRole? = nil, _ run: @escaping () -> Void) -> some View {
        Button(role: role, action: run) { Label(title, systemImage: symbol).frame(maxWidth: .infinity, minHeight: 28, alignment: .leading).contentShape(Rectangle()) }
    }
    private func act(_ id: String, _ arg: String) { model.act(id, arg); dismiss() }

    @ViewBuilder private func todayActions(_ b: VBlock, _ day: VDay?) -> some View {
        if b.isClosed && b.id != "work-ret" {
            button(b.id == "work" || b.id == "gym" ? "Скасувати завершення" : "Повернути в план", "arrow.uturn.backward") { model.act("reopen", b.id) }
        } else if b.id == "gym" {
            button("Закінчив тренування", "checkmark") { act("finish", "gym") }
            if b.start < model.now { button("Закінчив раніше, вказати час", "clock.arrow.circlepath") { time = min(DailyClock.now, DailyFormat.fromMs(b.sMs + (b.planEnd - b.s) * 60_000)); pick = .finished } }
            button("Перенести тренування", "arrow.right.circle") { editing = IdString(id: key) }
            button("Скасувати тренування", "xmark", role: .destructive) { act("cancel", "gym") }
        } else if b.id == "work" || b.id == "work-ret" {
            if day?.edit.done == false { button("Закінчив практику", "checkmark") { act("finish", "work") } }
            if b.id == "work-ret" { button("Вдома", "house") { act("done", "work-ret") } }
        } else if b.id == "work-go" {
            button("На місці", "checkmark") { act("done", "work-go") }
        } else if b.type == "fixed" {
            if b.cat == "college" { button("Вийшов раніше", "arrow.right") { model.act("finish", "college") } }
            if b.id == "spanish" {
                if b.start <= model.now { button("Завершити", "checkmark") { act("finish", "spanish") } }
                button("Змінити час або скасувати", "calendar.badge.clock") { editing = IdString(id: key) }
            }
            if !b.way.isEmpty {
                button("Наступний крок", "arrow.down") { model.act("leg", b.way) }
                button("Пропустив автобус", "bus") { model.act("missed", b.way) }
            }
        } else {
            button("Виконано", "checkmark") { act(b.type == "manual" ? "finish" : "done", b.id) }
            if b.id == "mealprep" { button("Етап готовий", "checklist") { model.act("step", "mealprep") } }
            button("Пропустити", "forward.end") { act("skip", b.id) }
            button("Перенести", "arrow.right.circle") { time = max(DailyClock.now, b.start); pick = .move }
            button("Відкласти на 10 хв", "clock") { model.act("snooze", b.id, n: 10) }
        }
    }

    /// Дії для дати, яку переглядають у Календарі.
    @ViewBuilder private func dateActions(_ b: VBlock) -> some View {
        if key < model.todayKey {
            Text("День минув. Відмітки зберігаються в історії.").font(.subheadline).foregroundStyle(DailyPalette.quiet)
        } else if b.st == "cancelled" {
            button("Повернути в план цієї дати", "arrow.uturn.backward") { model.setDay(key, "cancel", ["id": b.id, "on": false] as [String: Any], "Повернуто") }
        } else if ["gym", "spanish", "work", "wake", "sleep", "night"].contains(b.id) || b.type == "fixed" {
            button("Змінити цю дату", "calendar.badge.clock") { editing = IdString(id: key) }
        } else {
            button("Перенести на інший час", "arrow.right.circle") { time = b.start; pick = .move }
            button("Скасувати цього дня", "xmark", role: .destructive) { model.setDay(key, "cancel", ["id": b.id, "on": true] as [String: Any], "Скасовано лише на цю дату"); dismiss() }
            if b.moved { button("Повернути час за планом", "arrow.uturn.backward") { model.setDay(key, "at", ["id": b.id, "t": NSNull()] as [String: Any], "Час повернуто") } }
        }
    }

    private func timeSheet(_ kind: Pick, _ b: VBlock, _ today: Bool) -> some View {
        NavigationStack {
            Form {
                DatePicker(kind == .move ? "Новий час" : "Час завершення", selection: $time, displayedComponents: .hourAndMinute).datePickerStyle(.wheel)
            }
            .navigationTitle(kind == .move ? "Перенести" : "Коли закінчив").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { pick = nil } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Зберегти") {
                        let x = DailyFormat.calendar.dateComponents([.hour, .minute], from: time), m = (x.hour ?? 0) * 60 + (x.minute ?? 0)
                        if kind == .finished {
                            let at = DailyFormat.date(key, minute: m)
                            guard at > b.start, at <= DailyClock.now else { model.show("Час має бути після початку й не в майбутньому"); return }
                            model.act("finish", b.id, at: at)
                        } else if today { model.act(ActionSpec(id: "move", arg: b.id, to: m)) }
                        else { model.setDay(key, "at", ["id": b.id, "t": DailyFormat.hmMin(m)] as [String: Any], "Перенесено на \(DailyFormat.hmMin(m)) лише цього дня") }
                        pick = nil
                    }
                }
            }
        }
        .presentationDetents([.height(340)])
    }
}

/// Крок дороги: час, назва, пояснення.
struct LegRow: View {
    let s: VStep
    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 12) {
            Text(DailyFormat.hmMin(Int(s.s))).font(.subheadline.weight(.semibold).monospacedDigit())
            VStack(alignment: .leading, spacing: 2) {
                Text(s.t).font(.subheadline.weight(.medium))
                if !s.sub.isEmpty { Text(s.sub).font(.caption).foregroundStyle(DailyPalette.quiet) }
                ForEach(s.items, id: \.self) { Text($0).font(.caption).foregroundStyle(DailyPalette.quiet) }
            }
        }
        .accessibilityElement(children: .combine)
    }
}