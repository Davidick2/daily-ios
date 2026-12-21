import SwiftUI

/// Подробиці справи: чекліст, кроки дороги, дії.
struct BlockSheet: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let block: VBlock
    let key: String
    @State private var moveTo = Date()
    @State private var showMove = false

    var body: some View {
        let _ = model.tick
        let b = model.engine.day(key)?.blocks.first(where: { $0.id == block.id }) ?? block
        let today = key == model.todayKey
        NavigationStack {
            List {
                Section {
                    VStack(alignment: .leading, spacing: 6) {
                        Label(b.label, systemImage: b.symbol).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                        Text(b.title).font(.title2.weight(.bold))
                        Text(DailyFormat.hmMin(Int(b.s)) + " – " + DailyFormat.hmMin(Int(min(b.e, 1439))) + " · " + DailyFormat.dur(Int(b.e - b.s)))
                            .font(.subheadline.monospacedDigit()).foregroundStyle(.secondary)
                        if !b.sub.isEmpty { Text(b.sub).font(.subheadline) }
                    }
                    .padding(.vertical, 4)
                }
                if b.ask, let a = model.engine.day(key)?.asks.first(where: { $0.id == b.id }) {
                    Section { AskCard(a: a, showDate: false).listRowInsets(EdgeInsets()) }
                }
                if !b.steps.isEmpty {
                    Section("Маршрут") {
                        ForEach(Array(b.steps.enumerated()), id: \.offset) { _, s in
                            HStack(alignment: .top, spacing: 12) {
                                Text(DailyFormat.hmMin(Int(s.s))).font(.subheadline.monospacedDigit()).frame(width: 46, alignment: .leading)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(s.t).font(.subheadline.weight(.semibold))
                                    if !s.sub.isEmpty { Text(s.sub).font(.caption).foregroundStyle(.secondary) }
                                    ForEach(s.items, id: \.self) { Text($0).font(.caption).foregroundStyle(.secondary) }
                                }
                            }
                        }
                        Text("Плановий розклад, збережений у застосунку. Даних про затримки немає.").font(.caption).foregroundStyle(.secondary)
                    }
                } else if b.cat == "meal", let meal = model.engine.meals(dow: DailyFormat.calendar.component(.weekday, from: DailyFormat.date(key)) - 1)?.menu.first(where: { $0.id == b.meal }) {
                    Section("Інгредієнти") {
                        ForEach(meal.rows, id: \.self) { Text($0) }
                        ForEach(meal.dishes, id: \.self) { id in
                            if let dish = model.engine.dishes().first(where: { $0.id == id }) {
                                NavigationLink("Рецепт і грамування") { DishView(d: dish) }
                            }
                        }
                    }
                } else if !b.items.isEmpty {
                    Section(b.cat == "meal" ? "Склад" : "Чекліст") {
                        ForEach(Array(b.items.enumerated()), id: \.offset) { i, s in
                            let on = (b.chk ?? []).contains(i)
                            let product = model.engine.care()?.products.first(where: { !$0.name.isEmpty && ($0.short == s || $0.name == s) })
                            Button {
                                model.engine.toggleItem(key, block: b.id, index: i); model.changed()
                            } label: {
                                HStack(spacing: 12) {
                                    Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(on ? .primary : .secondary)
                                    Text(s).strikethrough(on, color: .secondary).foregroundStyle(on ? .secondary : .primary)
                                    Spacer(minLength: 4)
                                    if let product, let photo = DailyPhotos.image(product.photo) {
                                        Image(uiImage: photo).resizable().scaledToFill().frame(width: 42, height: 42).clipShape(RoundedRectangle(cornerRadius: 8))
                                    }
                                }
                            }
                            .disabled(!today)
                            if let product { NavigationLink("Інструкція засобу") { ProductDetail(p: product) }.font(.caption) }
                        }
                    }
                }
                if today && !b.gap && !b.pend {
                    Section {
                        if b.id == "gym" {
                            Button { model.act("finish", "gym"); dismiss() } label: { Label("Закінчив тренування", systemImage: "checkmark") }
                        } else if b.id == "work" && b.isDone {
                            Button { model.act("reopen", "work") } label: { Label("Скасувати завершення", systemImage: "arrow.uturn.backward") }
                        } else if b.id == "work" || b.id == "work-ret" {
                            if model.engine.day(key)?.edit.done == false { Button { model.act("finish", "work"); dismiss() } label: { Label("Закінчив практику", systemImage: "checkmark") } }
                            if b.id == "work-ret" { Button { model.act("done", "work-ret"); dismiss() } label: { Label("Вдома", systemImage: "house") } }
                        } else if b.id == "work-go" && !b.isClosed {
                            Button { model.act("done", "work-go"); dismiss() } label: { Label("На місці", systemImage: "checkmark") }
                        } else if b.isClosed {
                            Button { model.act("reopen", b.id) } label: { Label("Повернути в план", systemImage: "arrow.uturn.backward") }
                        } else if b.type == "fixed" {
                            if b.cat == "college" { Button { model.act("finish", "college") } label: { Label("Вийшов раніше", systemImage: "arrow.right") } }
                            if b.id == "spanish" { Button { model.act("finish", "spanish") } label: { Label("Завершити", systemImage: "checkmark") } }
                            if !b.way.isEmpty { Button { model.act("leg", b.way) } label: { Label("Наступний крок", systemImage: "arrow.down") } }
                            if !b.way.isEmpty { Button { model.act("missed", b.way) } label: { Label("Пропустив автобус", systemImage: "bus") } }
                        } else {
                            Button { model.act(b.type == "manual" ? "finish" : "done", b.id); dismiss() } label: { Label("Виконано", systemImage: "checkmark") }
                            if b.id == "mealprep" { Button { model.act("step", "mealprep") } label: { Label("Етап готовий", systemImage: "checklist") } }
                            Button { model.act("skip", b.id); dismiss() } label: { Label("Пропустити", systemImage: "forward.end") }
                            Button { moveTo = max(Date(), b.start); showMove = true } label: { Label("Перенести", systemImage: "arrow.right.circle") }
                            Button { model.act("snooze", b.id, n: 10) } label: { Label("Відкласти на 10 хв", systemImage: "clock") }
                        }
                    }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
            .sheet(isPresented: $showMove) {
                NavigationStack {
                    Form {
                        DatePicker("Новий час", selection: $moveTo, displayedComponents: .hourAndMinute).datePickerStyle(.wheel)
                    }
                    .navigationTitle("Перенести").navigationBarTitleDisplayMode(.inline)
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { showMove = false } }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Перенести") {
                                var c = Calendar(identifier: .gregorian); c.timeZone = DailyFormat.tz
                                let x = c.dateComponents([.hour, .minute], from: moveTo)
                                model.act(ActionSpec(id: "move", arg: b.id, to: (x.hour ?? 0) * 60 + (x.minute ?? 0)))
                                showMove = false
                            }
                        }
                    }
                }
                .presentationDetents([.height(320)])
            }
        }
    }
}
