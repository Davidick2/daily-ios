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
                        Card {
                            VStack(spacing: 14) {
                                ValueRow(title: "Поточна серія", value: days(s.streak), note: "Дні поспіль, коли виконано щонайменше \(s.threshold)%")
                                ValueRow(title: "Найдовша серія", value: days(s.best))
                            }
                        }
                        if !s.top.isEmpty {
                            SectionTitle(text: "Найчастіше пропущено")
                            Card { VStack(spacing: 12) { ForEach(s.top, id: \.self) { ValueRow(title: $0.t, value: "\($0.n)×") } } }
                        }
                        NavigationLink { HistoryView() } label: {
                            Card { HStack { RowLabel(title: "Історія днів", symbol: "clock.arrow.circlepath"); Spacer(); Image(systemName: "chevron.right").font(.caption).foregroundStyle(.tertiary) } }
                        }
                        .buttonStyle(.plain)
                    } else {
                        EmptyNote(symbol: "chart.bar", text: range == .week ? "За цей тиждень ще немає відміток. Коли відмітиш першу справу, тут з’явиться підсумок." : "Ще немає відміток. Дні без жодної відмітки в підсумок не потрапляють.")
                    }
                    if let w = model.engine.work(), w.active || w.over { WorkSummaryCard(w: w) }
                    Text("Вільний час, канікули, скасовані й непідтверджені заняття не знижують результат.").font(.footnote).foregroundStyle(.secondary).padding(.horizontal, 4).padding(.top, 4)
                }
                .padding(.horizontal, DailySpace.edge).padding(.bottom, 32)
            }
            .background(DailyPalette.back)
            .navigationTitle("Статистика")
            .navigationBarTitleDisplayMode(.large)
        }
    }

    private func summary(_ s: VStats) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline, spacing: 10) {
                    Text("\(s.pct)%").font(.system(.largeTitle, design: .rounded).weight(.bold).monospacedDigit())
                    Text("справ відмічено").font(.subheadline).foregroundStyle(.secondary)
                }
                ProgressView(value: Double(s.done), total: Double(max(1, s.total))).tint(DailyPalette.accent)
                Text("Виконано \(s.done) з \(s.total) · пропущено \(s.missed) · без відмітки \(max(0, s.total - s.done - s.missed))").font(.subheadline.monospacedDigit())
                Text("Враховано \(days(s.days)) з відмітками.").font(.footnote).foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .combine)
    }

    @ViewBuilder private func planFact(_ s: VStats) -> some View {
        let college = s.college.present + s.college.absent + s.college.unknown
        if s.plan.gym + s.plan.spanish + college > 0 {
            SectionTitle(text: "План і факт")
            Card {
                VStack(spacing: 14) {
                    if s.plan.gym > 0 { ValueRow(title: "Тренування", value: "\(s.fact.gym) з \(s.plan.gym)", note: "Завершені з відміткою / заплановані, що вже минули") }
                    if s.plan.spanish > 0 { ValueRow(title: "Іспанська", value: "\(s.fact.spanish) з \(s.plan.spanish)", note: "Непідтверджені уроки не враховано") }
                    if college > 0 { ValueRow(title: "Коледж", value: "\(s.college.present) з \(college)", note: s.college.unknown > 0 ? "Днів без відмітки присутності: \(s.college.unknown)" : "Дні з присутністю") }
                }
            }
        }
    }

    private func chart(_ s: VStats) -> some View {
        Card {
            VStack(alignment: .leading, spacing: 10) {
                Text("Відмічено за день, %").font(.headline)
                Chart(s.series.suffix(30)) { x in
                    BarMark(x: .value("День", DailyFormat.date(x.key), unit: .day), y: .value("Відмічено, %", x.pct)).foregroundStyle(DailyPalette.accent).cornerRadius(3)
                }
                .chartYScale(domain: 0...100)
                .chartYAxis { AxisMarks(values: [0, 50, 100]) }
                .chartXAxis { AxisMarks(values: .automatic(desiredCount: 5)) { AxisGridLine(); AxisValueLabel(format: .dateTime.day().month(.defaultDigits).locale(DailyFormat.uk)) } }
                .frame(height: 160)
            }
        }
    }

    private func days(_ n: Int) -> String {
        let d = n % 10, h = n % 100
        return "\(n) " + (d == 1 && h != 11 ? "день" : (2...4).contains(d) && !(12...14).contains(h) ? "дні" : "днів")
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