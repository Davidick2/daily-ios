import SwiftUI
import PhotosUI

struct RoutineScreen: View {
    @EnvironmentObject var model: AppModel

    struct Entry: Identifiable, Hashable { let id: String; let title: String; let icon: String; let lists: [String] }
    let care: [Entry] = [
        Entry(id: "morning", title: "Ранкова рутина", icon: "sunrise", lists: ["wake", "hygieneAM"]),
        Entry(id: "face", title: "Догляд за обличчям", icon: "face.smiling", lists: ["faceAM", "facePM"]),
        Entry(id: "hair", title: "Догляд за волоссям", icon: "comb", lists: ["hair", "hairWash"]),
        Entry(id: "evening", title: "Вечірня рутина", icon: "moon", lists: ["hygienePM", "facePM"]),
        Entry(id: "sleep", title: "Підготовка до сну", icon: "bed.double", lists: ["presleep"]),
        Entry(id: "pack", title: "Збори в коледж", icon: "backpack", lists: ["pack"]),
    ]

    var body: some View {
        NavigationStack {
            let _ = model.tick
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    SectionTitle(text: "Догляд і гігієна")
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        NavigationLink { ProductsView() } label: { RoutineTile(title: "Мої засоби", icon: "drop.fill") }
                        ForEach(care) { e in
                            NavigationLink { CareRoutineView(entry: e) } label: { RoutineTile(title: e.title, icon: DailySymbols.safe(e.icon)) }
                        }
                    }
                    SectionTitle(text: "План дня")
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                        NavigationLink { MealsView() } label: { RoutineTile(title: "Харчування", icon: "fork.knife") }
                        NavigationLink { ShopView() } label: { RoutineTile(title: "Покупки", icon: "cart") }
                        NavigationLink { CollegeView() } label: { RoutineTile(title: "Коледж", icon: "graduationcap") }
                        if model.engine.work() != nil { NavigationLink { WorkView() } label: { RoutineTile(title: "Практика", icon: "briefcase") } }
                        NavigationLink { TransportView() } label: { RoutineTile(title: "Транспорт", icon: "bus") }
                        NavigationLink { SessionsView(kind: "gym") } label: { RoutineTile(title: "Тренування", icon: "dumbbell") }
                        NavigationLink { SessionsView(kind: "spanish") } label: { RoutineTile(title: "Іспанська", icon: "character.book.closed") }
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
                .buttonStyle(.plain)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Розпорядок")
            .navigationBarTitleDisplayMode(.large)
        }
    }
}

private struct RoutineTile: View {
    let title: String
    let icon: String
    var body: some View {
        VStack(alignment: .leading, spacing: 9) {
            Image(systemName: icon).font(.system(size: 19, weight: .semibold)).foregroundStyle(DailyPalette.accent)
                .frame(width: 38, height: 38)
                .background(DailyPalette.accent.opacity(0.12), in: RoundedRectangle(cornerRadius: 12))
            Text(title).font(.subheadline.weight(.semibold)).foregroundStyle(.primary).lineLimit(2)
        }
        .frame(maxWidth: .infinity, minHeight: 65, alignment: .leading)
        .padding(14)
        .background(Color(.systemBackground), in: RoundedRectangle(cornerRadius: 18))
        .overlay { RoundedRectangle(cornerRadius: 18).strokeBorder(Color.primary.opacity(0.07), lineWidth: 1) }
    }
}

// MARK: - Догляд

let careListNames: [String: String] = [
    "wake": "Після пробудження", "hygieneAM": "Гігієна зранку", "faceAM": "Обличчя зранку", "hair": "Волосся щодня", "hairWash": "Миття голови",
    "pack": "Збори", "hygienePM": "Гігієна ввечері", "facePM": "Обличчя ввечері", "presleep": "Перед сном",
]

struct CareRoutineView: View {
    @EnvironmentObject var model: AppModel
    let entry: RoutineScreen.Entry
    @State private var editList: String?

    var body: some View {
        let _ = model.tick
        let c = model.engine.care()
        List {
            ForEach(entry.lists, id: \.self) { name in
                Section {
                    let items = c?.lists[name] ?? []
                    if items.isEmpty { Text("Порожньо").foregroundStyle(.secondary) }
                    ForEach(Array(items.enumerated()), id: \.offset) { i, it in
                        if !it.id.isEmpty, let p = c?.products.first(where: { $0.id == it.id }) {
                            NavigationLink { ProductDetail(p: p) } label: { StepRow(n: i + 1, text: it.text, sub: p.how ?? "", photo: p.photo) }
                        } else {
                            StepRow(n: i + 1, text: it.text, sub: "", photo: nil)
                        }
                    }
                } header: {
                    HStack { Text(careListNames[name] ?? name); Spacer(); Button("Змінити") { editList = name }.font(.caption) }
                }
            }
            if entry.id == "hair" {
                Section { Text(washDaysText()).font(.footnote).foregroundStyle(.secondary) }
            }
            if entry.id == "face", let c, !c.notAdded.isEmpty {
                Section("Не додано без твого підтвердження") { ForEach(c.notAdded, id: \.self) { Text($0).foregroundStyle(.secondary) } }
            }
        }
        .navigationTitle(entry.title)
        .sheet(item: Binding(get: { editList.map { IdString(id: $0) } }, set: { editList = $0?.id })) { x in
            StringListEditor(title: careListNames[x.id] ?? x.id, path: "care." + x.id,
                             hint: "Засіб вставляється як @id, наприклад @lotion. Список засобів — у «Мої засоби».")
        }
    }

    private func washDaysText() -> String {
        let d = (model.engine.value("week.hairWashDays") as? [NSNumber])?.map { $0.intValue } ?? []
        if d.isEmpty { return "Дні миття голови ще не задані. Задай їх у Налаштування › Розклад." }
        let names = ["нд", "пн", "вт", "ср", "чт", "пт", "сб"]
        return "Миття голови: " + d.map { names[$0 % 7] }.joined(separator: ", ")
    }
}

struct IdString: Identifiable { let id: String }

struct StepRow: View {
    let n: Int
    let text: String
    let sub: String
    let photo: String?
    var body: some View {
        HStack(spacing: 12) {
            Text("\(n)").font(.caption.weight(.bold).monospacedDigit()).frame(width: 22, height: 22).background(Circle().fill(Color(.tertiarySystemFill)))
            VStack(alignment: .leading, spacing: 2) {
                Text(text)
                if !sub.isEmpty { Text(sub).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
            }
            Spacer()
            if let ui = DailyPhotos.image(photo) {
                Image(uiImage: ui).resizable().scaledToFill().frame(width: 40, height: 40).clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
            }
        }
    }
}

struct ProductsView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let _ = model.tick
        let c = model.engine.care()
        List {
            ForEach([("face", "Обличчя · ранок і вечір"), ("body", "Тіло"), ("hands", "Руки"), ("hair", "Волосся"), ("oral", "Зуби та язик"), ("shaving", "Гоління"), ("medication", "Лікарські засоби"), ("other", "Інші засоби")], id: \.0) { group in
                let products = (c?.products ?? []).filter { ($0.category ?? "other") == group.0 }
                if !products.isEmpty { Section(group.1) {
                ForEach(products) { p in
                    NavigationLink { ProductDetail(p: p) } label: {
                        HStack(spacing: 12) {
                            if let ui = DailyPhotos.image(p.photo) {
                                Image(uiImage: ui).resizable().scaledToFill().frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            } else {
                                Image(systemName: "drop").frame(width: 44, height: 44).background(RoundedRectangle(cornerRadius: 10, style: .continuous).fill(Color(.tertiarySystemFill)))
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name).lineLimit(2)
                                Text(p.when ?? "").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                            Spacer()
                            if p.off == true { Text("Вимкнено").font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                }
                } }
            }
        }
        .navigationTitle("Мої засоби")
    }
}

struct ProductDetail: View {
    @EnvironmentObject var model: AppModel
    let p: VProduct
    @State private var selectedPhoto: PhotosPickerItem?
    var body: some View {
        let _ = model.tick
        let cur = model.engine.care()?.products.first(where: { $0.id == p.id }) ?? p
        List {
            if let ui = DailyPhotos.image(cur.photo) {
                Section { Image(uiImage: ui).resizable().scaledToFit().frame(maxHeight: 260).frame(maxWidth: .infinity) }
            }
            Section {
                PhotosPicker(selection: $selectedPhoto, matching: .images) { Label(cur.photo == nil ? "Додати власне фото" : "Замінити фото", systemImage: "photo") }
            }
            Section {
                Text(cur.name).font(.headline)
                if let purpose = cur.purpose { Text(purpose).foregroundStyle(.secondary) }
                if let w = cur.when, !w.isEmpty { LabeledContent("Коли", value: w) }
                if let h = cur.how, !h.isEmpty { VStack(alignment: .leading, spacing: 4) { Text("Як і скільки").font(.caption).foregroundStyle(.secondary); Text(h) } }
                if let warning = cur.caution, !warning.isEmpty { Label(warning, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.secondary) }
                if cur.confirmed == false { Label("Інструкцію не підтверджено офіційним джерелом", systemImage: "questionmark.circle").font(.footnote).foregroundStyle(.secondary) }
                if let s = cur.source, let url = URL(string: s), url.scheme == "https" { Link("Інструкція виробника", destination: url) }
                else if let s = cur.source, !s.isEmpty { Text(s).font(.caption).foregroundStyle(.secondary) }
            }
            Section {
                if cur.medication == true { Text("Нагадування вимкнені до підтвердження схеми лікарем.").font(.footnote).foregroundStyle(.secondary) }
                else { Toggle("Використовую", isOn: Binding(get: { cur.off != true }, set: { on in setOff(!on) })) }
            } footer: { Text("Вимкнений засіб зникає з чеклістів, але лишається в списку.") }
        }
        .task(id: selectedPhoto) {
            guard let selectedPhoto, let data = try? await selectedPhoto.loadTransferable(type: Data.self),
                  let image = UIImage(data: data), let jpeg = image.jpegData(compressionQuality: 0.85) else { return }
            let name = cur.photo ?? "product-" + cur.id
            guard DailyPhotos.save([name: jpeg.base64EncodedString()]) == 1,
                  var products = model.engine.value("care.products") as? [[String: Any]],
                  let index = products.firstIndex(where: { ($0["id"] as? String) == cur.id }) else { model.show("Не вдалося зберегти зображення"); return }
            products[index]["photo"] = name
            model.set("care.products", products)
        }
        .navigationTitle(cur.short ?? "Засіб").navigationBarTitleDisplayMode(.inline)
    }

    private func setOff(_ off: Bool) {
        guard var list = model.engine.value("care.products") as? [[String: Any]], let i = list.firstIndex(where: { ($0["id"] as? String) == p.id }) else { return }
        list[i]["off"] = off
        model.set("care.products", list)
    }
}

/// Редактор простого списку рядків у конфігурації (кроки рутини, речі для зборів).
struct StringListEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let title: String
    let path: String
    var hint: String = ""
    @State private var items: [String] = []
    @State private var draft = ""

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(items.indices, id: \.self) { i in
                        TextField("Крок", text: Binding(get: { i < items.count ? items[i] : "" }, set: { if i < items.count { items[i] = $0 } }))
                    }
                    .onDelete { items.remove(atOffsets: $0) }
                    .onMove { items.move(fromOffsets: $0, toOffset: $1) }
                    HStack {
                        TextField("Новий крок", text: $draft).onSubmit(add)
                        Button(action: add) { Image(systemName: "plus.circle.fill") }.disabled(draft.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } footer: { if !hint.isEmpty { Text(hint) } }
                Section { Button("Повернути початковий список", role: .destructive) { model.engine.resetPath(path); model.changed("Повернуто"); dismiss() } }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle(title).navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Зберегти") {
                        model.set(path, items.map { $0.trimmingCharacters(in: .whitespaces) }.filter { !$0.isEmpty }); dismiss()
                    }
                }
            }
            .onAppear { items = (model.engine.value(path) as? [String]) ?? [] }
        }
    }

    private func add() {
        let t = draft.trimmingCharacters(in: .whitespaces)
        guard !t.isEmpty else { return }
        items.append(t); draft = ""
    }
}

// MARK: - Харчування

let weekdayNames = ["Неділя", "Понеділок", "Вівторок", "Середа", "Четвер", "П'ятниця", "Субота"]

struct MealsView: View {
    @EnvironmentObject var model: AppModel
    @State private var dow = DailyFormat.calendar.component(.weekday, from: Date()) - 1

    var body: some View {
        let _ = model.tick
        let m = model.engine.meals(dow: dow)
        let dishes = model.engine.dishes()
        let today = model.todayKey
        let current = DailyFormat.calendar.component(.weekday, from: DailyFormat.date(today)) - 1
        let date = DailyFormat.calendar.date(byAdding: .day, value: (dow - current + 7) % 7, to: DailyFormat.date(today)) ?? Date()
        let scheduled = model.engine.day(DailyFormat.key(date))?.blocks ?? []
        List {
            Section {
                Picker("День", selection: $dow) { ForEach([1, 2, 3, 4, 5, 6, 0], id: \.self) { Text(weekdayNames[$0]).tag($0) } }
                if let t = m?.total, t.count >= 4 {
                    VStack(alignment: .leading, spacing: 10) {
                        Text("\(Int(t[0])) ккал").font(.title2.weight(.semibold).monospacedDigit())
                        HStack {
                            Text("Білки \(fmt(t[1])) г"); Spacer()
                            Text("Жири \(fmt(t[2])) г"); Spacer()
                            Text("Вуглеводи \(fmt(t[3])) г")
                        }
                        .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 6)
                    .accessibilityLabel("Планові калорії та макронутрієнти за день")
                }
            }
            ForEach(m?.menu ?? []) { meal in
                let actual = scheduled.first { $0.id == "meal-" + meal.id }
                Section {
                    ForEach(meal.rows, id: \.self) { Text($0).font(.subheadline) }
                    ForEach(meal.dishes, id: \.self) { id in
                        if let d = dishes.first(where: { $0.id == id }) {
                            NavigationLink { DishView(d: d) } label: { Label(d.steps.isEmpty ? "Інгредієнти і відомості" : "Як приготувати", systemImage: "frying.pan") }
                        }
                    }
                    if meal.go { Label("Взяти з собою в коледж", systemImage: "bag").font(.footnote) }
                } header: {
                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        Text(actual.map { DailyFormat.hmMin(Int($0.s)) } ?? meal.t).monospacedDigit().foregroundStyle(DailyPalette.accent)
                        Text(meal.title).textCase(nil)
                    }
                } footer: {
                    VStack(alignment: .leading, spacing: 3) {
                        if let k = meal.kcal, let b = meal.bzv, b.count == 3 {
                            Text("\(Int(k)) ккал · Б \(fmt(b[0])) Ж \(fmt(b[1])) В \(fmt(b[2]))")
                        }
                        if !meal.pdfT.isEmpty, (actual.map { DailyFormat.hmMin(Int($0.s)) } ?? meal.t) != meal.pdfT {
                            Text("У меню \(meal.pdfT) · скориговано за розкладом")
                        }
                    }
                }
            }
            if let n = m?.note, !n.isEmpty { Section { Text(n).font(.footnote).foregroundStyle(.secondary) } }
            Section("Meal prep і довідка") {
                NavigationLink { DishListView() } label: { Label("Усі страви й заготовки", systemImage: "list.bullet") }
                NavigationLink { MealSafetyView() } label: { Label("Зберігання та безпека", systemImage: "thermometer.snowflake") }
            }
        }
        .navigationTitle("Харчування")
    }
    private func fmt(_ x: Double) -> String { x == x.rounded() ? String(Int(x)) : String(format: "%.1f", x) }
}

struct DishListView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let ds = model.engine.dishes()
        List {
            let current = Set((0...6).flatMap { model.engine.meals(dow: $0)?.menu.flatMap(\.dishes) ?? [] })
            Section("Поточне меню") { ForEach(ds.filter { current.contains($0.id) }) { d in NavigationLink(d.name) { DishView(d: d) } } }
            let previous = ds.filter { !current.contains($0.id) && $0.extra != true }
            if !previous.isEmpty { Section("Попередні рецепти") { ForEach(previous) { d in NavigationLink(d.name) { DishView(d: d) } } } }
            let ex = ds.filter { $0.extra == true }
            if !ex.isEmpty { Section("Додатково") { ForEach(ex) { d in NavigationLink(d.name) { DishView(d: d) } } } }
        }
        .navigationTitle("Страви")
    }
}

struct DishView: View {
    let d: VDish
    var body: some View {
        List {
            if let k = d.k, k.count >= 4 {
                Section { Text("\(Int(k[0])) ккал · Б \(Int(k[1])) Ж \(Int(k[2])) В \(Int(k[3]))").monospacedDigit() } footer: { Text("На порцію, за раціоном") }
            }
            Section("Інгредієнти") { ForEach(d.ingText, id: \.self) { Text($0) } }
            Section("Приготування") {
                if d.steps.isEmpty { Text("Покроковий рецепт у джерелі не зазначено.").foregroundStyle(.secondary) }
                ForEach(Array(d.steps.enumerated()), id: \.offset) { i, s in StepRow(n: i + 1, text: s, sub: "", photo: nil) }
            }
            Section {
                if let p = d.prep, !p.isEmpty { LabeledContent("Заготовка", value: p) }
                if let p = d.portions { LabeledContent("Порцій", value: String(Int(p))) }
                if let m = d.minutes { LabeledContent("Час", value: DailyFormat.dur(Int(m))) }
                if let s = d.store, !s.isEmpty { VStack(alignment: .leading) { Text("Зберігання").font(.caption).foregroundStyle(.secondary); Text(s) } }
                if let h = d.heat, !h.isEmpty { VStack(alignment: .leading) { Text("Розігрів").font(.caption).foregroundStyle(.secondary); Text(h) } }
                if let f = d.fresh, !f.isEmpty { VStack(alignment: .leading) { Text("Свіжим").font(.caption).foregroundStyle(.secondary); Text(f) } }
            }
        }
        .navigationTitle(d.name).navigationBarTitleDisplayMode(.inline)
    }
}

struct MealSafetyView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let i = model.engine.mealInfo()
        List {
            if let w = i?.weigh, !w.isEmpty { Section("Зважування") { Text(w) } }
            Section("Безпека") { ForEach(i?.safety ?? [], id: \.self) { Text($0) } }
            if let s = i?.source { Section { Text(s).font(.caption).foregroundStyle(.secondary) } }
        }
        .navigationTitle("Зберігання")
    }
}

struct ShopView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let _ = model.tick
        let s = model.engine.shop()
        List {
            Section {
                ForEach(s?.items ?? []) { it in
                    Button {
                        model.engine.shopMark(it.id, "bought"); model.changed()
                    } label: {
                        HStack {
                            Image(systemName: it.bought ? "checkmark.circle.fill" : "circle").foregroundStyle(it.bought ? .primary : .secondary)
                            VStack(alignment: .leading) {
                                Text(it.text).strikethrough(it.bought, color: .secondary)
                                if !it.es.isEmpty { Text(it.es).font(.caption).foregroundStyle(.secondary) }
                            }
                            Spacer()
                            if it.have { Text("є вдома").font(.caption).foregroundStyle(.secondary) }
                        }
                    }
                    .buttonStyle(.plain)
                    .swipeActions { Button(it.have ? "Немає" : "Є вдома") { model.engine.shopMark(it.id, "have"); model.changed() } }
                }
            } footer: { Text("Список на тиждень за раціоном. Свайп ліворуч — «є вдома».") }
            Section { Button("Почати новий тиждень", role: .destructive) { model.engine.shopReset(); model.changed("Список скинуто") } }
        }
        .navigationTitle("Покупки")
    }
}

// MARK: - Коледж, транспорт, сесії

struct CollegeView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let _ = model.tick
        let c = model.engine.value("college") as? [String: Any] ?? [:]
        let lessons = c["lessons"] as? [String: Any] ?? [:]
        let names = c["subjectNames"] as? [String: String] ?? [:]
        List {
            Section {
                Text(c["name"] as? String ?? "").font(.headline)
                Text(c["group"] as? String ?? "").foregroundStyle(.secondary)
            }
            ForEach([1, 2, 3, 4, 5], id: \.self) { d in
                let L = lessons[String(d)] as? [[String: Any]] ?? []
                Section(weekdayNames[d]) {
                    ForEach(Array(L.enumerated()), id: \.offset) { _, l in
                        HStack {
                            Text((l["s"] as? String ?? "") + "–" + (l["e"] as? String ?? "")).font(.subheadline.monospacedDigit()).frame(width: 100, alignment: .leading)
                            let code = l["name"] as? String ?? ""
                            VStack(alignment: .leading) { Text(code).font(.subheadline.weight(.medium)); if let n = names[code] { Text(n).font(.caption).foregroundStyle(.secondary) } }
                        }
                    }
                    NavigationLink("Редагувати уроки") { CollegeDayEditor(day: d) }
                }
            }
            if let s = c["source"] as? String { Section { Text(s).font(.caption).foregroundStyle(.secondary) } }
        }
        .navigationTitle("Коледж")
    }
}

struct CollegeDayEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let day: Int
    @State private var lessons: [EditableLesson] = []
    @State private var error: String?

    private struct EditableLesson: Identifiable {
        let id = UUID()
        var start: String
        var end: String
        var name: String
        var confirmed: Bool
        var original: [String: Any] = [:]
    }

    var body: some View {
        Form {
            ForEach($lessons) { $lesson in
                Section {
                    TextField("Предмет", text: $lesson.name)
                    DatePicker("Початок", selection: timeBinding({ lesson.start }, { lesson.start = $0 }), displayedComponents: .hourAndMinute)
                    DatePicker("Кінець", selection: timeBinding({ lesson.end }, { lesson.end = $0 }), displayedComponents: .hourAndMinute)
                    Toggle("Підтверджено", isOn: $lesson.confirmed)
                    Button("Видалити урок", role: .destructive) { lessons.removeAll { $0.id == lesson.id } }
                }
            }
            Button("Додати урок") {
                let start = lessons.last?.end ?? "09:00"
                let end = DailyFormat.hmMin(min(1439, DailyFormat.minutes(start) + 60))
                lessons.append(EditableLesson(start: start, end: end, name: "", confirmed: true))
            }
            if let error { Text(error).foregroundStyle(.red) }
        }
        .navigationTitle(weekdayNames[day])
        .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Зберегти", action: save) } }
        .onAppear {
            let rows = model.engine.value("college.lessons.\(day)") as? [[String: Any]] ?? []
            lessons = rows.map { row in
                EditableLesson(start: row["s"] as? String ?? "09:00", end: row["e"] as? String ?? "10:00", name: row["name"] as? String ?? "", confirmed: row["ok"] as? Bool ?? false, original: row)
            }
        }
    }

    private func save() {
        let sorted = lessons.sorted { $0.start < $1.start }
        guard sorted.allSatisfy({ !$0.name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && $0.start < $0.end }),
              zip(sorted, sorted.dropFirst()).allSatisfy({ $0.0.end <= $0.1.start }) else {
            error = "Перевір назви, час і накладання уроків."
            return
        }
        var college = model.engine.value("college") as? [String: Any] ?? [:]
        var all = college["lessons"] as? [String: Any] ?? [:]
        var hours = college["hours"] as? [String: Any] ?? [:]
        all[String(day)] = sorted.map { lesson in
            var value = lesson.original
            value["s"] = lesson.start; value["e"] = lesson.end; value["name"] = lesson.name; value["ok"] = lesson.confirmed
            return value
        }
        let confirmed = sorted.filter(\.confirmed)
        if let first = confirmed.first, let last = confirmed.last { hours[String(day)] = [first.start, last.end] }
        else { hours[String(day)] = NSNull() }
        college["lessons"] = all; college["hours"] = hours
        if let result = model.engine.set("college", college), result.ok == true {
            model.changed("Розклад збережено")
            dismiss()
        } else { error = "Не вдалося зберегти розклад." }
    }
}

struct TransportView: View {
    @EnvironmentObject var model: AppModel
    @State private var key = DailyFormat.key(Date())
    var body: some View {
        let _ = model.tick
        let d = model.engine.day(key)
        let legs = (d?.blocks ?? []).filter { !$0.steps.isEmpty }
        List {
            Section {
                DatePicker("День", selection: Binding(get: { DailyFormat.date(key) }, set: { key = DailyFormat.key($0) }), displayedComponents: .date)
            }
            if legs.isEmpty { Section { Text("Цього дня поїздок до коледжу немає.").foregroundStyle(.secondary) } }
            ForEach(legs) { b in
                Section(b.title) {
                    ForEach(Array(b.steps.enumerated()), id: \.offset) { _, s in
                        HStack(alignment: .top, spacing: 12) {
                            Text(DailyFormat.hmMin(Int(s.s))).font(.subheadline.monospacedDigit()).frame(width: 46, alignment: .leading)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(s.t).font(.subheadline.weight(.medium))
                                if !s.sub.isEmpty { Text(s.sub).font(.caption).foregroundStyle(.secondary) }
                            }
                        }
                    }
                }
            }
            if let w = d?.warn, !w.isEmpty { Section { ForEach(w, id: \.self) { Label($0, systemImage: "exclamationmark.triangle").font(.footnote) } } }
            Section {
                let checked = model.engine.string("transport.checked")
                Text("Розклад збережено в застосунку" + (checked.isEmpty ? "" : ", перевірено " + checked) + ". Daily не отримує дані про затримки й не працює з мережею.")
                    .font(.footnote).foregroundStyle(.secondary)
                NavigationLink("Час удома після коледжу") { HomeByEditor() }
                NavigationLink("Виправити час виходу") { LeaveFixEditor() }
                Stepper("Бажаний запас до уроку: \(model.engine.int("transport.spareCollege")) хв", value: Binding(get: { model.engine.int("transport.spareCollege") }, set: { model.set("transport.spareCollege", $0) }), in: 1...30)
                Toggle("Завжди обирати рейс із запасом", isOn: Binding(get: { model.engine.bool("transport.preferBuffer") }, set: { model.set("transport.preferBuffer", $0) }))
            }
        }
        .navigationTitle("Транспорт")
    }
}

struct HomeByEditor: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let _ = model.tick
        let hb = model.engine.value("transport.homeBy") as? [String: String] ?? [:]
        Form {
            Section {
                ForEach([1, 2, 3, 4, 5], id: \.self) { d in
                    let on = hb[String(d)] != nil
                    HStack {
                        Toggle(weekdayNames[d], isOn: Binding(get: { on }, set: { v in model.set("transport.homeBy." + String(d), v ? ((hb[String(d)] ?? "16:30") as Any) : (NSNull() as Any)) }))
                        if on {
                            DatePicker("", selection: timeBinding({ hb[String(d)] ?? "16:30" }, { model.set("transport.homeBy." + String(d), $0) }), displayedComponents: .hourAndMinute).labelsHidden()
                        }
                    }
                }
            } footer: { Text("Якщо час задано, Daily бере рейс, який з ним сходиться. Вимкнено — час удома рахується за розкладом автобусів.") }
        }
        .navigationTitle("Вдома після коледжу")
    }
}

/// Тренування та іспанська: дні, час, назва. Без вправ і таймерів.
struct SessionsView: View {
    @EnvironmentObject var model: AppModel
    let kind: String
    @State private var showItems = false
    var body: some View {
        let _ = model.tick
        let s = model.engine.value(kind + ".sessions") as? [String: [String]] ?? [:]
        Form {
            Section {
                ForEach([1, 2, 3, 4, 5, 6, 0], id: \.self) { d in
                    let k = String(d), v = s[k]
                    VStack(alignment: .leading, spacing: 8) {
                        Toggle(weekdayNames[d], isOn: Binding(get: { v != nil }, set: { on in
                            model.set(kind + ".sessions." + k, on ? ((kind == "gym" ? ["17:00", "19:00", "Тренування"] : ["18:00", "19:00"]) as Any) : (NSNull() as Any))
                        }))
                        if let v, v.count >= 2 {
                            HStack {
                                DatePicker("Початок", selection: timeBinding({ v[0] }, { model.set(kind + ".sessions." + k + ".0", $0) }), displayedComponents: .hourAndMinute)
                            }
                            DatePicker("Кінець", selection: timeBinding({ v[1] }, { model.set(kind + ".sessions." + k + ".1", $0) }), displayedComponents: .hourAndMinute)
                            if kind == "gym" {
                                TextField("Назва", text: Binding(get: { v.count > 2 ? v[2] : "" }, set: { model.set(kind + ".sessions." + k + ".2", $0) }))
                                Text("Тривалість " + DailyFormat.dur(DailyFormat.minutes(v[1]) - DailyFormat.minutes(v[0]))).font(.caption).foregroundStyle(.secondary)
                            }
                        }
                    }
                }
            } footer: {
                Text(kind == "gym" ? "Тренування: назва, час і відмітка «Закінчив тренування». Вправ і таймерів у Daily немає." : "Урок іспанської з підготовкою за 15 хв.")
            }
            Section {
                Toggle("Також у канікули та вихідні", isOn: Binding(get: { model.engine.bool(kind + ".onOffDays") }, set: { model.set(kind + ".onOffDays", $0) }))
                if kind == "gym" {
                    TextField("Зал", text: Binding(get: { model.engine.string("gym.place") }, set: { model.set("gym.place", $0) }))
                }
                Button("Речі з собою") { showItems = true }
            }
        }
        .navigationTitle(kind == "gym" ? "Тренування" : "Іспанська")
        .sheet(isPresented: $showItems) { StringListEditor(title: "Речі з собою", path: kind + ".items") }
    }
}
