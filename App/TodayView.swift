import SwiftUI

/// «Сьогодні»: що зараз, скільки лишилося, коли виходити, що далі. Потім — стрічка дня.
/// Екран перераховується лише на межах справ і після змін (AppModel.tick). Відлік веде система, кільце оновлюється раз на хвилину.
struct TodayView: View {
    @EnvironmentObject var model: AppModel
    @State private var sheet: VBlock?
    @State private var editing: IdString?
    @State private var dish: VDish?

    var body: some View {
        let _ = model.tick
        let key = model.todayKey
        let v = model.engine.now()
        let d = model.engine.day(key)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DailySpace.gap) {
                    DayHeader(date: model.now, info: d?.info, mode: model.engine.mode(), progress: d?.progress)
                    WeekStrip(today: key)
                    CookResumeCard()
                    if let v {
                        NowPanel(v: v, checklist: checklist(v, d), dish: firstDish(v, d), open: { open(v.id, d) }, cook: { dish = $0 })
                        if let leave = v.leave, v.cdMs == 0 || v.countdown != leave { LeaveRow(text: v.leaveT, at: leave) }
                    }
                    if let end = SigningTerm.soon(model.now) { Card { SigningNotice(end: end) } }
                    ForEach(model.engine.asks(days: 2).prefix(3)) { AskCard(a: $0) }
                    ForEach(d?.edit.diffs ?? []) { DiffCard(key: key, diff: $0) }
                    if let w = model.engine.work(), w.active { WorkSummaryCard(w: w) }
                    ForEach(d?.warn ?? [], id: \.self) { WarnRow(text: $0) }
                    if let d {
                        SectionTitle(text: "План дня")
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
            .sheet(item: $dish) { x in NavigationStack { DishView(d: x, closable: true) } }
            .onChange(of: model.openBlock, initial: true) { _, id in
                guard let id else { return }
                open(id, model.engine.day(model.todayKey))
                model.openBlock = nil
            }
        }
    }

    private func open(_ id: String, _ d: VDay?) { sheet = d?.blocks.first(where: { $0.id == id }) }

    /// Страва поточної справи: сама їжа або те, що зараз готується.
    private func firstDish(_ v: VView, _ d: VDay?) -> VDish? {
        guard let id = d?.blocks.first(where: { $0.id == v.id })?.dishes?.first else { return nil }
        return model.engine.dishes().first { $0.id == id }
    }

    /// Кроки поточної справи: усі, а не перші чотири, якщо їх можна відмічати.
    private func checklist(_ v: VView, _ d: VDay?) -> VBlock? {
        guard v.step < 0, v.cat != "meal", let b = d?.blocks.first(where: { $0.id == v.id }), !b.items.isEmpty, !b.ask, b.type != "fixed" else { return nil }
        return b
    }
}

/// Дата, режим дня й кільце виконаного.
struct DayHeader: View {
    let date: Date
    let info: VDayInfo?
    let mode: VMode?
    let progress: VProgress?
    var body: some View {
        let title = DailyFormat.title(date), parts = title.components(separatedBy: ", ")
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(parts.first ?? title).font(.subheadline.weight(.semibold)).foregroundStyle(DailyPalette.quiet)
                    Text(parts.count > 1 ? parts[1] : title).font(.largeTitle.weight(.heavy)).fixedSize(horizontal: false, vertical: true)
                }
                .accessibilityElement(children: .combine)
                .accessibilityAddTraits(.isHeader)
                Spacer(minLength: 8)
                if let p = progress, p.total > 0 { DayRing(p: p) }
            }
            if let info {
                Pill(text: label(info), symbol: DailyModeText.symbol(mode?.kind ?? ""), tone: DailyModeText.tone(mode?.kind ?? ""))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 4)
    }
    private func label(_ i: VDayInfo) -> String {
        if let m = mode, m.kind == "vacation", !m.to.isEmpty {
            return m.name + (m.to == i.key ? " · останній день" : " до " + DailyFormat.dayMonth(DailyFormat.date(m.to)))
        }
        return i.label
    }
}

/// Скільки справ дня вже відмічено.
struct DayRing: View {
    let p: VProgress
    var body: some View {
        ZStack {
            ProgressRing(value: Double(p.done) / Double(max(1, p.total)), line: 7)
            Text("\(p.done)/\(p.total)").font(.system(size: 14, weight: .bold, design: .rounded).monospacedDigit()).minimumScaleFactor(0.7).lineLimit(1).padding(.horizontal, 9)
        }
        .frame(width: 58, height: 58)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("Виконано \(p.done) з \(p.total)")
    }
}

/// Тиждень одним поглядом. Дотик відкриває план тієї дати в Календарі.
struct WeekStrip: View {
    @EnvironmentObject var model: AppModel
    let today: String
    var body: some View {
        let days = model.engine.week(of: today), ranges = model.engine.ranges()
        HStack(spacing: 4) {
            ForEach(days) { d in
                let now = d.key == today, past = d.key < today
                Button { model.calendarKey = d.key; model.tab = .calendar } label: {
                    VStack(spacing: 4) {
                        Text(DailyFormat.weekday(DailyFormat.date(d.key))).font(.caption2.weight(.semibold)).foregroundStyle(now ? DailyPalette.onAccent : DailyPalette.quiet)
                        Text(String(Int(d.key.suffix(2)) ?? 0)).font(.headline.monospacedDigit())
                        DayDots(d: d, plain: now).opacity(past ? 0.55 : 1)
                    }
                    .foregroundStyle(now ? DailyPalette.onAccent : past ? DailyPalette.quiet : .primary)
                    .frame(maxWidth: .infinity).padding(.vertical, 8)
                    .background(now ? DailyPalette.accent : DailyPalette.surface, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(DailyFormat.title(DailyFormat.date(d.key)))
                .accessibilityValue(DaySummary.text(d, DayPeriod.of(d, ranges)).joined(separator: ", "))
                .accessibilityAddTraits(now ? .isSelected : [])
            }
        }
        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
    }
}

/// Поточна справа: колір категорії, великий відлік, кільце, одна головна дія.
struct NowPanel: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dynamicTypeSize) private var type
    @ScaledMetric(relativeTo: .largeTitle) private var digits: CGFloat = 54
    let v: VView
    let checklist: VBlock?
    let dish: VDish?
    let open: () -> Void
    let cook: (VDish) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            Button(action: open) { heading }.buttonStyle(.plain).accessibilityHint("Відкрити подробиці")
            clock
            if let b = checklist { CheckRows(b: b, key: v.key, compact: true, tone: v.tone) }
            else if !v.items.isEmpty {
                VStack(alignment: .leading, spacing: 5) {
                    ForEach(v.items, id: \.self) { x in
                        HStack(alignment: .firstTextBaseline, spacing: 8) { Circle().fill(v.tone.color).frame(width: 5, height: 5).alignmentGuide(.firstTextBaseline) { $0[.bottom] + 3 }; Text(x).font(.subheadline) }
                    }
                }
            }
            if !v.note.isEmpty && v.note != "За плановим розкладом" {
                Label(v.note, systemImage: "info.circle").font(.footnote).foregroundStyle(quiet)
            }
            buttons
            if let n = v.next { nextRow(n) }
        }
        .padding(20)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background {
            let shape = RoundedRectangle(cornerRadius: 30, style: .continuous)
            shape.fill(DailyPalette.surface)
            shape.fill(v.tone.wash)
        }
    }

    /// Другорядний текст на кольоровому тлі: темніший за системний, щоб читався.
    private var quiet: Color { Color.primary.opacity(0.72) }

    private var heading: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                IconTile(symbol: v.symbol, tone: v.tone, size: 40)
                VStack(alignment: .leading, spacing: 1) {
                    Text(v.label).font(.subheadline.weight(.bold)).foregroundStyle(v.tone.color).lineLimit(2)
                    if !v.time.isEmpty { Text(v.time).font(.subheadline.weight(.medium).monospacedDigit()).foregroundStyle(quiet).lineLimit(1) }
                }
                Spacer(minLength: 0)
                Image(systemName: "chevron.right").font(.footnote.weight(.bold)).foregroundStyle(quiet).accessibilityHidden(true)
            }
            VStack(alignment: .leading, spacing: 4) {
                Text(v.title).font(.title2.weight(.bold)).multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
                if !v.sub.isEmpty { Text(v.sub).font(.subheadline).foregroundStyle(quiet).multilineTextAlignment(.leading) }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    @ViewBuilder private var clock: some View {
        if let end = v.target, end > model.now, !v.ask {
            HStack(alignment: .center, spacing: 12) {
                VStack(alignment: .leading, spacing: 0) {
                    Text(timerInterval: min(model.now, end)...end, countsDown: true)
                        .font(.system(size: min(digits, 84), weight: .bold, design: .rounded).monospacedDigit())
                        .minimumScaleFactor(0.5).lineLimit(1)
                        .fixedSize(horizontal: false, vertical: true)
                    Text(v.targetText).font(.subheadline.weight(.medium)).foregroundStyle(quiet)
                }
                .accessibilityElement(children: .ignore)
                .accessibilityLabel(spoken(end))
                Spacer(minLength: 0)
                if v.curEnd.timeIntervalSince(v.curStart) > 60, v.curEnd > model.now, !type.isAccessibilitySize { ring }
            }
        }
    }

    /// Кільце рухається раз на хвилину: безперервна анімація малювала б кадри без потреби.
    private var ring: some View {
        TimelineView(.everyMinute) { _ in
            let x = v.elapsed(at: DailyClock.now)
            ZStack {
                ProgressRing(value: x, line: 9, color: v.tone.color)
                Text("\(Int(x * 100))%").font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
            }
        }
        .frame(width: 74, height: 74)
        .accessibilityHidden(true)
    }

    private func spoken(_ end: Date) -> String {
        let t = v.targetText, minutes = Int(end.timeIntervalSince(model.now) / 60)
        return String(t.prefix(1)).uppercased() + String(t.dropFirst()) + " " + DailyFormat.dur(minutes)
    }

    @ViewBuilder private var buttons: some View {
        let main = v.actions.first(where: \.main), rest = v.actions.filter { $0 != main }
        if main != nil || !rest.isEmpty || !v.link.isEmpty || dish != nil {
            VStack(spacing: 8) {
                if let a = main {
                    Button { model.act(a.id, a.arg, n: a.n) } label: {
                        Label(a.t, systemImage: DailySymbols.safe(a.icon)).frame(maxWidth: .infinity)
                    }
                    .buttonStyle(DailyPrimaryButtonStyle(tone: v.tone))
                    .accessibilityIdentifier("now.main")
                }
                if !rest.isEmpty || !v.link.isEmpty || dish != nil {
                    ViewThatFits(in: .horizontal) {
                        HStack(spacing: 8) { secondary(rest) }
                        VStack(spacing: 8) { secondary(rest) }
                    }
                }
            }
        }
    }

    @ViewBuilder private func secondary(_ rest: [VAction]) -> some View {
        if let dish {
            Button { cook(dish) } label: { Label("Рецепт", systemImage: "frying.pan").frame(maxWidth: .infinity) }.buttonStyle(DailySecondaryButtonStyle())
        }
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
            Text("Далі").foregroundStyle(quiet)
            Text(n.t).fontWeight(.semibold).fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 8)
            if !n.at.isEmpty { Text(n.at).fontWeight(.semibold).monospacedDigit() }
        }
        .font(.subheadline)
        .padding(.top, 12)
        .overlay(alignment: .top) { Rectangle().fill(DailyPalette.line).frame(height: 1) }
        .accessibilityElement(children: .combine)
    }
}

/// Коли виходити: окремий рядок, щоб не шукати його в шкалі.
struct LeaveRow: View {
    let text: String
    let at: Date
    var body: some View {
        HStack(spacing: 12) {
            IconTile(symbol: "figure.walk", tone: .road)
            Text(text).font(.headline.monospacedDigit())
            Spacer(minLength: 8)
            VStack(alignment: .trailing, spacing: 0) {
                Text("через").font(.caption).foregroundStyle(DailyPalette.quiet)
                Text(timerInterval: min(DailyClock.now, at)...at, countsDown: true).font(.headline.monospacedDigit()).multilineTextAlignment(.trailing).frame(maxWidth: 90, alignment: .trailing)
            }
        }
        .padding(.horizontal, 14).padding(.vertical, 12)
        .background { RoundedRectangle(cornerRadius: DailySpace.radius, style: .continuous).fill(DailyPalette.surface); RoundedRectangle(cornerRadius: DailySpace.radius, style: .continuous).fill(DailyTone.road.soft) }
        .accessibilityElement(children: .combine)
    }
}

struct WarnRow: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(DailyPalette.quiet)
            .padding(.horizontal, 4).frame(maxWidth: .infinity, alignment: .leading)
    }
}

/// Останні дві доби підпису: що зробити, щоб Daily і далі відкривався.
struct SigningNotice: View {
    let end: Date
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            IconTile(symbol: "arrow.triangle.2.circlepath", tone: .food, size: 40)
            VStack(alignment: .leading, spacing: 3) {
                Text(SigningTerm.title(end)).font(.headline)
                Text(SigningTerm.advice).font(.subheadline).foregroundStyle(DailyPalette.quiet)
            }
        }
        .accessibilityElement(children: .combine)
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
                Text("У тебе \(diff.mine), у плані канікул \(diff.plan). Зараз діє твій запис.").font(.subheadline).foregroundStyle(DailyPalette.quiet)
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