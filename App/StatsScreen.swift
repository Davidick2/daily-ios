import SwiftUI
import Charts

enum StatRange: String, CaseIterable, Identifiable { case day = "День", week = "Тиждень", month = "Місяць"; var id: String { rawValue } }

/// Лише справжні відмітки: дні, у яких нічого не відмічено, у статистику не потрапляють.
struct StatsScreen: View {
    @EnvironmentObject var model: AppModel
    @State private var range: StatRange = .week

    var body: some View {
        NavigationStack {
            let _ = model.tick
            let to = model.todayKey
            let from = DailyFormat.key(DailyFormat.calendar.date(byAdding: .day, value: range == .day ? 0 : range == .week ? -6 : -29, to: Date()) ?? Date())
            let s = model.engine.stats(from: from, to: to)
            ScrollView {
                VStack(spacing: 12) {
                    if let w = model.engine.work(), w.active || w.over { WorkSummaryCard(w: w) }
                    Picker("Період", selection: $range) { ForEach(StatRange.allCases) { Text($0.rawValue).tag($0) } }.pickerStyle(.segmented)
                    if let s, s.days > 0 {
                        Card {
                            HStack(spacing: 18) {
                                ZStack { ProgressRing(value: Double(s.pct) / 100, line: 9); Text("\(s.pct)%").font(.title3.weight(.bold).monospacedDigit()) }
                                    .frame(width: 84, height: 84)
                                VStack(alignment: .leading, spacing: 6) {
                                    Text("Виконано \(s.done) з \(s.total)").font(.headline)
                                    Text("Пропущено: \(s.missed)").font(.subheadline).foregroundStyle(.secondary)
                                    Text("Днів з відмітками: \(s.days)").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                        }
                        if range != .day && s.series.count > 1 {
                            Card {
                                VStack(alignment: .leading, spacing: 8) {
                                    Text("Виконання по днях").font(.subheadline.weight(.semibold))
                                    Chart(s.series) { x in
                                        BarMark(x: .value("День", String(x.key.suffix(2))), y: .value("%", x.pct)).foregroundStyle(DailyPalette.accent).cornerRadius(3)
                                    }
                                    .chartYScale(domain: 0...100)
                                    .frame(height: 150)
                                }
                            }
                        }
                        HStack(spacing: 12) {
                            StatTile(title: "Серія", value: "\(s.streak)", note: "днів ≥ \(s.threshold)%")
                            StatTile(title: "Рекорд", value: "\(s.best)", note: "днів поспіль")
                        }
                        HStack(spacing: 12) {
                            StatTile(title: "Тренування", value: s.gym.planned > 0 ? "\(s.gym.done)/\(s.gym.planned)" : "—", note: "відвідано за фактом")
                            StatTile(title: "Коледж", value: "\(s.college.present)", note: "присутній · \(s.college.absent) пропущено")
                        }
                        if s.college.unknown > 0 {
                            Text("\(s.college.unknown) навчальних днів без відмітки присутності.").font(.caption).foregroundStyle(.secondary)
                        }
                        if !s.top.isEmpty {
                            Card {
                                VStack(alignment: .leading, spacing: 10) {
                                    Text("Найчастіше пропущено").font(.subheadline.weight(.semibold))
                                    ForEach(s.top, id: \.self) { t in
                                        HStack { Text(t.t); Spacer(); Text("\(t.n)×").monospacedDigit().foregroundStyle(.secondary) }.font(.subheadline)
                                    }
                                }
                            }
                        }
                        NavigationLink { HistoryView() } label: {
                            Card { HStack { Label("Історія днів", systemImage: "clock.arrow.circlepath"); Spacer(); Image(systemName: "chevron.right").foregroundStyle(.tertiary) } }
                        }
                        .buttonStyle(.plain)
                    } else {
                        EmptyNote(symbol: "chart.bar", text: "Тут з'явиться статистика, коли ти почнеш відмічати справи.\nDaily не рахує дні, у яких нічого не відмічено.")
                    }
                }
                .padding(.horizontal, 16).padding(.bottom, 24)
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Статистика")
            .navigationBarTitleDisplayMode(.large)
        }
    }
}

struct StatTile: View {
    let title: String
    let value: String
    let note: String
    var body: some View {
        Card {
            VStack(alignment: .leading, spacing: 4) {
                Text(title).font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(value).font(.title2.weight(.bold).monospacedDigit()).contentTransition(.numericText())
                Text(note).font(.caption).foregroundStyle(.secondary).lineLimit(2)
            }
        }
    }
}

/// Історія за 90 днів: лише дні з відмітками.
struct HistoryView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let s = model.engine.stats(from: DailyFormat.key(DailyFormat.calendar.date(byAdding: .day, value: -400, to: Date()) ?? Date()), to: model.todayKey)
        List {
            ForEach((s?.series ?? []).reversed()) { x in
                Button {
                    model.calendarKey = x.key; model.tab = .calendar
                } label: {
                    HStack {
                        Text(DailyFormat.title(DailyFormat.date(x.key)))
                        Spacer()
                        Text("\(x.d)/\(x.t)").foregroundStyle(.secondary).monospacedDigit()
                        Text("\(x.pct)%").monospacedDigit().frame(width: 48, alignment: .trailing)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .navigationTitle("Історія")
    }
}
