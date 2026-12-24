import Charts
import SwiftUI

enum StatRange: String, CaseIterable, Identifiable {
    case week = "Тиждень", month = "30 днів", all = "Увесь час"
    var id: String { rawValue }
    var back: Int { switch self { case .week: return 6; case .month: return 29; case .all: return 399 } }
}

/// План і факт окремо. Факт — лише твої відмітки: час, що минув, нічого не виконує сам.
struct StatsScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var range: StatRange = .week

    var body: some View {
        let _ = model.tick
        let to = model.todayKey, from = shiftKey(to, -range.back)
        let s = model.engine.stats(from: from, to: to)
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: DailySpace.gap) {
                    Picker("Період", selection: $range) { ForEach(StatRange.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                    if let s, s.days > 0 {
                        summary(s)
                        planFact(s)
                        if s.series.count > 1 { chart(s) }
                        SectionTitle(text: "Регулярність")
                        TileGrid {
                            streak("Поточна серія", s.streak, "flame", .food)
                            streak("Найдовша серія", s.best, "trophy", .wake)
                        }
                        Text("Серія — дні поспіль, коли виконано щонайменше \(s.threshold)%.").font(.footnote).foregroundStyle(DailyPalette.quiet).padding(.horizontal, 4)
                        if !s.top.isEmpty {
                            SectionTitle(text: "Найчастіше пропущено")
                            Card { VStack(spacing: 12) { ForEach(s.top, id: \.self) { ValueRow(title: $0.t, value: "\($0.n)×") } } }
                        }
                        NavigationLink { HistoryView() } label: {
                            Card { HStack { RowLabel(title: "Історія днів", symbol: "clock.arrow.circlepath", tone: .road); Spacer(); Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary) } }
                        }
                        .buttonStyle(.plain)
                    } else {
                        EmptyNote(symbol: "chart.bar", text: range == .week ? "За цей тиждень ще немає відміток. Коли відмітиш першу справу, тут з’явиться підсумок." : "Ще немає відміток. Дні без жодної відмітки в підсумок не потрапляють.")
                    }
                    if let w = model.engine.work(), w.active || w.over { WorkSummaryCard(w: w) }
                    Text("Вільний час, канікули, скасовані й непідтверджені заняття не знижують результат.").font(.footnote).foregroundStyle(DailyPalette.quiet).fixedSize(horizontal: false, vertical: true).padding(.horizontal, 4).padding(.top, 4)
                }
                .padding(.horizontal, DailySpace.edge).padding(.bottom, 32)
            }
            .background(DailyPalette.back)
            .navigationTitle("Статистика")
            .navigationBarTitleDisplayMode(.large)
        }
    }

    private func summary(_ s: VStats) -> some View {
        let open = max(0, s.total - s.done - s.missed)
        return Card(padding: 20) {
            VStack(alignment: .leading, spacing: 16) {
                HStack(spacing: 20) {
                    ZStack {
                        ProgressRing(value: Double(s.done) / Double(max(1, s.total)), line: 14)
                        Text("\(s.pct)%").font(.system(size: 28, weight: .bold, design: .rounded).monospacedDigit())
                    }
                    .frame(width: 112, height: 112)
                    VStack(alignment: .leading, spacing: 8) {
                        count("Виконано", s.done, DailyPalette.accent)
                        count("Пропущено", s.missed, DailyTone.gym.color)
                        count("Без відмітки", open, DailyTone.free.color)
                    }
                    Spacer(minLength: 0)
                }
                Text("Справ у плані: \(s.total). Враховано \(days(s.days)) з відмітками.").font(.footnote.monospacedDigit()).foregroundStyle(DailyPalette.quiet)
            }
        }
        .accessibilityElement(children: .combine)
    }

    private func count(_ title: String, _ n: Int, _ color: Color) -> some View {
        HStack(spacing: 8) {
            Circle().fill(color).frame(width: 10, height: 10)
            Text("\(n)").font(.headline.monospacedDigit())
            Text(title).font(.subheadline).foregroundStyle(DailyPalette.quiet)
        }
    }

    @ViewBuilder private func planFact(_ s: VStats) -> some View {
        let college = s.college.present + s.college.absent + s.college.unknown
        if s.plan.gym + s.plan.spanish + college > 0 {
            SectionTitle(text: "План і факт")
            Card {
                VStack(spacing: 18) {
                    if s.plan.gym > 0 { FactBar(title: "Тренування", symbol: "dumbbell", tone: .gym, fact: s.fact.gym, plan: s.plan.gym, note: "Завершені з відміткою із запланованих, що вже минули") }
                    if s.plan.spanish > 0 { FactBar(title: "Іспанська", symbol: "character.book.closed", tone: .study, fact: s.fact.spanish, plan: s.plan.spanish, note: "Непідтверджені уроки не враховано") }
                    if college > 0 { FactBar(title: "Коледж", symbol: "graduationcap", tone: .road, fact: s.college.present, plan: college, note: s.college.unknown > 0 ? "Днів без відмітки присутності: \(s.college.unknown)" : "Дні з присутністю") }
                }
            }
        }
    }
    private func chart(_ s: VStats) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Відмічено за день, %").font(.headline)
                    Text("Яскраві стовпці: дні від \(s.threshold)%").font(.footnote.monospacedDigit()).foregroundStyle(DailyPalette.quiet)
                }
                Chart(s.series.suffix(30)) { x in
                    BarMark(x: .value("День", DailyFormat.date(x.key), unit: .day), y: .value("Відмічено, %", x.pct)).foregroundStyle(DailyPalette.accent.opacity(x.pct >= s.threshold ? 1 : 0.45)).cornerRadius(5)
                }
                .chartYScale(domain: 0...100)
                .chartYAxis { AxisMarks(values: [0, 50, 100]) }
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 5)) { AxisGridLine(); AxisValueLabel(format: .dateTime.day().month(.defaultDigits).locale(DailyFormat.uk)) } }
                .frame(height: 160)
            }
        }
    }

    private func streak(_ title: String, _ n: Int, _ symbol: String, _ tone: DailyTone) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            IconTile(symbol: symbol, tone: tone, size: 38)
            Text(days(n)).font(.title2.weight(.bold).monospacedDigit())
            Text(title).font(.subheadline).foregroundStyle(DailyPalette.quiet)
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(DailyPalette.surface, in: RoundedRectangle(cornerRadius: DailySpace.radius, style: .continuous))
        .accessibilityElement(children: .combine)
    }

    private func days(_ n: Int) -> String {
        let d = n % 10, h = n % 100
        return "\(n) " + (d == 1 && h != 11 ? "день" : (2...4).contains(d) && !(12...14).contains(h) ? "дні" : "днів")
    }
}

/// Факт поверх плану: смуга й точні числа.
struct FactBar: View {
    let title: String
    let symbol: String
    let tone: DailyTone
    let fact: Int
    let plan: Int
    let note: String
    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            IconTile(symbol: symbol, tone: tone)
            VStack(alignment: .leading, spacing: 6) {
                HStack(alignment: .firstTextBaseline) { Text(title).font(.headline); Spacer(minLength: 8); Text("\(fact) з \(plan)").font(.headline.monospacedDigit()) }
                GeometryReader { g in
                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.primary.opacity(0.10))
                        if fact > 0 { Capsule().fill(tone.color).frame(width: max(8, g.size.width * min(1, Double(fact) / Double(max(1, plan))))) }
                    }
                }
                .frame(height: 8)
                Text(note).font(.footnote).foregroundStyle(DailyPalette.quiet).fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .combine)
    }
}

/// Лише дні з відмітками.
struct HistoryView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let s = model.engine.stats(from: shiftKey(model.todayKey, -400), to: model.todayKey)
        List {
            ForEach((s?.series ?? []).reversed()) { x in
                Button { model.calendarKey = x.key; model.tab = .calendar } label: {
                    ValueRow(title: DailyFormat.title(DailyFormat.date(x.key)), value: "\(x.pct)%", note: "Виконано \(x.d) з \(x.t)").contentShape(Rectangle())
                }
                .buttonStyle(.plain)
            }
        }
        .navigationTitle("Історія").navigationBarTitleDisplayMode(.inline)
    }
}