import SwiftUI

struct TodayView: View {
    @EnvironmentObject var model: AppModel
    @State private var sheet: VBlock?
    @State private var editing: IdString?

    var body: some View {
        NavigationStack {
            TimelineView(.periodic(from: .now, by: 30)) { ctx in
                let _ = model.tick
                let key = DailyFormat.key(ctx.date)
                let v = model.engine.view(ctx.date)
                let d = model.engine.day(key, now: ctx.date)
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        if let v { NowCard(v: v, open: { sheet = d?.blocks.first(where: { $0.id == v.id }) }) }
                        ForEach(model.engine.asks().prefix(3), id: \.self) { AskCard(a: $0) }
                        if let d {
                            DayProgressCard(p: d.progress, mode: d.info.label + (d.info.offName.isEmpty ? "" : " · " + d.info.offName))
                            if let w = model.engine.work(), w.active || w.over { WorkSummaryCard(w: w) }
                            ForEach(d.warn, id: \.self) { w in
                                Label(w, systemImage: "exclamationmark.triangle").font(.footnote).foregroundStyle(.secondary)
                                    .padding(12).frame(maxWidth: .infinity, alignment: .leading)
                                    .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                            HStack(alignment: .firstTextBaseline) {
                                SectionTitle(text: "Розклад дня")
                                Spacer()
                                Text("\(d.progress.total) справ")
                                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            }
                            DayTimeline(day: d, now: ctx.date, currentId: v?.id, onOpen: { sheet = $0 })
                        }
                    }
                    .padding(.horizontal, 16).padding(.bottom, 24)
                }
                .background(Color(.systemGroupedBackground))
                .navigationTitle(DailyFormat.title(ctx.date))
                .navigationBarTitleDisplayMode(.inline)
            }
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) { DayModeMenu(edit: { editing = IdString(id: model.todayKey) }) }
            }
            .sheet(item: $sheet) { b in BlockSheet(block: b, key: model.todayKey).presentationDetents([.medium, .large]) }
            .sheet(item: $editing) { DayEditor(key: $0.id) }
            .onChange(of: model.openBlock) { _, id in
                guard let id else { return }
                sheet = model.engine.day(model.todayKey)?.blocks.first(where: { $0.id == id })
                model.openBlock = nil
            }
        }
    }
}

/// Поточна справа: великий заголовок, час, кроки, головна дія.
struct NowCard: View {
    @EnvironmentObject var model: AppModel
    let v: VView
    let open: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Label(v.label.uppercased(), systemImage: v.symbol)
                    .font(.caption.weight(.semibold)).tracking(0.4)
                    .foregroundStyle(DailyPalette.accent)
                Spacer()
                if !v.time.isEmpty { Text(v.time).font(.subheadline.monospacedDigit()).foregroundStyle(.secondary) }
            }
            .foregroundStyle(.secondary)
            Text(v.title).font(.title.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
            if !v.sub.isEmpty { Text(v.sub).font(.subheadline).foregroundStyle(.secondary) }
            if !v.items.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    ForEach(Array(v.items.enumerated()), id: \.offset) { _, s in
                        HStack(alignment: .firstTextBaseline, spacing: 8) { Circle().frame(width: 4, height: 4); Text(s).font(.subheadline) }
                    }
                }
            }
            if let end = v.countdown, end > Date() {
                HStack(spacing: 5) { Text(v.cd.prefix(1).uppercased() + v.cd.dropFirst()); Text(end, style: .relative).monospacedDigit() }
                    .font(.subheadline.weight(.semibold))
            }
            if v.curEnd > Date() && v.curEnd.timeIntervalSince(v.curStart) > 60 {
                ProgressView(timerInterval: v.curStart...v.curEnd, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                    .tint(DailyPalette.accent)
            }
            if !v.note.isEmpty && v.note != "За плановим розкладом" { Text(v.note).font(.footnote).foregroundStyle(.secondary) }
            VStack(spacing: 8) {
                ForEach(v.actions, id: \.self) { a in
                    if a.main {
                        Button { model.act(a.id, a.arg, n: a.n) } label: { Label(a.t, systemImage: DailySymbols.safe(a.icon)).frame(maxWidth: .infinity) }
                            .buttonStyle(DailyPrimaryButtonStyle())
                    } else {
                        Button { model.act(a.id, a.arg, n: a.n) } label: { Label(a.t, systemImage: DailySymbols.safe(a.icon)).frame(maxWidth: .infinity) }
                            .buttonStyle(.glass).controlSize(.regular)
                    }
                }
                if !v.link.isEmpty, let u = URL(string: v.link) {
                    Link(destination: u) { Image(systemName: "map") }.buttonStyle(.glass).controlSize(.large)
                }
            }
            if let n = v.next {
                Divider()
                HStack {
                    Text("Далі").foregroundStyle(.secondary)
                    Text(n.t).fontWeight(.medium).lineLimit(2)
                    Spacer()
                    if v.nextDate > Date() { Text(v.nextDate, style: .relative).monospacedDigit().foregroundStyle(.secondary) }
                }
                .font(.subheadline)
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 26, style: .continuous))
        .overlay { RoundedRectangle(cornerRadius: 26).strokeBorder(DailyPalette.accent.opacity(0.24), lineWidth: 1) }
        .contentShape(Rectangle())
        .onTapGesture(perform: open)
    }
}

struct DayProgressCard: View {
    let p: VProgress
    let mode: String
    var body: some View {
        Card {
            HStack(spacing: 16) {
                ZStack {
                    ProgressRing(value: Double(p.pct) / 100, line: 7)
                    Text("\(p.pct)%").font(.subheadline.weight(.bold).monospacedDigit())
                }
                .frame(width: 58, height: 58)
                VStack(alignment: .leading, spacing: 4) {
                    Text(mode).font(.subheadline.weight(.semibold))
                    HStack(spacing: 12) {
                        Label("\(p.done)", systemImage: "checkmark.circle")
                        Label("\(p.left)", systemImage: "circle")
                        Label("\(p.missed)", systemImage: "xmark.circle")
                    }
                    .font(.footnote.monospacedDigit()).foregroundStyle(.secondary)
                    Text("Виконано \(p.done) з \(p.total)").font(.caption).foregroundStyle(.secondary)
                }
                Spacer()
            }
        }
    }
}

/// Вертикальна стрічка дня: час, лінія, значок, назва, стан.
struct DayTimeline: View {
    @EnvironmentObject var model: AppModel
    let day: VDay
    let now: Date
    let currentId: String?
    let onOpen: (VBlock) -> Void

    var body: some View {
        let items = day.blocks
        VStack(spacing: 0) {
            ForEach(Array(items.enumerated()), id: \.element.id) { i, b in
                TimelineRow(b: b, isCurrent: b.id == currentId, last: i == items.count - 1)
                    .contentShape(Rectangle())
                    .onTapGesture { onOpen(b) }
                    .contextMenu { BlockMenu(b: b, key: day.key) }
            }
        }
        .padding(.vertical, 6)
        .background(Color(.secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

struct TimelineRow: View {
    let b: VBlock
    let isCurrent: Bool
    let last: Bool

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .trailing, spacing: 3) {
                Text(DailyFormat.hmMin(Int(b.s)))
                    .font(.footnote.weight(isCurrent ? .semibold : .regular).monospacedDigit())
                    .foregroundStyle(isCurrent ? DailyPalette.accent : .primary)
                if b.e > b.s {
                    Text(DailyFormat.hmMin(Int(b.e)))
                        .font(.caption2.monospacedDigit()).foregroundStyle(.secondary)
                }
            }
            .frame(width: 43, alignment: .trailing).padding(.top, 6)
            VStack(spacing: 0) {
                BlockGlyph(symbol: b.symbol, state: isCurrent ? "now" : b.st, size: 28)
                if !last { Rectangle().fill(Color.primary.opacity(0.12)).frame(width: 1.5).frame(maxHeight: .infinity) }
            }
            VStack(alignment: .leading, spacing: 3) {
                Text(b.title).font(.body.weight(isCurrent ? .semibold : .regular))
                    .strikethrough(b.st == "skipped", color: .secondary)
                    .foregroundStyle(b.isDone && !isCurrent ? .secondary : .primary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if !b.sub.isEmpty { Text(b.sub).font(.caption).foregroundStyle(.secondary).lineLimit(2) }
                if !b.gap { StatusText(st: isCurrent ? "now" : b.st) }
            }
            .padding(.bottom, last ? 6 : 14).padding(.top, 4)
        }
        .padding(.horizontal, 12)
        .background(isCurrent ? DailyPalette.accent.opacity(0.09) : .clear)
    }
}

/// Меню справи: виконано, пропустити, перенести.
struct BlockMenu: View {
    @EnvironmentObject var model: AppModel
    let b: VBlock
    let key: String
    var body: some View {
        let today = key == model.todayKey
        if today && !b.gap && b.type != "fixed" {
            if b.isClosed {
                Button("Повернути", systemImage: "arrow.uturn.backward") { model.act("reopen", b.id) }
            } else {
                Button("Виконано", systemImage: "checkmark") { model.act(b.type == "manual" ? "finish" : "done", b.id) }
                Button("Пропустити", systemImage: "forward.end") { model.act("skip", b.id) }
                Button("+10 хв", systemImage: "clock") { model.act("snooze", b.id, n: 10) }
                Button("+30 хв", systemImage: "clock.arrow.circlepath") { model.act("snooze", b.id, n: 30) }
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
        let info = model.engine.day(model.todayKey)?.info, on = Set(info?.flags ?? []), college = info?.college ?? false
        Menu {
            Button("Змінити цей день", systemImage: "calendar.badge.clock", action: edit)
            Section("Лише сьогодні") {
                ForEach(flags.filter { visible($0.id, info, on) }, id: \.self) { f in
                    Toggle(isOn: Binding(get: { on.contains(f.id) }, set: { _ in model.act("flag", f.id) })) { Label(f.title, systemImage: f.icon) }
                }
            }
            Button("Запізнююся", systemImage: "alarm") { model.act("late", "") }
            if college { Button("Пропустив автобус", systemImage: "bus") { model.act("missed", "") } }
            Button("Повернути звичайний день", systemImage: "arrow.counterclockwise", role: .destructive) { model.act("clear", "") }
        } label: {
            Image(systemName: on.isEmpty ? "slider.horizontal.3" : "slider.horizontal.below.square.filled.and.square")
        }
    }
    /// Перемикачі коледжу не показуються в дні практики й канікул, і навпаки.
    private func visible(_ id: String, _ info: VDayInfo?, _ on: Set<String>) -> Bool {
        if on.contains(id) { return true }
        switch id { case "noCollege", "car": return info?.college ?? false; case "noWork": return info?.work ?? false; default: return true }
    }
}
