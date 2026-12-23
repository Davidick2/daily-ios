import SwiftUI

/// «Сьогодні»: що зараз, скільки лишилося, коли виходити, що далі. Потім — шкала дня.
/// Екран перераховується лише на межах справ і після змін (AppModel.tick). Відлік і прогрес веде система.
struct TodayView: View {
    @EnvironmentObject var model: AppModel
    @State private var sheet: VBlock?
    @State private var editing: IdString?

    var body: some View {
        let _ = model.tick
        let key = model.todayKey
        let v = model.engine.now()
        let d = model.engine.day(key)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DailySpace.gap) {
                    DayHeader(date: model.now, info: d?.info, mode: model.engine.mode())
                    if let v {
                        NowPanel(v: v, checklist: checklist(v, d), open: { open(v.id, d) })
                        if let leave = v.leave, v.cdMs == 0 || v.countdown != leave { LeaveRow(text: v.leaveT, at: leave) }
                    }
                    ForEach(model.engine.asks(days: 2).prefix(3)) { AskCard(a: $0) }
                    ForEach(d?.edit.diffs ?? []) { DiffCard(key: key, diff: $0) }
                    if let v, !v.up.isEmpty { UpNext(items: Array(v.up.prefix(3)), open: { sheet = $0 }) }
                    if let w = model.engine.work(), w.active { WorkSummaryCard(w: w) }
                    ForEach(d?.warn ?? [], id: \.self) { WarnRow(text: $0) }
                    if let d {
                        DayScaleHeader(p: d.progress)
                        DayScale(day: d, currentId: v?.id, onOpen: { sheet = $0 })
                    }
                }
                .padding(.horizontal, DailySpace.edge).padding(.bottom, 32)
            }
            .background(DailyPalette.back)
            .navigationTitle("Сьогодні")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { DayModeMenu(edit: { editing = IdString(id: key) }) }
            }
            .sheet(item: $sheet) { b in BlockSheet(block: b, key: model.todayKey).presentationDetents([.medium, .large]) }
            .sheet(item: $editing) { DayEditor(key: $0.id) }
            .onChange(of: model.openBlock, initial: true) { _, id in
                guard let id else { return }
                open(id, model.engine.day(model.todayKey))
                model.openBlock = nil
            }
        }
    }

    private func open(_ id: String, _ d: VDay?) { sheet = d?.blocks.first(where: { $0.id == id }) }

    /// Кроки поточної справи: усі, а не перші чотири, якщо їх можна відмічати.
    private func checklist(_ v: VView, _ d: VDay?) -> VBlock? {
        guard v.step < 0, v.cat != "meal", let b = d?.blocks.first(where: { $0.id == v.id }), !b.items.isEmpty, !b.ask, b.type != "fixed" else { return nil }
        return b
    }
}

/// Дата й режим дня.
struct DayHeader: View {
    let date: Date
    let info: VDayInfo?
    let mode: VMode?
    var body: some View {
        let title = DailyFormat.title(date), parts = title.components(separatedBy: ", ")
        VStack(alignment: .leading, spacing: 6) {
            Text(parts.first ?? title).font(.subheadline.weight(.medium)).foregroundStyle(.secondary)
            Text(parts.count > 1 ? parts[1] : title).font(.largeTitle.weight(.bold))
            if let info {
                Pill(text: label(info), symbol: DailyModeText.symbol(mode?.kind ?? ""), strong: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
        .accessibilityElement(children: .combine)
        .accessibilityAddTraits(.isHeader)
    }
    private func label(_ i: VDayInfo) -> String {
        if let m = mode, m.kind == "vacation", !m.to.isEmpty {
            return m.name + (m.to == i.key ? " · останній день" : " до " + DailyFormat.dayMonth(DailyFormat.date(m.to)))
        }
        return i.label
    }
}

/// Поточна справа: назва, великий відлік, прогрес, одна головна дія.
struct NowPanel: View {
    @EnvironmentObject var model: AppModel
    @ScaledMetric(relativeTo: .largeTitle) private var digits: CGFloat = 54
    let v: VView
    let checklist: VBlock?
    let open: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button(action: open) { heading }.buttonStyle(.plain).accessibilityHint("Відкрити подробиці")
            clock
            if let b = checklist { CheckRows(b: b, key: v.key, compact: true) }
            else if !v.items.isEmpty {
                VStack(alignment: .leading, spacing: 4) { ForEach(v.items, id: \.self) { Text($0).font(.subheadline) } }
            }
            if !v.note.isEmpty && v.note != "За плановим розкладом" {
                Label(v.note, systemImage: "info.circle").font(.footnote).foregroundStyle(.secondary)
            }
            buttons
            if let n = v.next, !v.free || v.up.isEmpty { nextRow(n) }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(DailyPalette.surface, in: RoundedRectangle(cornerRadius: 24, style: .continuous))
    }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 6) {
            // Великий текст: час переходить під назву категорії, а не розриває слова.
            ViewThatFits(in: .horizontal) {
                HStack(alignment: .firstTextBaseline, spacing: 6) {
                    category
                    Spacer(minLength: 8)
                    hours
                }
                VStack(alignment: .leading, spacing: 2) { category; hours }
            }
            .font(.subheadline.weight(.semibold)).foregroundStyle(DailyPalette.accent)
            Text(v.title).font(.title2.weight(.bold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
            if !v.sub.isEmpty { Text(v.sub).font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.leading) }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private var category: some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            Image(systemName: v.symbol).accessibilityHidden(true)
            Text(v.label).lineLimit(1)
        }
    }
    @ViewBuilder private var hours: some View {
        if !v.time.isEmpty { Text(v.time).monospacedDigit().lineLimit(1).foregroundStyle(Color.secondary) }
    }

    @ViewBuilder private var clock: some View {
        if let end = v.target, end > model.now, !v.ask {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text(timerInterval: min(model.now, end)...end, countsDown: true)
                        .font(.system(size: min(digits, 84), weight: .semibold, design: .rounded).monospacedDigit())
                        .minimumScaleFactor(0.5).lineLimit(1)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(v.targetText).font(.subheadline).foregroundStyle(.secondary)
                    Spacer(minLength: 0)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken(end))
                if v.curEnd.timeIntervalSince(v.curStart) > 60, v.curEnd > model.now {
                    // Смуга рухається раз на хвилину: безперервна анімація малювала б кадри без потреби.
                    TimelineView(.everyMinute) { _ in
                        ProgressView(value: min(1, max(0, DailyClock.now.timeIntervalSince(v.curStart) / v.curEnd.timeIntervalSince(v.curStart))))
                    }
                    .tint(DailyPalette.accent).accessibilityHidden(true)
                }
            }
        }
    }

    private func spoken(_ end: Date) -> String {
        let t = v.targetText, minutes = Int(end.timeIntervalSince(model.now) / 60)
        return String(t.prefix(1)).uppercased() + String(t.dropFirst()) + " " + DailyFormat.dur(minutes)
    }

    @ViewBuilder private var buttons: some View {
        let main = v.actions.first(where: \.main), rest = v.actions.filter { $0 != main }
        if main != nil || !rest.isEmpty || !v.link.isEmpty {
            VStack(spacing: 8) {
                if let a = main {
                    Button { model.act(a.id, a.arg, n: a.n) } label: {
                        Label(a.t, systemImage: DailySymbols.safe(a.icon)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DailyPrimaryButtonStyle())
                    .accessibilityIdentifier("now.main")
                }
                if !rest.isEmpty || !v.link.isEmpty {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { secondary(rest) }
                        VStack(spacing: 8) { secondary(rest) }
                    }
                }
            }
        }
    }

    @ViewBuilder private func secondary(_ rest: [VAction]) -> some View {
        ForEach(rest, id: \.self) { a in
            Button { model.act(a.id, a.arg, n: a.n) } label: {
                Label(a.t, systemImage: DailySymbols.safe(a.icon)).frame(maxWidth: .infinity)
            }
        }
        .buttonStyle(DailySecondaryButtonStyle())
        if let u = URL(string: v.link), !v.link.isEmpty {
            Link(destination: u) { Label("Маршрут", systemImage: "map").frame(maxWidth: .infinity) }.buttonStyle(DailySecondaryButtonStyle())
        }
    }

    private func nextRow(_ n: VNext) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            Text("Далі").foregroundStyle(.secondary)
            Text(n.t).fontWeight(.medium).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            Text(n.at).monospacedDigit().foregroundStyle(.secondary)
        }
        .font(.subheadline)
        .accessibilityElement(children: .combine)
    }
}

/// Коли виходити: окремий рядок, щоб не шукати його в шкалі.
struct LeaveRow: View {
    let text: String
    let at: Date
    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: "figure.walk").font(.title3.weight(.semibold)).accessibilityHidden(true)
            Text(text).font(.headline).monospacedDigit()
            Spacer(minLength: 8)
            HStack(spacing: 4) {
                Text("через")
                Text(timerInterval: min(DailyClock.now, at)...at, countsDown: true).monospacedDigit()
            }
            .font(.subheadline)
        }
        .foregroundStyle(DailyPalette.accent)
        .padding(.horizontal, 16).padding(.vertical, 14)
        .background(DailyPalette.soft, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
        .accessibilityElement(children: .combine)
    }
}

struct UpNext: View {
    let items: [VBlock]
    let open: (VBlock) -> Void
    var body: some View {
        SectionTitle(text: "Далі")
        Card(padding: 0) {
            VStack(spacing: 0) {
                ForEach(items) { b in
                    Button { open(b) } label: {
                        HStack(spacing: 12) {
                            Text(DailyFormat.hmMin(Int(b.s))).font(.headline.monospacedDigit())
                            Text(b.title).multilineTextAlignment(.leading).frame(maxWidth: .infinity, alignment: .leading)
                            Image(systemName: b.symbol).foregroundStyle(.secondary).accessibilityHidden(true)
                        }
                        .padding(.horizontal, 16).padding(.vertical, 12)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    if b.id != items.last?.id { Divider().padding(.leading, 16) }
                }
            }
        }
    }
}

struct WarnRow: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.secondary)
            .padding(.horizontal, 4).frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Ручний запис дати розходиться з шаблоном канікул: вибирає користувач.
struct DiffCard: View {
    @EnvironmentObject var model: AppModel
    let key: String
    let diff: VDiff
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text(diff.title + ": твій запис відрізняється від плану").font(.headline)
                Text("У тебе \(diff.mine), у плані канікул \(diff.plan). Зараз діє твій запис.").font(.subheadline).foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    Button { model.finish(model.engine.settle(key, diff.id, keep: true)) } label: { Text("Залишити моє").frame(maxWidth: .infinity) }
                    Button { model.finish(model.engine.settle(key, diff.id, keep: false)) } label: { Text("Взяти план").frame(maxWidth: .infinity) }
                }
                .buttonStyle(DailySecondaryButtonStyle())
            }
        }
    }
}

/// Режим дня: тимчасові зміни лише на сьогодні.
struct DayModeMenu: View {
    @EnvironmentObject var model: AppModel
    let edit: () -> Void
    struct ModeFlag: Hashable { let id: String; let title: String; let icon: String }
    let flags: [ModeFlag] = [ModeFlag(id: "noCollege", title: "Не йду в коледж", icon: "graduationcap"), ModeFlag(id: "noWork", title: "Без практики", icon: "briefcase"), ModeFlag(id: "noGym", title: "Без тренування", icon: "dumbbell"),
                             ModeFlag(id: "noSpanish", title: "Іспанська скасована", icon: "character.book.closed"), ModeFlag(id: "sick", title: "Хворію", icon: "bandage"),
                             ModeFlag(id: "car", title: "Їду автомобілем", icon: "car"), ModeFlag(id: "holiday", title: "Вихідний", icon: "sun.max")]
    var body: some View {
        let day = model.engine.day(model.todayKey), info = day?.info, on = Set(info?.flags ?? []), college = info?.college ?? false
        Menu {
            Button("Змінити цей день", systemImage: "calendar.badge.clock", action: edit)
            Section("Лише сьогодні") {
                ForEach(flags.filter { visible($0.id, day, on) }, id: \.self) { f in
                    Toggle(isOn: Binding(get: { on.contains(f.id) }, set: { _ in model.act("flag", f.id) })) { Label(f.title, systemImage: f.icon) }
                }
            }
            Button("Запізнююся", systemImage: "alarm") { model.act("late", "") }
            if college { Button("Пропустив автобус", systemImage: "bus") { model.act("missed", "") } }
            Button("Повернути звичайний день", systemImage: "arrow.counterclockwise", role: .destructive) { model.act("clear", "") }
        } label: {
            Label("Змінити день", systemImage: on.isEmpty ? "slider.horizontal.3" : "slider.horizontal.below.square.filled.and.square")
        }
    }
    /// Показуємо лише перемикачі, які сьогодні щось змінюють.
    private func visible(_ id: String, _ day: VDay?, _ on: Set<String>) -> Bool {
        if on.contains(id) { return true }
        guard let day else { return false }
        switch id {
        case "noCollege", "car": return day.info.college
        case "noWork": return day.info.work
        case "noGym": return !day.edit.gym.isEmpty
        case "noSpanish": return !day.edit.spanish.isEmpty
        case "holiday": return !day.info.offDay
        default: return true
        }
    }
}