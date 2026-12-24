import SwiftUI
import PhotosUI

/// «Розпорядок»: сьогоднішній ранок і вечір зверху, далі розділи з короткими живими підписами.
struct RoutineScreen: View {
    @EnvironmentObject var model: AppModel

    struct Entry: Identifiable, Hashable { let id: String; let title: String; let icon: String; let lists: [String] }
    static let morning = Entry(id: "morning", title: "Ранок", icon: "sunrise", lists: ["wake", "hygieneAM", "faceAM", "hair"])
    static let evening = Entry(id: "evening", title: "Вечір", icon: "moon", lists: ["hygienePM", "facePM", "presleep"])
    static let hair = Entry(id: "hair", title: "Волосся", icon: "sparkles", lists: ["hair", "hairWash"])
    static let pack = Entry(id: "pack", title: "Збори в коледж", icon: "backpack", lists: ["pack"])

    var body: some View {
        let _ = model.tick
        let e = model.engine, day = e.day(model.todayKey), dow = DailyFormat.calendar.component(.weekday, from: model.now) - 1
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DailySpace.gap) {
                    if let n = next(day) { NextDishCard(d: n.0, time: n.1) }
                    SectionTitle(text: "Догляд")
                    TileGrid {
                        tile("Ранок", "sunrise", .wake, span(day, "am")) { CareRoutineView(entry: Self.morning) }
                        tile("Вечір", "moon", .sleep, span(day, "pm")) { CareRoutineView(entry: Self.evening) }
                        tile("Волосся", "sparkles", .care, "Щодня й миття голови") { CareRoutineView(entry: Self.hair) }
                        tile("Засоби й фото", "drop", .road, "Активних: \((e.care()?.products ?? []).filter { $0.off != true }.count)") { ProductsView() }
                    }
                    SectionTitle(text: "Їжа")
                    TileGrid {
                        tile("Меню тижня", "fork.knife", .food, nextMeal(day)) { MealsView() }
                        tile("Рецепти", "frying.pan", .food, "Страв: \(e.dishes().count)") { DishListView() }
                        tile("Покупки", "cart", .home, shopNote) { ShopView() }
                        tile("Закупи й заготовки", "takeoutbag.and.cup.and.straw", .home, choreNote) { ChoresEditor() }
                    }
                    SectionTitle(text: "Заняття й дорога")
                    TileGrid {
                        tile("Тренування", "dumbbell", .gym, session("gym", day?.edit.gym)) { SessionsView(kind: "gym") }
                        tile("Іспанська", "character.book.closed", .study, session("spanish", day?.edit.spanish)) { SessionsView(kind: "spanish") }
                        if let w = e.work() { tile("Практика", "briefcase", .work, DailyModeText.range(w.from, w.to)) { WorkView() } }
                        tile("Коледж", "graduationcap", .study, e.value("college.lessons." + String(dow)) != nil && day?.info.college == true ? "Сьогодні є пари" : "Сьогодні немає") { CollegeView() }
                        tile("Збори в коледж", "backpack", .road, "Список речей") { CareRoutineView(entry: Self.pack) }
                        tile("Транспорт", "bus", .road, "Рейси й час виходу") { TransportView() }
                    }
                }
                .padding(.horizontal, DailySpace.edge).padding(.bottom, 32)
            }
            .background(DailyPalette.back)
            .navigationTitle("Розпорядок")
            .navigationBarTitleDisplayMode(.large)
        }
    }

    private func tile<V: View>(_ title: String, _ symbol: String, _ tone: DailyTone, _ note: String, @ViewBuilder _ to: @escaping () -> V) -> some View {
        NavigationLink { to() } label: { SectionTile(title: title, symbol: symbol, tone: tone, note: note) }.buttonStyle(.plain)
    }

    /// Найближча їжа, для якої є рецепт.
    private func next(_ d: VDay?) -> (VDish, String)? {
        let all = model.engine.dishes()
        for b in d?.blocks ?? [] where b.cat == "meal" && !b.isClosed && b.end > model.now {
            if let x = (b.dishes ?? []).compactMap({ id in all.first { $0.id == id && !$0.steps.isEmpty } }).first { return (x, DailyFormat.hmMin(Int(b.s))) }
        }
        return nil
    }
    private func span(_ d: VDay?, _ group: String) -> String {
        let x = (d?.blocks ?? []).filter { $0.group == group && !$0.gap }
        guard let a = x.first, let b = x.last else { return "" }
        return "Сьогодні " + DailyFormat.hmMin(Int(a.s)) + "–" + DailyFormat.hmMin(Int(min(b.e, 1439)))
    }
    private func nextMeal(_ d: VDay?) -> String {
        guard let m = d?.blocks.first(where: { $0.cat == "meal" && !$0.isClosed && $0.end > model.now }) else { return "" }
        return DailyFormat.hmMin(Int(m.s)) + " " + m.title
    }
    private var shopNote: String {
        let x = model.engine.shop()?.items ?? []
        return x.isEmpty ? "Список порожній" : "Куплено або є вдома: \(x.filter { $0.bought || $0.have }.count) з \(x.count)"
    }
    /// Дні, які діють зараз: у канікули — з їхнього шаблону, а не зі звичайного тижня.
    private var choreNote: String {
        let e = model.engine, days = ["нд", "пн", "вт", "ср", "чт", "пт", "сб"]
        var list: [(id: String, day: Int)] = ["shopping", "mealprep"].filter { e.value("chores." + $0) != nil }.map { (id: $0, day: e.int("chores." + $0 + ".day")) }.filter { (0...6).contains($0.day) }
        if let m = e.mode(), m.kind == "vacation", let p = e.rangePlan(m.from) { list = p.chores.filter(\.on).map { (id: $0.id, day: $0.day) } }
        if list.isEmpty { return "Зараз немає" }
        let text = list.map { ($0.id == "shopping" ? "закупи " : "заготовки ") + days[$0.day % 7] }.joined(separator: ", ")
        return text.prefix(1).uppercased() + text.dropFirst()
    }
    private func session(_ kind: String, _ today: [String]?) -> String { (today?.count ?? 0) >= 2 ? "Сьогодні \(today![0])–\(today![1])" : "Сьогодні немає" }
}

/// Що готувати далі: одним дотиком до рецепта.
struct NextDishCard: View {
    let d: VDish
    let time: String
    var body: some View {
        NavigationLink { DishView(d: d) } label: {
            HStack(spacing: 14) {
                Text(d.pict ?? "🍽️").font(.system(size: 50)).accessibilityHidden(true)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Наступна їжа о " + time).font(.subheadline.weight(.bold).monospacedDigit()).foregroundStyle(DailyTone.food.color)
                    Text(d.name).font(.title3.weight(.bold)).foregroundStyle(Color.primary).multilineTextAlignment(.leading)
                    if !d.facts.isEmpty { Text(d.facts).font(.subheadline.monospacedDigit()).foregroundStyle(Color.primary.opacity(0.72)) }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(DailyPalette.quiet).accessibilityHidden(true)
            }
            .padding(18)
            .background {
                let shape = RoundedRectangle(cornerRadius: 28, style: .continuous)
                shape.fill(DailyPalette.surface)
                shape.fill(DailyTone.food.wash)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
        .accessibilityIdentifier("routine.next")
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
                    if items.isEmpty { Text("Порожньо").foregroundStyle(DailyPalette.quiet) }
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
                Section { Text(washDaysText()).font(.footnote).foregroundStyle(DailyPalette.quiet) }
            }
            if entry.id == "evening", let c, !c.notAdded.isEmpty {
                Section("Не додано без твого підтвердження") { ForEach(c.notAdded, id: \.self) { Text($0).foregroundStyle(DailyPalette.quiet) } }
            }
        }
        .navigationTitle(entry.title).navigationBarTitleDisplayMode(.inline)
        .sheet(item: Binding(get: { editList.map { IdString(id: $0) } }, set: { editList = $0?.id })) { x in
            StringListEditor(title: careListNames[x.id] ?? x.id, path: "care." + x.id,
                             hint: "Засіб вставляється як @id, наприклад @lotion. Список засобів — у «Мої засоби».")
        }
    }

    private func washDaysText() -> String {
        let d = (model.engine.value("week.hairWashDays") as? [NSNumber])?.map { $0.intValue } ?? []
        if d.isEmpty { return "Дні миття голови ще не задані. Їх можна вибрати в «Підйом і сон»." }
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
            Text("\(n)").font(.footnote.weight(.bold).monospacedDigit()).foregroundStyle(DailyTone.care.color).frame(width: 28, height: 28).background(DailyTone.care.soft, in: Circle())
            VStack(alignment: .leading, spacing: 2) {
                Text(text)
                if !sub.isEmpty { Text(sub).font(.caption).foregroundStyle(DailyPalette.quiet).lineLimit(2) }
            }
            Spacer()
            if let ui = DailyPhotos.thumb(photo) {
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
            if (c?.products ?? []).isEmpty {
                EmptyNote(symbol: "drop", text: "Засобів ще немає. Вони з’являться після імпорту файлу Daily.").listRowBackground(Color.clear)
            }
            ForEach([("face", "Обличчя · ранок і вечір"), ("body", "Тіло"), ("hands", "Руки"), ("hair", "Волосся"), ("oral", "Зуби та язик"), ("shaving", "Гоління"), ("medication", "Лікарські засоби"), ("other", "Інші засоби")], id: \.0) { group in
                let products = (c?.products ?? []).filter { ($0.category ?? "other") == group.0 }
                if !products.isEmpty { Section(group.1) {
                ForEach(products) { p in
                    NavigationLink { ProductDetail(p: p) } label: {
                        HStack(spacing: 12) {
                            if let ui = DailyPhotos.thumb(p.photo) {
                                Image(uiImage: ui).resizable().scaledToFill().frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            } else {
                                IconTile(symbol: "drop", tone: .care, size: 44, solid: false)
                            }
                            VStack(alignment: .leading, spacing: 2) {
                                Text(p.name).lineLimit(2)
                                Text(p.when ?? "").font(.caption).foregroundStyle(DailyPalette.quiet).lineLimit(1)
                            }
                            Spacer()
                            if p.off == true { Text("Вимкнено").font(.caption).foregroundStyle(DailyPalette.quiet) }
                        }
                    }
                }
                } }
            }
        }
        .navigationTitle("Мої засоби").navigationBarTitleDisplayMode(.inline)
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
                if let purpose = cur.purpose { Text(purpose).foregroundStyle(DailyPalette.quiet) }
                if let w = cur.when, !w.isEmpty { LabeledContent("Коли", value: w) }
                if let h = cur.how, !h.isEmpty { VStack(alignment: .leading, spacing: 4) { Text("Як і скільки").font(.caption).foregroundStyle(DailyPalette.quiet); Text(h) } }
                if let warning = cur.caution, !warning.isEmpty { Label(warning, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(DailyPalette.quiet) }
                if cur.confirmed == false { Label("Інструкцію не підтверджено офіційним джерелом", systemImage: "questionmark.circle").font(.footnote).foregroundStyle(DailyPalette.quiet) }
                if let s = cur.source, let url = URL(string: s), url.scheme == "https" { Link("Інструкція виробника", destination: url) }
                else if let s = cur.source, !s.isEmpty { Text(s).font(.caption).foregroundStyle(DailyPalette.quiet) }
            }
            Section {
                if cur.medication == true { Text("Нагадування вимкнені до підтвердження схеми лікарем.").font(.footnote).foregroundStyle(DailyPalette.quiet) }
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

struct MealSafetyView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let i = model.engine.mealInfo()
        List {
            if let w = i?.weigh, !w.isEmpty { Section("Зважування") { Text(w) } }
            Section("Безпека") { ForEach(i?.safety ?? [], id: \.self) { Text($0) } }
            if let s = i?.source { Section { Text(s).font(.caption).foregroundStyle(DailyPalette.quiet) } }
        }
        .navigationTitle("Зберігання").navigationBarTitleDisplayMode(.inline)
    }
}

struct ShopView: View {
    @EnvironmentObject var model: AppModel
    @State private var confirm = false
    var body: some View {
        let _ = model.tick
        let items = model.engine.shop()?.items ?? []
        let open = items.filter { !$0.bought && !$0.have }, home = items.filter { !$0.bought && $0.have }, bought = items.filter(\.bought)
        List {
            if !items.isEmpty {
                Section {
                    HStack(spacing: 14) {
                        ZStack {
                            ProgressRing(value: Double(items.count - open.count) / Double(items.count), line: 7, color: DailyTone.home.color)
                            Image(systemName: open.isEmpty ? "checkmark" : "cart").font(.headline).foregroundStyle(DailyTone.home.color)
                        }
                        .frame(width: 56, height: 56)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(open.isEmpty ? "Усе куплено" : "Залишилося купити: \(open.count)").font(.headline.monospacedDigit())
                            Text("Куплено \(bought.count) · є вдома \(home.count) · усього \(items.count)").font(.footnote.monospacedDigit()).foregroundStyle(DailyPalette.quiet)
                        }
                    }
                    .padding(.vertical, 4)
                    .accessibilityElement(children: .combine)
                }
            }
            if !open.isEmpty { Section { ForEach(open) { row($0) } } header: { Text("Купити") } footer: { Text("Дотик — куплено. Потягни рядок ліворуч, якщо продукт уже є вдома.") } }
            if !home.isEmpty { Section("Є вдома") { ForEach(home) { row($0) } } }
            if !bought.isEmpty { Section("Куплено") { ForEach(bought) { row($0) } } }
            Section { Button("Почати новий тиждень", role: .destructive) { confirm = true } }
        }
        .navigationTitle("Покупки").navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Зняти всі позначки «куплено» й «є вдома»?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Почати новий тиждень", role: .destructive) { model.engine.shopReset(); model.changed("Список скинуто") }
        }
    }

    private func row(_ it: VShopItem) -> some View {
        Button { model.engine.shopMark(it.id, it.have && !it.bought ? "have" : "bought"); model.changed() } label: {
            HStack(spacing: 12) {
                Image(systemName: it.bought ? "checkmark.circle.fill" : it.have ? "house.circle.fill" : "circle").font(.title3).foregroundStyle(it.bought || it.have ? DailyTone.home.color : DailyPalette.quiet)
                VStack(alignment: .leading, spacing: 1) {
                    Text(it.text).strikethrough(it.bought, color: .secondary).foregroundStyle(it.bought ? DailyPalette.quiet : Color.primary)
                    if !it.es.isEmpty { Text(it.es).font(.footnote).foregroundStyle(DailyPalette.quiet) }
                }
                Spacer(minLength: 0)
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .contextMenu { Button(it.have ? "Немає вдома" : "Є вдома", systemImage: "house") { model.engine.shopMark(it.id, "have"); model.changed() } }
        .swipeActions { Button(it.have ? "Немає" : "Є вдома") { model.engine.shopMark(it.id, "have"); model.changed() }.tint(DailyTone.home.color) }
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
                if let g = c["group"] as? String, !g.isEmpty { Text(g).foregroundStyle(DailyPalette.quiet) }
            }
            ForEach([1, 2, 3, 4, 5], id: \.self) { d in
                let L = lessons[String(d)] as? [[String: Any]] ?? []
                Section(weekdayNames[d]) {
                    ForEach(Array(L.enumerated()), id: \.offset) { _, l in
                        HStack {
                            Text((l["s"] as? String ?? "") + "–" + (l["e"] as? String ?? "")).font(.subheadline.monospacedDigit()).foregroundStyle(DailyPalette.quiet)
                            let code = l["name"] as? String ?? ""
                            VStack(alignment: .leading) { Text(code).font(.subheadline.weight(.medium)); if let n = names[code] { Text(n).font(.caption).foregroundStyle(DailyPalette.quiet) } }
                        }
                    }
                    NavigationLink("Редагувати уроки") { CollegeDayEditor(day: d) }
                }
            }
            if let s = c["source"] as? String { Section { Text(s).font(.caption).foregroundStyle(DailyPalette.quiet) } }
        }
        .navigationTitle("Коледж").navigationBarTitleDisplayMode(.inline)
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
        .navigationTitle(weekdayNames[day]).navigationBarTitleDisplayMode(.inline)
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
    @State private var key = DailyFormat.key(DailyClock.now)
    var body: some View {
        let _ = model.tick
        let d = model.engine.day(key)
        let legs = (d?.blocks ?? []).filter { !$0.steps.isEmpty }
        List {
            Section {
                DatePicker("День", selection: Binding(get: { DailyFormat.date(key) }, set: { key = DailyFormat.key($0) }), displayedComponents: .date)
            }
            if legs.isEmpty { Section { Text("Цього дня поїздок до коледжу немає.").foregroundStyle(DailyPalette.quiet) } }
            ForEach(legs) { b in
                Section(b.title) {
                    ForEach(Array(b.steps.enumerated()), id: \.offset) { _, s in LegRow(s: s) }
                }
            }
            if let w = d?.warn, !w.isEmpty { Section { ForEach(w, id: \.self) { Label($0, systemImage: "exclamationmark.triangle").font(.footnote) } } }
            Section {
                let checked = model.engine.string("transport.checked")
                Text("Розклад збережено в застосунку" + (checked.isEmpty ? "" : ", перевірено " + DailyFormat.fullDate(checked)) + ". Daily не отримує дані про затримки й не працює з мережею.")
                    .font(.footnote).foregroundStyle(DailyPalette.quiet)
                NavigationLink("Час удома після коледжу") { HomeByEditor() }
                NavigationLink("Виправити час виходу") { LeaveFixEditor() }
                Stepper("Бажаний запас до уроку: \(model.engine.int("transport.spareCollege")) хв", value: Binding(get: { model.engine.int("transport.spareCollege") }, set: { model.set("transport.spareCollege", $0) }), in: 1...30)
                Toggle("Завжди обирати рейс із запасом", isOn: Binding(get: { model.engine.bool("transport.preferBuffer") }, set: { model.set("transport.preferBuffer", $0) }))
            }
        }
        .navigationTitle("Транспорт").navigationBarTitleDisplayMode(.inline)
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
        .navigationTitle("Вдома після коледжу").navigationBarTitleDisplayMode(.inline)
    }
}

/// Канікули або практика мають власні години: показуємо найближчі сім днів, перш ніж звичайний тиждень.
/// kind: gym, spanish або chores (закупи й заготовки).
struct ActiveSessions: View {
    @EnvironmentObject var model: AppModel
    let kind: String
    let mode: VMode

    private struct Row: Identifiable { let id: String; let day: String; let note: String; let time: String }
    /// Рядки беруться з готових днів, тому збігаються з «Календарем», віджетом і нагадуваннями.
    private var rows: [Row] {
        let ids = kind == "chores" ? ["shopping", "mealprep"] : [kind]
        var out: [Row] = []
        for n in 0..<7 {
            let key = shiftKey(model.todayKey, n)
            if !mode.to.isEmpty && key > mode.to { break }
            for b in model.engine.day(key)?.blocks ?? [] where ids.contains(b.id) && b.st != "cancelled" && b.st != "skipped" {
                let end = b.isDone || b.planEnd <= 0 ? b.e : b.planEnd
                out.append(Row(id: key + b.id, day: DailyFormat.title(DailyFormat.date(key)), note: kind == "spanish" ? "" : b.title,
                               time: DailyFormat.hmMin(Int(b.s)) + "–" + DailyFormat.hmMin(Int(end))))
            }
        }
        return out
    }

    var body: some View {
        let list = rows
        Section {
            if list.isEmpty { Text(kind == "gym" ? "Найближчими днями тренувань немає." : kind == "spanish" ? "Найближчими днями уроків немає." : "Найближчими днями закупів і заготовок немає.").foregroundStyle(DailyPalette.quiet) }
            ForEach(list) { r in
                LabeledContent {
                    Text(r.time).fontWeight(.semibold).foregroundStyle(Color.primary).monospacedDigit()
                } label: {
                    Text(r.day)
                    if !r.note.isEmpty { Text(r.note).font(.footnote).foregroundStyle(DailyPalette.quiet) }
                }
            }
            if mode.kind == "vacation" {
                NavigationLink("Змінити для цих канікул") { PeriodScreen(from: mode.from) }
            } else {
                NavigationLink("Змінити розклад практики") { WorkView() }
            }
        } header: { Text("Зараз: " + mode.name) } footer: { Text("Діє сам, " + DailyModeText.range(mode.from, mode.to) + ".") }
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
            if let m = model.engine.mode(), m.kind == "vacation" || m.kind == "work" { ActiveSessions(kind: kind, mode: m) }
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
                                LabeledContent("Назва") { NameField(name: v.count > 2 ? v[2] : "") { if model.engine.value(kind + ".sessions." + k) is [String] { model.set(kind + ".sessions." + k + ".2", $0) } } }
                                Text("Тривалість " + DailyFormat.dur(DailyFormat.minutes(v[1]) - DailyFormat.minutes(v[0]))).font(.caption).foregroundStyle(DailyPalette.quiet)
                            }
                        }
                    }
                }
            } header: { Text("Звичайний тиждень") } footer: {
                Text(kind == "gym" ? "Це звичайний тиждень. Канікули й практика мають власний час. Підходи й вага лишаються у Strong." : "Це звичайний тиждень. Канікули мають власний час уроку.")
            }
            Section {
                Toggle("Також у канікули та вихідні", isOn: Binding(get: { model.engine.bool(kind + ".onOffDays") }, set: { model.set(kind + ".onOffDays", $0) }))
                if kind == "gym" {
                    LabeledContent("Зал") { NameField(name: model.engine.string("gym.place"), hint: "Де тренуєшся") { model.set("gym.place", $0) } }
                }
                Button("Речі з собою") { showItems = true }
            }
        }
        .navigationTitle(kind == "gym" ? "Тренування" : "Іспанська").navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showItems) { StringListEditor(title: "Речі з собою", path: kind + ".items") }
    }
}
