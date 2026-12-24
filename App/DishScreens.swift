import SwiftUI

/// Тип їжі: назва у фільтрі та порядок у списках.
enum DishRole: String, CaseIterable {
    case breakfast, snack, lunch, dinner, evening
    var name: String {
        switch self { case .breakfast: return "Сніданки"; case .snack: return "Перекуси"; case .lunch: return "Обіди"; case .dinner: return "Вечері"; case .evening: return "Перед сном" }
    }
}

/// Однакові страви різних днів — одна картка з кількома днями.
struct DishGroup: Identifiable {
    let dish: VDish
    var days: [Int]
    var id: String { dish.id }

    static func build(_ list: [VDish]) -> [DishGroup] {
        var out: [DishGroup] = [], at: [String: Int] = [:]
        for d in list {
            let key = ([d.name] + d.ingText + d.steps).joined(separator: "|")
            if let i = at[key] {
                let known = out[i].days
                out[i].days = known + (d.days ?? []).filter { !known.contains($0) }
            } else { at[key] = out.count; out.append(DishGroup(dish: d, days: d.days ?? [])) }
        }
        return out
    }
    static func dayText(_ days: [Int]) -> String {
        let names = ["Нд", "Пн", "Вт", "Ср", "Чт", "Пт", "Сб"]
        return days.count == 7 ? "Щодня" : days.sorted { ($0 + 6) % 7 < ($1 + 6) % 7 }.map { names[$0 % 7] }.joined(separator: ", ")
    }
}

extension VDish {
    var facts: String {
        [minutes.map { DailyFormat.dur(Int($0)) }, (k?.first).map { "\(Int($0)) ккал" }].compactMap { $0 }.joined(separator: " · ")
    }
}

/// Значок страви на теплому тлі: у раціоні немає фото, тож Daily їх не вигадує.
struct DishPict: View {
    let text: String?
    var size: CGFloat = 48
    var body: some View {
        Text(text ?? "🍽️").font(.system(size: size * 0.56))
            .frame(width: size, height: size)
            .background(DailyTone.food.soft, in: RoundedRectangle(cornerRadius: size * 0.3, style: .continuous))
            .accessibilityHidden(true)
    }
}

/// Рядок страви у списках і подробицях справи.
struct DishLabel: View {
    let d: VDish
    var body: some View {
        HStack(spacing: 12) {
            DishPict(text: d.pict)
            VStack(alignment: .leading, spacing: 2) {
                Text(d.name).font(.body.weight(.medium)).foregroundStyle(Color.primary).multilineTextAlignment(.leading)
                if !d.facts.isEmpty { Text(d.facts).font(.footnote.monospacedDigit()).foregroundStyle(DailyPalette.quiet) }
            }
        }
        .padding(.vertical, 2)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Усі рецепти

struct DishListView: View {
    @EnvironmentObject var model: AppModel
    @State private var pick = ""
    @State private var query = ""
    @Environment(\.dynamicTypeSize) private var type

    /// Один рядок сітки. Рядки створюються під час прокрутки, тому сотня рецептів відкривається так само швидко, як три.
    private struct Row: Identifiable { let cells: [DishGroup]; var id: String { cells[0].id } }

    var body: some View {
        let all = model.engine.dishes()
        let q = query.trimmingCharacters(in: .whitespaces)
        let found = all.filter { matches($0, q) }
        let menu = DishGroup.build(found.filter { !($0.days ?? []).isEmpty })
        let other = DishGroup.build(found.filter { ($0.days ?? []).isEmpty })
        ScrollView {
            LazyVStack(alignment: .leading, spacing: 10) {
                ChoiceChips(items: roles, pick: $pick, tone: .food)
                if menu.isEmpty && other.isEmpty { EmptyNote(symbol: "magnifyingglass", text: "Нічого не знайдено. Спробуй іншу назву або продукт.") }
                if !menu.isEmpty { SectionTitle(text: "Меню тижня"); grid(menu) }
                if !other.isEmpty { SectionTitle(text: "Інші рецепти"); grid(other) }
            }
            .padding(.horizontal, DailySpace.edge).padding(.bottom, 32)
        }
        .background(DailyPalette.back)
        .navigationTitle("Рецепти").navigationBarTitleDisplayMode(.inline)
        .searchable(text: $query, placement: .navigationBarDrawer(displayMode: .always), prompt: "Страва або продукт")
    }

    private var roles: [(String, String)] {
        var x: [(String, String)] = [("", "Усі")]
        x += DishRole.allCases.map { ($0.rawValue, $0.name) }
        x.append(("other", "Інші"))
        return x
    }

    private func matches(_ d: VDish, _ q: String) -> Bool {
        // «Інші» — рецепти, яких немає в меню тижня: типу їжі для них у раціоні не вказано.
        if pick == "other" { if !(d.days ?? []).isEmpty { return false } } else if !pick.isEmpty && (d.role ?? "") != pick { return false }
        if q.isEmpty || d.name.localizedCaseInsensitiveContains(q) { return true }
        return d.ingText.contains { $0.localizedCaseInsensitiveContains(q) }
    }

    private func grid(_ list: [DishGroup]) -> some View {
        let n = type.isAccessibilitySize ? 1 : 2
        let rows = stride(from: 0, to: list.count, by: n).map { Row(cells: Array(list[$0..<min($0 + n, list.count)])) }
        return ForEach(rows) { r in
            EvenGrid(columns: n) { ForEach(r.cells) { g in NavigationLink { DishView(d: g.dish) } label: { DishCard(g: g) }.buttonStyle(.plain) } }
        }
    }
}

private struct DishCard: View {
    let g: DishGroup
    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text(g.dish.pict ?? "🍽️").font(.system(size: 46)).frame(maxWidth: .infinity).frame(height: 88).background(DailyTone.food.soft).accessibilityHidden(true)
            VStack(alignment: .leading, spacing: 3) {
                Text(g.dish.name).font(.subheadline.weight(.semibold)).foregroundStyle(Color.primary).multilineTextAlignment(.leading).lineLimit(3)
                if !g.dish.facts.isEmpty { Text(g.dish.facts).font(.caption.monospacedDigit()).foregroundStyle(DailyPalette.quiet) }
                if !g.days.isEmpty { Text(DishGroup.dayText(g.days)).font(.caption.weight(.semibold)).foregroundStyle(DailyTone.food.color) }
            }
            .padding(12)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(DailyPalette.surface)
        .clipShape(RoundedRectangle(cornerRadius: DailySpace.radius, style: .continuous))
        .contentShape(Rectangle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Сторінка страви

struct DishView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.dynamicTypeSize) private var type
    @ObservedObject private var store = CookStore.shared
    @State private var ready: Set<Int> = []
    @State private var cooking: VDish?
    @State private var replace = false
    let d: VDish
    var closable = false

    var body: some View {
        // Кнопка стоїть під прокруткою, а не поверх неї: розміри рахуються за один прохід.
        VStack(spacing: 0) {
        ScrollView {
            VStack(alignment: .leading, spacing: DailySpace.gap) {
                hero
                if let k = d.k, k.count >= 4, k[0] > 0 { MacroCard(k: k, note: "На порцію, за раціоном") }
                if !d.ingText.isEmpty { ingredients }
                steps
                notes
                source
            }
            .padding(.horizontal, DailySpace.edge).padding(.bottom, 24)
        }
        if !d.steps.isEmpty { start }
        }
        .background(DailyPalette.back)
        .navigationTitle(d.name).navigationBarTitleDisplayMode(.inline)
        .toolbar { if closable { ToolbarItem(placement: .cancellationAction) { Button("Закрити") { dismiss() } } } }
        .fullScreenCover(item: $cooking) { CookView(d: $0) }
        .confirmationDialog("Зараз готується «\(store.session?.name ?? "")». Почати цю страву?", isPresented: $replace, titleVisibility: .visible) {
            Button("Почати нову", role: .destructive) { store.finish(); cooking = d }
        } message: { Text("Крок і таймери попередньої страви буде скинуто.") }
    }

    private var start: some View {
        Button { if let s = store.session, s.dish != d.id { replace = true } else { cooking = d } } label: {
            Label(store.active(d) ? "Продовжити з кроку \((store.session?.step ?? 0) + 1)" : "Почати готувати", systemImage: "play.fill").frame(maxWidth: .infinity)
        }
        .buttonStyle(DailyPrimaryButtonStyle(tone: .food))
        .accessibilityIdentifier("dish.cook")
        .padding(.horizontal, DailySpace.edge).padding(.vertical, 8)
    }

    private var hero: some View {
        VStack(spacing: 10) {
            Text(d.pict ?? "🍽️").font(.system(size: 84)).accessibilityHidden(true)
            Text(d.name).font(.title2.weight(.bold)).multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true).accessibilityAddTraits(.isHeader)
            if type.isAccessibilitySize { VStack(spacing: 6) { chips } } else { HStack(spacing: 6) { chips }.lineLimit(1).minimumScaleFactor(0.7) }
        }
        .padding(.vertical, 20).padding(.horizontal, 16)
        .frame(maxWidth: .infinity)
        .background {
            let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
            shape.fill(DailyPalette.surface)
            shape.fill(LinearGradient(colors: [DailyTone.food.color.opacity(0.26), DailyTone.food.color.opacity(0.06)], startPoint: .top, endPoint: .bottom))
        }
    }

    @ViewBuilder private var chips: some View {
        if let m = d.minutes, m > 0 { Pill(text: DailyFormat.dur(Int(m)), symbol: "clock") }
        if let p = d.portions, p > 0 { Pill(text: "Порцій: \(Int(p))", symbol: "person") }
        if let w = d.days, !w.isEmpty { Pill(text: DishGroup.dayText(w), symbol: "calendar") }
    }

    private var ingredients: some View {
        VStack(alignment: .leading, spacing: DailySpace.gap) {
            HStack(alignment: .firstTextBaseline) {
                SectionTitle(text: "Інгредієнти")
                Spacer()
                if !ready.isEmpty { Text("\(ready.count) з \(d.ingText.count)").font(.subheadline.monospacedDigit()).foregroundStyle(DailyPalette.quiet) }
            }
            Card(padding: 6) {
                VStack(spacing: 0) {
                    ForEach(Array(d.ingText.enumerated()), id: \.offset) { i, x in
                        let on = ready.contains(i)
                        Button { if on { ready.remove(i) } else { ready.insert(i) } } label: {
                            HStack(spacing: 12) {
                                Image(systemName: on ? "checkmark.circle.fill" : "circle").font(.title3).foregroundStyle(on ? DailyTone.food.color : DailyPalette.quiet)
                                Text(x).strikethrough(on, color: .secondary).foregroundStyle(on ? DailyPalette.quiet : Color.primary).multilineTextAlignment(.leading)
                                Spacer(minLength: 0)
                            }
                            .padding(.horizontal, 10).frame(minHeight: 44).contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .accessibilityAddTraits(on ? .isSelected : [])
                    }
                }
            }
        }
    }

    @ViewBuilder private var steps: some View {
        SectionTitle(text: "Приготування")
        Card {
            if d.steps.isEmpty { Text("Для цієї страви кроків ще немає. Імпортуй новіший файл Daily у «Дані та копії».").foregroundStyle(DailyPalette.quiet) }
            VStack(alignment: .leading, spacing: 18) {
                ForEach(Array(d.steps.enumerated()), id: \.offset) { i, s in
                    HStack(alignment: .top, spacing: 14) {
                        Text("\(i + 1)").font(.headline.monospacedDigit()).foregroundStyle(DailyTone.food.on).frame(width: 32, height: 32).background(DailyTone.food.color, in: Circle())
                        VStack(alignment: .leading, spacing: 6) {
                            Text(DailyFormat.glue(s)).fixedSize(horizontal: false, vertical: true)
                            if d.timer(i) > 0 { Label(CookLength.text(d.timer(i)), systemImage: "timer").font(.footnote.weight(.semibold).monospacedDigit()).foregroundStyle(DailyTone.food.color) }
                        }
                        .padding(.top, 4)
                        Spacer(minLength: 0)
                    }
                    .accessibilityElement(children: .combine)
                }
            }
        }
        .accessibilityIdentifier("dish.steps")
    }

    @ViewBuilder private var notes: some View {
        let list = [("Заготовка", "calendar.badge.clock", d.prep), ("Зберігання", "refrigerator", d.store), ("Розігріти", "flame", d.heat), ("Додати свіжим", "leaf", d.fresh)].filter { !($0.2 ?? "").isEmpty }
        if !list.isEmpty {
            SectionTitle(text: "Зберігання й подача")
            Card {
                VStack(alignment: .leading, spacing: 14) {
                    ForEach(list, id: \.0) { x in
                        HStack(alignment: .top, spacing: 12) {
                            Image(systemName: x.1).font(.body.weight(.semibold)).foregroundStyle(DailyTone.food.color).frame(width: 28)
                            VStack(alignment: .leading, spacing: 1) { Text(x.0).font(.subheadline.weight(.semibold)); Text(x.2 ?? "").font(.subheadline).foregroundStyle(DailyPalette.quiet) }
                            Spacer(minLength: 0)
                        }
                        .accessibilityElement(children: .combine)
                    }
                }
            }
        }
    }

    @ViewBuilder private var source: some View {
        let x = [d.how, d.src].compactMap { $0 }.filter { !$0.isEmpty }
        if !x.isEmpty { Text(x.joined(separator: "\n")).font(.footnote).foregroundStyle(DailyPalette.quiet).padding(.horizontal, 4).padding(.top, 4) }
    }
}

enum CookLength {
    static func text(_ s: Int) -> String { s < 60 ? "\(s) с" : s % 60 == 0 ? DailyFormat.dur(s / 60) : "\(s / 60) хв \(s % 60) с" }
}

/// Калорії та Б/Ж/В: числа й смуга часток за вагою.
struct MacroCard: View {
    @Environment(\.dynamicTypeSize) private var type
    let k: [Double]
    var note = ""
    var body: some View {
        let parts: [(String, Double, DailyTone)] = [("Білки", k[1], .gym), ("Жири", k[2], .wake), ("Вуглеводи", k[3], .road)]
        let sum = max(1, k[1] + k[2] + k[3])
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    Text("\(Int(k[0]))").font(.system(.largeTitle, design: .rounded).weight(.bold).monospacedDigit())
                    Text("ккал").font(.headline).foregroundStyle(DailyPalette.quiet)
                    Spacer(minLength: 8)
                    if !note.isEmpty { Text(note).font(.caption).foregroundStyle(DailyPalette.quiet).multilineTextAlignment(.trailing) }
                }
                GeometryReader { g in
                    HStack(spacing: 3) { ForEach(parts, id: \.0) { p in Capsule().fill(p.2.color).frame(width: max(6, (g.size.width - 6) * p.1 / sum)) } }
                }
                .frame(height: 10).accessibilityHidden(true)
                if type.isAccessibilitySize {
                    VStack(alignment: .leading, spacing: 6) { ForEach(parts, id: \.0) { macro($0) } }
                } else {
                    HStack(alignment: .top, spacing: 8) { ForEach(parts, id: \.0) { column($0).frame(maxWidth: .infinity, alignment: .leading) } }
                }
            }
        }
        .accessibilityElement(children: .combine)
    }
    private func column(_ p: (String, Double, DailyTone)) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 6) { Circle().fill(p.2.color).frame(width: 9, height: 9); Text(p.0).font(.footnote).foregroundStyle(DailyPalette.quiet) }
            Text(MacroCard.fmt(p.1) + " г").font(.headline).monospacedDigit()
        }
        .lineLimit(1).minimumScaleFactor(0.8)
    }
    private func macro(_ p: (String, Double, DailyTone)) -> some View {
        HStack(spacing: 6) {
            Circle().fill(p.2.color).frame(width: 9, height: 9)
            Text(p.0).foregroundStyle(DailyPalette.quiet)
            Text(MacroCard.fmt(p.1) + " г").fontWeight(.semibold).monospacedDigit()
        }
        .font(.footnote).lineLimit(1).minimumScaleFactor(0.7)
    }
    static func fmt(_ x: Double) -> String { x == x.rounded() ? String(Int(x)) : String(format: "%.1f", locale: DailyFormat.uk, x) }
}

// MARK: - Меню тижня

struct MealsView: View {
    @EnvironmentObject var model: AppModel
    @State private var dow = DailyFormat.calendar.component(.weekday, from: DailyClock.now) - 1
    private let week: [(Int, String)] = [(1, "Пн"), (2, "Вт"), (3, "Ср"), (4, "Чт"), (5, "Пт"), (6, "Сб"), (0, "Нд")]

    var body: some View {
        let _ = model.tick
        let m = model.engine.meals(dow: dow)
        let dishes = model.engine.dishes()
        let today = model.todayKey
        let current = DailyFormat.calendar.component(.weekday, from: DailyFormat.date(today)) - 1
        let date = DailyFormat.calendar.date(byAdding: .day, value: (dow - current + 7) % 7, to: DailyFormat.date(today)) ?? DailyClock.now
        let scheduled = model.engine.day(DailyFormat.key(date))?.blocks ?? []
        // Розклад може посунути їжу: порядок на екрані — за справжнім часом.
        let menu = (m?.menu ?? []).map { meal in (meal: meal, actual: scheduled.first { $0.id == "meal-" + meal.id }) }
            .sorted { ($0.actual.map { Int($0.s) } ?? DailyFormat.minutes($0.meal.t)) < ($1.actual.map { Int($0.s) } ?? DailyFormat.minutes($1.meal.t)) }
        ScrollView {
            VStack(alignment: .leading, spacing: DailySpace.gap) {
                ChoiceChips(items: week, pick: $dow, tone: .food)
                Text(DailyFormat.title(date)).font(.title2.weight(.bold)).accessibilityAddTraits(.isHeader)
                if let t = m?.total, t.count >= 4, t[0] > 0 { MacroCard(k: t, note: "За день, за раціоном") }
                ForEach(menu, id: \.meal.id) { meal, actual in
                    MealCard(meal: meal, actual: actual, dishes: meal.dishes.compactMap { id in dishes.first { $0.id == id } })
                }
                if let n = m?.note, !n.isEmpty { Text(n).font(.footnote).foregroundStyle(DailyPalette.quiet).padding(.horizontal, 4) }
                TileGrid {
                    NavigationLink { DishListView() } label: { SectionTile(title: "Усі рецепти", symbol: "frying.pan", tone: .food, note: "Страв: \(dishes.count)") }.buttonStyle(.plain)
                    NavigationLink { MealSafetyView() } label: { SectionTile(title: "Зберігання та безпека", symbol: "thermometer.snowflake", tone: .road) }.buttonStyle(.plain)
                }
                .padding(.top, 6)
            }
            .padding(.horizontal, DailySpace.edge).padding(.bottom, 32)
        }
        .background(DailyPalette.back)
        .navigationTitle("Меню тижня").navigationBarTitleDisplayMode(.inline)
    }
}

/// Одна їжа: час, страва, склад. Дотик до страви відкриває рецепт.
private struct MealCard: View {
    let meal: VMeal
    let actual: VBlock?
    let dishes: [VDish]
    var body: some View {
        let time = actual.map { DailyFormat.hmMin(Int($0.s)) } ?? meal.t
        Card {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Text(time).font(.headline.monospacedDigit()).foregroundStyle(DailyTone.food.color)
                    if let k = meal.kcal, k > 0 { Text("\(Int(k)) ккал").font(.subheadline.monospacedDigit()).foregroundStyle(DailyPalette.quiet) }
                    Spacer(minLength: 0)
                    if meal.go { Label("З собою", systemImage: "bag").font(.footnote.weight(.semibold)).foregroundStyle(DailyTone.road.color) }
                }
                if dishes.isEmpty { Text(meal.title).font(.headline) }
                ForEach(dishes) { d in
                    NavigationLink { DishView(d: d) } label: {
                        HStack { DishLabel(d: d); Spacer(minLength: 6); Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary).accessibilityHidden(true) }.contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
                if !meal.rows.isEmpty { Text(meal.rows.joined(separator: " · ")).font(.footnote).foregroundStyle(DailyPalette.quiet).fixedSize(horizontal: false, vertical: true) }
                if !meal.pdfT.isEmpty, time != meal.pdfT { Text("У раціоні \(meal.pdfT), час зсунуто за розкладом").font(.caption.monospacedDigit()).foregroundStyle(DailyPalette.quiet) }
            }
        }
    }
}
