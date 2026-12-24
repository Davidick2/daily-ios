import SwiftUI

/// Канікули та свята: діапазони дат, шаблон кожного періоду, повторне використання шаблону.
struct RangesScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var editing: VRange?
    @State private var adding = false

    var body: some View {
        let _ = model.tick
        let all = model.engine.ranges(), today = model.todayKey
        let vac = all.filter { $0.kind == "vacation" }, days = all.filter { $0.kind != "vacation" }
        List {
            section("Канікули", vac.filter { $0.to >= today }, "Канікул попереду немає")
            section("Свята й окремі вихідні", days.filter { $0.to >= today }, "")
            let past = all.filter { $0.to < today }
            if !past.isEmpty { Section { DisclosureGroup("Минулі (\(past.count))") { ForEach(past) { row($0) } } } }
            let templates = model.engine.templates()
            if !templates.isEmpty {
                Section {
                    ForEach(templates) { t in
                        VStack(alignment: .leading, spacing: 2) {
                            Text(t.name)
                            Text("Підйом \(t.wake), сон \(t.bed)" + (t.def ? " · типовий для нових канікул" : "")).font(.footnote.monospacedDigit()).foregroundStyle(DailyPalette.quiet)
                        }
                        .swipeActions {
                            Button("Копія") { let r = model.engine.copyTemplate(t.id, name: t.name + " · копія"); model.finish(r, "Копію створено") }
                            if !t.def { Button("Типовий") { model.set("offDefault", t.id) }.tint(DailyPalette.accent) }
                        }
                    }
                } header: { Text("Шаблони") } footer: { Text("Потягни шаблон ліворуч, щоб зробити копію або обрати типовий. Дати не повторюються щороку, разові винятки не переносяться.") }
            }
        }
        .navigationTitle("Канікули та свята").navigationBarTitleDisplayMode(.inline)
        .toolbar { Button("Додати період", systemImage: "plus") { adding = true } }
        .sheet(isPresented: $adding) { RangeEditor(range: nil, start: today) }
        .sheet(item: $editing) { RangeEditor(range: $0, start: $0.from) }
    }

    @ViewBuilder private func section(_ title: String, _ list: [VRange], _ empty: String) -> some View {
        if !list.isEmpty || !empty.isEmpty {
            Section(title) {
                if list.isEmpty { Text(empty).foregroundStyle(DailyPalette.quiet) }
                ForEach(list) { row($0) }
            }
        }
    }

    /// Канікули з шаблоном мають власний екран із годинами, решта — лише дати й назву.
    @ViewBuilder private func row(_ r: VRange) -> some View {
        if r.kind == "vacation" && !r.tpl.isEmpty && r.to >= model.todayKey {
            NavigationLink { PeriodScreen(from: r.from) } label: { label(r) }
        } else {
            Button { editing = r } label: {
                HStack {
                    label(r)
                    Image(systemName: "chevron.right").font(.footnote.weight(.semibold)).foregroundStyle(.tertiary).accessibilityHidden(true)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
    }
    private func label(_ r: VRange) -> some View {
        HStack {
            VStack(alignment: .leading, spacing: 3) {
                Text(r.name).font(.body.weight(.medium))
                Text(DailyModeText.range(r.from, r.to)).font(.footnote.monospacedDigit()).foregroundStyle(DailyPalette.quiet)
                if !r.tplName.isEmpty { Text("Шаблон «\(r.tplName)»" + (r.changed ? " · є власні години" : "")).font(.footnote).foregroundStyle(DailyPalette.accent) }
                else if !r.suggest.isEmpty { Text("Можна застосувати шаблон канікул").font(.footnote).foregroundStyle(DailyPalette.accent) }
            }
            Spacer()
            if r.from <= model.todayKey && model.todayKey <= r.to { Pill(text: "Зараз", strong: true) }
        }
    }
}

struct RangeEditor: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let range: VRange?
    /// Після збереження: перший день періоду, після видалення — nil.
    let saved: (String?) -> Void
    @State private var from: Date
    @State private var to: Date
    @State private var name: String
    @State private var tpl: String?
    @State private var confirm = false

    init(range: VRange?, start: String, saved: @escaping (String?) -> Void = { _ in }) {
        self.range = range; self.saved = saved
        _from = State(initialValue: DailyFormat.date(range?.from ?? start))
        _to = State(initialValue: DailyFormat.date(range?.to ?? start))
        _name = State(initialValue: range?.name ?? "Канікули")
        _tpl = State(initialValue: range.map { $0.tpl.isEmpty ? $0.suggest : $0.tpl })
    }

    var body: some View {
        let templates = model.engine.templates()
        let chosen = tpl ?? templates.first(where: \.def)?.id ?? ""
        let vacation = range == nil || range?.kind == "vacation"
        let count = (DailyFormat.calendar.dateComponents([.day], from: from, to: to).day ?? 0) + 1
        NavigationStack {
            Form {
                Section {
                    TextField("Назва", text: $name)
                    DatePicker("Перший день", selection: $from, displayedComponents: .date)
                    DatePicker("Останній день", selection: $to, in: from..., displayedComponents: .date)
                    if count > 0 { LabeledContent("Днів", value: String(count)) }
                }
                if vacation {
                    Section {
                        Picker("Розпорядок", selection: Binding(get: { chosen }, set: { tpl = $0 })) {
                            ForEach(templates) { Text($0.name + " · " + $0.wake).tag($0.id) }
                            Text("Без шаблону").tag("")
                        }
                    } footer: {
                        Text(chosen.isEmpty ? "Дні йдуть за розкладом вихідного: без коледжу й дороги." : "Години шаблону діють з 00:00 першого дня до кінця останнього. Потім Daily сам повертає твій звичайний режим. Сон, заняття, закупи й заготовки цього періоду змінюються на його екрані.")
                    }
                }
                if range != nil {
                    Section { Button("Прибрати цей період", role: .destructive) { confirm = true } } footer: { Text("Відмітки й історія за ці дні залишаться.") }
                }
            }
            .navigationTitle(range == nil ? "Новий період" : "Період").navigationBarTitleDisplayMode(.inline)
            .onChange(of: from) { if to < from { to = from } }
            .confirmationDialog("Прибрати «\(name)»? Ці дні повернуться до звичайного режиму.", isPresented: $confirm, titleVisibility: .visible) {
                Button("Прибрати", role: .destructive) { if let r = range, model.finish(model.engine.setOff(from: r.from, to: r.to, name: r.name, old: r, remove: true), "Період прибрано") { saved(nil); dismiss() } }
            }
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Скасувати") { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Зберегти") {
                        let r = model.engine.setOff(from: DailyFormat.key(from), to: DailyFormat.key(to), name: name.trimmingCharacters(in: .whitespaces), tpl: vacation ? chosen : nil, old: range)
                        if model.finish(r, "Збережено") { saved(DailyFormat.key(from)); dismiss() }
                    }
                    .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
        }
    }
}

/// Після імпорту: поля, які змінили й ти, і оновлення. Діє твій варіант, доки не вибереш інакше.
struct ConflictSheet: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(model.conflicts) { c in
                        VStack(alignment: .leading, spacing: 8) {
                            Text(c.title).font(.headline)
                            Text("У тебе: " + c.mine).font(.subheadline)
                            Text("В оновленні: " + c.plan).font(.subheadline).foregroundStyle(DailyPalette.quiet)
                            HStack(spacing: 8) {
                                Button { drop(c) } label: { Text("Залишити моє").frame(maxWidth: .infinity) }
                                Button { if model.finish(model.engine.resetPath(c.path), "Взято з оновлення") { drop(c) } } label: { Text("Взяти нове").frame(maxWidth: .infinity) }
                            }
                            .buttonStyle(DailySecondaryButtonStyle())
                        }
                        .padding(.vertical, 6)
                    }
                } footer: { Text("Зараз діють твої значення. Якщо закрити вікно, вони залишаться.") }
            }
            .navigationTitle("Твої зміни й оновлення").navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { model.conflicts = [] } } }
        }
    }
    private func drop(_ c: VConflict) { model.conflicts.removeAll { $0.id == c.id } }
}