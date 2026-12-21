import SwiftUI
import UniformTypeIdentifiers
import WidgetKit

struct SettingsScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var exporting = false
    @State private var importing = false
    @State private var confirmReset = false
    @State private var exportDoc = JSONDoc(text: "")

    var body: some View {
        NavigationStack {
            let _ = model.tick
            Form {
                Section {
                    Label(model.engine.hasPersonalData ? "Персональний розклад активний" : "Потрібен персональний розклад", systemImage: model.engine.hasPersonalData ? "checkmark.circle.fill" : "exclamationmark.circle.fill")
                        .foregroundStyle(model.engine.hasPersonalData ? DailyPalette.accent : .orange)
                    Button { importing = true } label: { Label("Імпортувати особисті дані", systemImage: "square.and.arrow.down") }
                    Button { exportDoc = JSONDoc(text: model.engine.exportText()); exporting = true } label: { Label("Експорт резервної копії (JSON)", systemImage: "square.and.arrow.up") }
                } header: { Text("Мій профіль") } footer: {
                    if !model.engine.hasPersonalData { Text("Поки дані не імпортовано, персональні сповіщення та віджет вимкнені.") }
                }
                if model.engine.hasPersonalData {
                Section("Розклад") {
                    NavigationLink { WakeSleepEditor() } label: { Label("Підйом і сон", systemImage: "alarm") }
                    NavigationLink { SessionsView(kind: "spanish") } label: { Label("Іспанська", systemImage: "character.book.closed") }
                    NavigationLink { SessionsView(kind: "gym") } label: { Label("Тренування", systemImage: "dumbbell") }
                    if model.engine.work() != nil { NavigationLink { WorkView() } label: { Label("Практика", systemImage: "briefcase") } }
                    NavigationLink { ChoresEditor() } label: { Label("Закупи й заготовки", systemImage: "cart") }
                    NavigationLink { HomeByEditor() } label: { Label("Вдома після коледжу", systemImage: "house") }
                    NavigationLink { CollegeView() } label: { Label("Розклад коледжу", systemImage: "graduationcap") }
                    NavigationLink { VacationList() } label: { Label("Канікули та свята", systemImage: "sun.max") }
                }
                }
                Section("Нагадування") {
                    NavigationLink { NotificationSettings() } label: { Label("Сповіщення", systemImage: "bell") }
                }
                Section("Вигляд") {
                    Picker(selection: Binding(get: { model.engine.string("app.theme").isEmpty ? "system" : model.engine.string("app.theme") }, set: { model.set("app.theme", $0) })) {
                        Text("Системна").tag("system"); Text("Світла").tag("light"); Text("Темна").tag("dark")
                    } label: { Label("Тема", systemImage: "circle.lefthalf.filled") }
                    NavigationLink { WidgetSettings() } label: { Label("Віджети", systemImage: "square.grid.2x2") }
                }
                Section {
                    NavigationLink { SigningDiagnosticsView() } label: { Label("Підпис і спільне сховище", systemImage: "checkmark.shield") }
                    NavigationLink { SnapshotsView() } label: { Label("Автоматичні копії", systemImage: "clock.arrow.circlepath") }
                } header: { Text("Дані") } footer: {
                    Text(DailyShared.isShared ? "Дані зберігаються лише на цьому iPhone, спільно для застосунку та віджетів. Автокопія — щодня, 14 днів." : "Спільне сховище недоступне: перевір підпис застосунку й віджета.")
                }
                Section("Не підтверджено") {
                    ForEach(model.engine.unconfirmed(), id: \.self) { Text($0).font(.footnote) }
                }
                Section {
                    LabeledContent("Версія", value: "Daily " + DailyShared.version + " (" + (Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "") + ")")
                    LabeledContent("Часовий пояс", value: DailyFormat.tz.identifier)
                    Text("Працює без інтернету. Без аналітики, реклами, підписок і серверів.").font(.footnote).foregroundStyle(.secondary)
                    if !model.engine.loadNote.isEmpty { Text(model.engine.loadNote).font(.footnote) }
                    Button("Скинути всі дані", role: .destructive) { confirmReset = true }
                }
            }
            .navigationTitle("Налаштування")
            .fileExporter(isPresented: $exporting, document: exportDoc, contentType: .json, defaultFilename: "Daily-backup-" + model.todayKey) { r in
                if case .success = r { model.show("Копію збережено") }
            }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .plainText, .javaScript, .data]) { r in
                guard case .success(let url) = r else { return }
                let ok = url.startAccessingSecurityScopedResource(); defer { if ok { url.stopAccessingSecurityScopedResource() } }
                guard let d = try? Data(contentsOf: url), let s = String(data: d, encoding: .utf8) else { model.show("Не вдалося прочитати файл"); return }
                let res = model.engine.importText(s)
                if res?.ok == true { model.changed(res?.msg ?? "Імпортовано", persist: false) } else { model.show(res?.err ?? "Не імпортовано") }
            }
            .confirmationDialog("Скинути всі дані? Відмітки, історія і твої зміни зникнуть. Перед цим зроби експорт.", isPresented: $confirmReset, titleVisibility: .visible) {
                Button("Скинути", role: .destructive) { model.engine.resetAll(); model.changed("Дані скинуто") }
            }
        }
    }
}

struct SigningDiagnosticsView: View {
    var body: some View {
        List {
            Section {
                Label(DailyShared.isShared ? "Спільне сховище доступне" : "Спільне сховище недоступне", systemImage: DailyShared.isShared ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(DailyShared.isShared ? DailyPalette.accent : .orange)
                Text(SigningInfo.report()).font(.footnote.monospaced()).textSelection(.enabled)
            } footer: {
                Text("Це дані фактично встановлених підписів і профілів. Для роботи віджета потрібна спільна група App Group або спільна група Keychain в обох підписах.")
            }
        }
        .navigationTitle("Підпис і сховище")
    }
}

struct JSONDoc: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var text: String
    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws { text = String(data: configuration.file.regularFileContents ?? Data(), encoding: .utf8) ?? "" }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: Data(text.utf8)) }
}

struct WakeSleepEditor: View {
    @EnvironmentObject var model: AppModel
    let order = ["1", "2", "3", "4", "5", "6", "0", "off"]
    var body: some View {
        let _ = model.tick
        Form {
            Section {
                ForEach(order, id: \.self) { k in
                    let name = k == "off" ? "Канікули та свята" : weekdayNames[Int(k) ?? 0]
                    VStack(alignment: .leading, spacing: 6) {
                        Text(name).font(.subheadline.weight(.semibold))
                        DatePicker("Підйом", selection: timeBinding({ model.engine.string("week.wake." + k) }, { model.set("week.wake." + k, $0) }), displayedComponents: .hourAndMinute)
                        DatePicker("Сон", selection: timeBinding({ model.engine.string("week.bed." + k) }, { model.set("week.bed." + k, $0) }), displayedComponents: .hourAndMinute)
                    }
                }
            } footer: { Text("У навчальні дні Daily може зсунути підйом під автобус. Понеділок тримає заданий час.") }
            Section {
                Stepper("Ранкова рутина: \(model.engine.int("week.routineMin")) хв", value: Binding(get: { model.engine.int("week.routineMin") }, set: { model.set("week.routineMin", $0) }), in: 15...90, step: 5)
                Stepper("Вечірня підготовка: \(model.engine.int("week.eveningLead")) хв", value: Binding(get: { model.engine.int("week.eveningLead") }, set: { model.set("week.eveningLead", $0) }), in: 15...120, step: 5)
            }
            Section("Миття голови") {
                let days = (model.engine.value("week.hairWashDays") as? [NSNumber])?.map { $0.intValue } ?? []
                ForEach([1, 2, 3, 4, 5, 6, 0], id: \.self) { d in
                    Toggle(weekdayNames[d], isOn: Binding(get: { days.contains(d) }, set: { on in
                        var x = Set(days); if on { x.insert(d) } else { x.remove(d) }
                        model.set("week.hairWashDays", x.sorted())
                    }))
                }
            }
            Section { Button("Повернути початковий розклад", role: .destructive) { model.engine.resetPath("week"); model.changed("Повернуто") } }
        }
        .navigationTitle("Підйом і сон")
    }
}

struct VacationList: View {
    @EnvironmentObject var model: AppModel
    @State private var adding = false
    var body: some View {
        let _ = model.tick
        let off = model.engine.value("calendar.off") as? [[String: Any]] ?? []
        List {
            ForEach(Array(off.enumerated()), id: \.offset) { _, o in
                let from = o["from"] as? String ?? "", to = o["to"] as? String ?? "", name = o["name"] as? String ?? "", kind = o["kind"] as? String ?? ""
                VStack(alignment: .leading) {
                    Text(name)
                    Text(from == to ? from : from + " – " + to).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                }
                .swipeActions {
                    if kind == "vacation" {
                        Button("Видалити", role: .destructive) { model.engine.setOff(from: from, to: to, name: name, remove: true); model.changed() }
                    }
                }
            }
        }
        .navigationTitle("Канікули та свята")
        .toolbar { Button { adding = true } label: { Image(systemName: "plus") } }
        .sheet(isPresented: $adding) { VacationEditor(from: model.todayKey) }
    }
}

struct NotificationSettings: View {
    @EnvironmentObject var model: AppModel
    @State private var pending = 0
    @State private var allowed = true

    let cats: [(String, String)] = [("wake", "Пробудження"), ("care", "Догляд і рутини"), ("meal", "Їжа"), ("leave", "Час виходити"), ("bus", "Транспорт"),
                                    ("lesson", "Заняття"), ("gym", "Тренування"), ("spanish", "Іспанська"), ("prep", "Підготовка"), ("shopping", "Покупки"), ("sleep", "Сон")]
    let leads: [(String, String)] = [("leadLeave", "Вихід з дому"), ("leadBus", "Автобус"), ("leadLesson", "Заняття"), ("leadSpanish", "Іспанська"), ("leadGym", "Тренування")]

    var body: some View {
        let _ = model.tick
        Form {
            if !allowed {
                Section { Text("Сповіщення вимкнені в Параметрах iOS. Увімкни їх: Параметри › Програми › Daily › Сповіщення.").font(.footnote) }
            }
            Section {
                Toggle("Сповіщення Daily", isOn: Binding(get: { model.engine.bool("notify.on") }, set: { model.set("notify.on", $0) }))
            } footer: { Text("Заплановано зараз: \(pending). Daily планує до 55 сповіщень на 5 днів і оновлює їх при кожному відкритті. Дублікатів немає: кожна справа має одне сповіщення.") }
            Section("Типи") {
                ForEach(cats.indices, id: \.self) { i in
                    let c = cats[i]
                    Toggle(c.1, isOn: Binding(get: { model.engine.bool("notify.cats." + c.0) }, set: { model.set("notify.cats." + c.0, $0) }))
                }
            }
            Section("За скільки хвилин") {
                ForEach(leads.indices, id: \.self) { i in
                    let l = leads[i]
                    Stepper("\(l.1): \(model.engine.int("notify." + l.0)) хв", value: Binding(get: { model.engine.int("notify." + l.0) }, set: { model.set("notify." + l.0, $0) }), in: 0...60)
                }
            }
            Section {
                Text("Будильник Daily не ставить і твої будильники не змінює. Сповіщення пробудження — лише нагадування; для підйому тримай звичайний будильник у Годиннику.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .navigationTitle("Сповіщення")
        .task(id: model.tick) {
            allowed = await NotificationScheduler.shared.authorized
            await NotificationScheduler.shared.sync()
            pending = await NotificationScheduler.shared.pendingCount()
        }
    }
}

struct WidgetSettings: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let _ = model.tick
        Form {
            Section {
                Stepper("Наступних справ у середньому віджеті: \(model.engine.int("app.widgetNext"))", value: Binding(get: { model.engine.int("app.widgetNext") }, set: { model.set("app.widgetNext", $0) }), in: 2...3)
                Toggle("Кнопка «Виконано» у віджеті", isOn: Binding(get: { model.engine.bool("app.widgetButton") }, set: { model.set("app.widgetButton", $0) }))
                Toggle("Live Activity: дорога, практика, коледж, тренування", isOn: Binding(get: { model.engine.bool("app.liveActivities") }, set: { model.set("app.liveActivities", $0); LiveActivityManager.shared.update() }))
            }
            Section("Як додати віджет") {
                Text("1. Затисни порожнє місце на початковому екрані › «Редагувати» › «Додати віджет».\n2. Знайди Daily і вибери розмір. Середній — 4×2.\n3. Щоб замінити Batteries, видали його: затисни › «Вилучити віджет».\n4. Для екрана блокування: затисни екран блокування › «Налаштувати» › віджети.")
                    .font(.footnote)
            }
            Section { Button("Оновити віджети зараз") { WidgetCenter.shared.reloadAllTimelines(); model.show("Віджети оновлено") } }
        }
        .navigationTitle("Віджети")
    }
}

struct SnapshotsView: View {
    @EnvironmentObject var model: AppModel
    @State private var pick: URL?
    var body: some View {
        let list = DataStore.shared.snapshotList()
        List {
            if list.isEmpty { Text("Копій ще немає").foregroundStyle(.secondary) }
            ForEach(list, id: \.self) { u in
                Button(u.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "daily-", with: "")) { pick = u }
            }
        }
        .navigationTitle("Автоматичні копії")
        .confirmationDialog("Відновити дані з цієї копії? Поточні дані буде замінено.", isPresented: Binding(get: { pick != nil }, set: { if !$0 { pick = nil } }), titleVisibility: .visible) {
            Button("Відновити", role: .destructive) {
                if let u = pick, let s = DataStore.shared.read(u) {
                    let r = model.engine.importText(s)
                    if r?.ok == true { model.changed("Відновлено", persist: false) } else { model.show(r?.err ?? "Не вдалося") }
                }
                pick = nil
            }
        }
    }
}
