import SwiftUI
import UniformTypeIdentifiers
import WidgetKit

struct SettingsScreen: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        let _ = model.tick
        NavigationStack {
            Form {
                if let end = SigningTerm.soon(model.now) { Section { SigningNotice(end: end).padding(.vertical, 4) } }
                if model.engine.hasPersonalData {
                    if let m = model.engine.mode() { Section { ModeSummary(m: m) } }
                    Section("Розклад") {
                        NavigationLink { SleepScreen(start: model.todayKey) } label: { RowLabel(title: "Підйом і сон", symbol: "alarm", note: sleepNote, tone: .sleep) }
                        NavigationLink { RangesScreen() } label: { RowLabel(title: "Канікули та свята", symbol: "sun.max", note: rangeNote, tone: .wake) }
                        if let w = model.engine.work() { NavigationLink { WorkView() } label: { RowLabel(title: "Практика", symbol: "briefcase", note: DailyModeText.range(w.from, w.to), tone: .work) } }
                        NavigationLink { CollegeView() } label: { RowLabel(title: "Коледж", symbol: "graduationcap", tone: .study) }
                        NavigationLink { SessionsView(kind: "spanish") } label: { RowLabel(title: "Іспанська", symbol: "character.book.closed", tone: .study) }
                        NavigationLink { SessionsView(kind: "gym") } label: { RowLabel(title: "Тренування", symbol: "dumbbell", tone: .gym) }
                        NavigationLink { ChoresEditor() } label: { RowLabel(title: "Закупи й заготовки", symbol: "cart", tone: .home) }
                        NavigationLink { HomeByEditor() } label: { RowLabel(title: "Вдома після коледжу", symbol: "house", tone: .road) }
                    }
                } else {
                    Section { Text("Імпортуй свій розклад, щоб увімкнути календар, нагадування та віджети.").foregroundStyle(DailyPalette.quiet); ImportButton() }
                }
                Section("Нагадування й вигляд") {
                    NavigationLink { NotificationSettings() } label: { RowLabel(title: "Сповіщення", symbol: "bell", note: model.engine.bool("notify.on") ? "" : "вимкнено", tone: .gym) }
                    NavigationLink { WidgetSettings() } label: { RowLabel(title: "Віджети й Live Activity", symbol: "square.grid.2x2", tone: .care) }
                    Picker(selection: Binding(get: { model.engine.string("app.theme").isEmpty ? "system" : model.engine.string("app.theme") }, set: { model.set("app.theme", $0) })) {
                        Text("Як у системі").tag("system"); Text("Світла").tag("light"); Text("Темна").tag("dark")
                    } label: { RowLabel(title: "Тема", symbol: "circle.lefthalf.filled", tone: .sleep) }
                }
                Section {
                    NavigationLink { DataScreen() } label: { RowLabel(title: "Дані та копії", symbol: "externaldrive", tone: .road) }
                    NavigationLink { DiagnosticsScreen() } label: { RowLabel(title: "Діагностика", symbol: "stethoscope", note: model.engine.loadNote, tone: .free) }
                } footer: {
                    Text(about)
                }
            }
            .navigationTitle("Налаштування")
            .navigationBarTitleDisplayMode(.large)
        }
    }

    private var about: String {
        let build = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? ""
        let term = SigningTerm.end.map { "Підпис діє до \(SigningTerm.text($0)). " } ?? ""
        return "Daily \(DailyShared.version) (\(build)). \(term)Працює без інтернету, без аналітики й реклами."
    }
    private var sleepNote: String { model.engine.sleep(model.todayKey).map { "Сьогодні сон о \($0.bed), завтра підйом о \($0.nextWake)" } ?? "" }
    private var rangeNote: String {
        guard let r = model.engine.ranges().first(where: { $0.to >= model.todayKey }) else { return "" }
        return r.name + ", " + DailyModeText.range(r.from, r.to)
    }
}

/// Активний режим, його дати й найближча зміна розкладу.
struct ModeSummary: View {
    let m: VMode
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 12) {
                IconTile(symbol: DailyModeText.symbol(m.kind), tone: DailyModeText.tone(m.kind), size: 44)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Активний режим").font(.subheadline.weight(.semibold)).foregroundStyle(DailyModeText.tone(m.kind).color)
                    Text(m.name).font(.title3.weight(.bold))
                }
            }
            let r = DailyModeText.range(m.from, m.to)
            if !r.isEmpty { Text(r + (m.tpl.isEmpty ? "" : " · шаблон «" + m.tpl + "»")).font(.subheadline.monospacedDigit()).foregroundStyle(DailyPalette.quiet) }
            if !m.nextKey.isEmpty { Text(DailyModeText.next(m)).font(.subheadline.monospacedDigit()).padding(.top, 4); Text("Режим перемкнеться сам о 00:00.").font(.footnote).foregroundStyle(DailyPalette.quiet) }
        }
        .padding(.vertical, 6)
        .accessibilityElement(children: .combine)
    }
}

/// Імпорт файлу Daily: перевірка, резервна копія, розбіжності з власними змінами.
struct ImportButton: View {
    @EnvironmentObject var model: AppModel
    @State private var importing = false
    @State private var error: String?
    var body: some View {
        Button { importing = true } label: { RowLabel(title: "Імпортувати файл Daily", symbol: "square.and.arrow.down") }
            .fileImporter(isPresented: $importing, allowedContentTypes: [.json, .plainText, .data]) { r in
                guard case .success(let url) = r else { return }
                let ok = url.startAccessingSecurityScopedResource(); defer { if ok { url.stopAccessingSecurityScopedResource() } }
                guard let d = try? Data(contentsOf: url), let s = String(data: d, encoding: .utf8) else { error = "Файл не вдалося прочитати."; return }
                let res = model.engine.importText(s)
                if res?.ok == true { model.changed(res?.msg ?? "Імпортовано", persist: false); model.conflicts = res?.conflicts ?? [] }
                else { error = res?.err ?? "Файл не схожий на дані Daily." }
            }
            .alert("Дані не імпортовано", isPresented: Binding(get: { error != nil }, set: { if !$0 { error = nil } }), presenting: error) { _ in Button("Зрозуміло", role: .cancel) {} } message: { Text($0 + " Попередні дані залишилися без змін.") }
    }
}

struct DataScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var exporting = false
    @State private var confirmReset = false
    @State private var exportDoc = JSONDoc(text: "")
    var body: some View {
        let _ = model.tick
        Form {
            Section {
                ImportButton()
                Button { exportDoc = JSONDoc(text: model.engine.exportText()); exporting = true } label: { RowLabel(title: "Експорт повної копії", symbol: "square.and.arrow.up", tone: .road) }
                NavigationLink { SnapshotsView() } label: { RowLabel(title: "Автоматичні копії", symbol: "clock.arrow.circlepath", tone: .free) }
            } footer: { Text("Перед імпортом Daily сам робить копію. Оновлення розкладу зберігає відмітки, фото, покупки й твої зміни.") }
            let unconfirmed = model.engine.unconfirmed()
            if !unconfirmed.isEmpty {
                Section {
                    ForEach(unconfirmed, id: \.self) { x in
                        Text(x).font(.footnote).swipeActions { Button("Уточнено") { model.finish(model.engine.set("unconfirmed", unconfirmed.filter { $0 != x }), "Прибрано зі списку") }.tint(DailyPalette.accent) }
                    }
                } header: { Text("Потребує підтвердження") } footer: { Text("Коли питання вирішено, потягни рядок ліворуч. На розклад це не впливає.") }
            }
            Section { Button("Скинути всі дані", role: .destructive) { confirmReset = true } } footer: { Text("Відмітки, історія й твої зміни зникнуть. Імпортований розклад залишиться.") }
        }
        .navigationTitle("Дані та копії").navigationBarTitleDisplayMode(.inline)
        .fileExporter(isPresented: $exporting, document: exportDoc, contentType: .json, defaultFilename: "Daily-backup-" + model.todayKey) { r in
            if case .success = r { model.show("Копію збережено") }
        }
        .confirmationDialog("Скинути відмітки, історію та зміни? Перед цим зроби експорт.", isPresented: $confirmReset, titleVisibility: .visible) {
            Button("Скинути", role: .destructive) { model.engine.resetAll(); model.changed("Дані скинуто") }
        }
    }
}

struct DiagnosticsScreen: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let _ = model.tick, p = DailyPerf.shared
        Form {
            Section("Стан") {
                LabeledContent("Спільне сховище", value: DailyShared.isShared ? "доступне" : "недоступне")
                LabeledContent("Часовий пояс", value: DailyFormat.tz.identifier)
                if !model.engine.loadNote.isEmpty { Text(model.engine.loadNote).font(.footnote) }
                NavigationLink("Підпис і сховище") { SigningDiagnosticsView() }
            }
            Section {
                LabeledContent("Запуск до готового екрана", value: "\(p.launchMs) мс")
                LabeledContent("Побудов дня", value: "\(model.engine.builds)")
                LabeledContent("Звернень до рушія", value: "\(p.calls)")
                LabeledContent("Готових відповідей із пам'яті", value: "\(p.hits)")
                LabeledContent("Записів файла", value: "\(p.writes)")
                LabeledContent("Оновлень віджетів", value: "\(p.widgetReloads)")
            } header: { Text("Робота з моменту запуску") } footer: { Text("Лічильники живуть лише в пам'яті й нікуди не надсилаються.") }
        }
        .navigationTitle("Діагностика").navigationBarTitleDisplayMode(.inline)
    }
}

struct SigningDiagnosticsView: View {
    var body: some View {
        List {
            if let end = SigningTerm.end {
                Section { ValueRow(title: "Підпис діє до", value: SigningTerm.text(end)) } footer: {
                    Text("З безкоштовним Apple ID підпис діє 7 днів, потім iOS не відкриває Daily, доки його не оновлено. Нагадування прийдуть за два дні й за день до кінця. Дані при оновленні залишаються.")
                }
            }
            Section {
                Label(DailyShared.isShared ? "Спільне сховище доступне" : "Спільне сховище недоступне", systemImage: DailyShared.isShared ? "checkmark.circle.fill" : "exclamationmark.triangle.fill")
                    .foregroundStyle(DailyShared.isShared ? DailyPalette.accent : .orange)
                Text(SigningInfo.report()).font(.footnote.monospaced()).textSelection(.enabled)
            } footer: {
                Text("Це дані фактично встановлених підписів і профілів. Для роботи віджета потрібна спільна група App Group або спільна група Keychain в обох підписах.")
            }
        }
        .navigationTitle("Підпис і сховище").navigationBarTitleDisplayMode(.inline)
    }
}

struct JSONDoc: FileDocument {
    static var readableContentTypes: [UTType] { [.json] }
    var text: String
    init(text: String) { self.text = text }
    init(configuration: ReadConfiguration) throws { text = String(data: configuration.file.regularFileContents ?? Data(), encoding: .utf8) ?? "" }
    func fileWrapper(configuration: WriteConfiguration) throws -> FileWrapper { FileWrapper(regularFileWithContents: Data(text.utf8)) }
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
        let h = model.engine.horizon(days: NotificationScheduler.days, max: NotificationScheduler.limit)
        Form {
            if !allowed {
                Section { Label("Сповіщення вимкнено в iOS. Увімкни їх у Параметрах: Програми › Daily › Сповіщення.", systemImage: "bell.slash").font(.subheadline) }
            }
            Section { Toggle("Сповіщення Daily", isOn: Binding(get: { model.engine.bool("notify.on") }, set: { model.set("notify.on", $0) })) }
            if let h, allowed, model.engine.bool("notify.on") {
                Section {
                    ValueRow(title: "Усі нагадування", value: "до " + DailyFormat.dayMonth(DailyFormat.date(h.all)))
                    ValueRow(title: "Виходи, заняття, питання", value: "до " + DailyFormat.dayMonth(DailyFormat.date(h.important)))
                    ValueRow(title: "Стоїть у черзі iOS", value: "\(pending)")
                } header: { Text("Заплановано наперед") } footer: {
                    Text("iOS дозволяє програмі не більше 64 нагадувань у черзі. Важливі плануються першими, решта заповнює найближчі дні. Відкрий Daily до цієї дати, щоб черга продовжилася. Сам розклад у застосунку працює на будь-яку дату без інтернету.")
                }
            }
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
                Text("Daily не ставить будильників і не змінює твої. Нагадування про підйом — лише сповіщення: для підйому тримай будильник у Годиннику.").font(.footnote).foregroundStyle(DailyPalette.quiet)
            }
        }
        .navigationTitle("Сповіщення").navigationBarTitleDisplayMode(.inline)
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
            if let v = model.engine.now() {
                Section("Середній віджет зараз") {
                    // Справжні розміри середнього віджета: iPhone 17, більші та компактні моделі.
                    ViewThatFits(in: .horizontal) { medium(v, 364, 170); medium(v, 338, 158); medium(v, 329, 155) }
                        .frame(maxWidth: .infinity).listRowBackground(Color.clear).listRowInsets(EdgeInsets())
                }
            }
            Section {
                Stepper("Наступних справ: \(model.engine.int("app.widgetNext"))", value: Binding(get: { model.engine.int("app.widgetNext") }, set: { model.set("app.widgetNext", $0) }), in: 2...3)
                Toggle("Кнопка дії у віджеті", isOn: Binding(get: { model.engine.bool("app.widgetButton") }, set: { model.set("app.widgetButton", $0) }))
                Toggle("Live Activity", isOn: Binding(get: { model.engine.bool("app.liveActivities") }, set: { model.set("app.liveActivities", $0) }))
            } footer: { Text("Live Activity показує дорогу, заняття, практику й тренування на екрані блокування та в Dynamic Island. Вона починається, коли відкрити Daily.") }
            Section("Як поставити замість «Батарей»") {
                Text("1. Затисни віджет «Батареї» й вибери «Вилучити віджет».\n2. Затисни порожнє місце: «Редагувати» › «Додати віджет».\n3. Знайди Daily і вибери середній розмір, 4×2.")
                    .font(.subheadline)
            }
            Section { Button("Оновити віджети зараз") { model.engine.reloadWidgetsIfNeeded(force: true); model.show("Запит на оновлення надіслано") } }
        }
        .navigationTitle("Віджети").navigationBarTitleDisplayMode(.inline)
    }
    private func medium(_ v: VView, _ width: CGFloat, _ height: CGFloat) -> some View {
        WidgetPreview(size: CGSize(width: width, height: height), v: v) { MediumView(v: v, next: min(3, max(2, model.engine.int("app.widgetNext"))), button: model.engine.bool("app.widgetButton")) }
    }
}

struct WidgetPreview<Content: View>: View {
    let size: CGSize
    var v: VView? = nil
    @ViewBuilder var content: Content
    var body: some View {
        content.padding(16).frame(width: size.width, height: size.height)
            .background { WidgetBackdrop(v: v).clipShape(RoundedRectangle(cornerRadius: 24, style: .continuous)) }
            .overlay { RoundedRectangle(cornerRadius: 24, style: .continuous).strokeBorder(DailyPalette.line) }
            .allowsHitTesting(false)
    }
}

struct SnapshotsView: View {
    @EnvironmentObject var model: AppModel
    @State private var pick: URL?
    static func name(_ u: URL) -> String {
        let n = u.deletingPathExtension().lastPathComponent
        if n.hasPrefix("daily-") { return DailyFormat.title(DailyFormat.date(String(n.dropFirst(6)))) }
        let day = String(n.dropFirst("before-import-".count).prefix(10))
        return day.first == "2" && day.count == 10 ? "Перед імпортом, " + DailyFormat.dayMonth(DailyFormat.date(day)) : "Перед імпортом"
    }
    var body: some View {
        let list = DataStore.shared.snapshotList()
        List {
            if list.isEmpty { Text("Копій ще немає").foregroundStyle(DailyPalette.quiet) }
            ForEach(list, id: \.self) { u in
                Button(SnapshotsView.name(u)) { pick = u }
            }
        }
        .navigationTitle("Автоматичні копії").navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Відновити дані з цієї копії? Поточні дані буде замінено.", isPresented: Binding(get: { pick != nil }, set: { if !$0 { pick = nil } }), titleVisibility: .visible) {
            Button("Відновити", role: .destructive) {
                if let u = pick, let s = DataStore.shared.read(u) {
                    let r = model.engine.restore(s)
                    if r?.ok == true { model.changed("Відновлено", persist: false) } else { model.show(r?.err ?? "Не вдалося") }
                }
                pick = nil
            }
        }
    }
}
