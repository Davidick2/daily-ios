import SwiftUI
import UIKit
import UserNotifications

/// Таймер одного кроку. Час завершення справжній: після перезапуску відлік лишається точним.
struct CookTimer: Codable, Hashable, Identifiable {
    var id: Int
    var name: String
    var start: Date
    var end: Date
}

struct CookSession: Codable, Hashable {
    var dish: String
    var name: String
    var pict: String
    var step: Int
    var count: Int
    var timers: [CookTimer]
    var saved: Date
}

/// Що зараз готується. Крок і таймери переживають закриття екрана й перезапуск застосунку.
@MainActor
final class CookStore: ObservableObject {
    static let shared = CookStore()
    @Published private(set) var session: CookSession?
    /// Зростає, коли таймер добіг кінця: екран показує «Готово» без щосекундного перерахунку.
    @Published private(set) var rang = 0

    private let key = "daily.cook.session", life: TimeInterval = 6 * 3600
    private var wait: Task<Void, Never>?

    private init() {
        if let d = UserDefaults.standard.data(forKey: key), let s = try? JSONDecoder().decode(CookSession.self, from: d), Date().timeIntervalSince(s.saved) < life { session = s }
        watch()
    }

    func active(_ d: VDish) -> Bool { session?.dish == d.id }
    func running(_ step: Int) -> CookTimer? { session?.timers.first { $0.id == step } }

    /// Новий рецепт починається з першого кроку, той самий продовжується.
    func begin(_ d: VDish) {
        guard !d.steps.isEmpty else { return }
        if var s = session, s.dish == d.id {
            s.step = min(s.step, d.steps.count - 1); s.count = d.steps.count; save(s)
        } else {
            finish()
            save(CookSession(dish: d.id, name: d.name, pict: d.pict ?? "", step: 0, count: d.steps.count, timers: [], saved: Date()))
        }
    }

    func go(_ step: Int) {
        guard var s = session, step != s.step, (0..<s.count).contains(step) else { return }
        s.step = step; save(s)
    }

    func start(_ step: Int, seconds: Int, text: String) {
        guard var s = session, seconds > 0 else { return }
        s.timers.removeAll { $0.id == step }
        let t = CookTimer(id: step, name: "Крок \(step + 1)", start: Date(), end: Date().addingTimeInterval(TimeInterval(seconds)))
        s.timers.append(t); save(s); notify(s, t, text)
    }

    func addMinute(_ step: Int, text: String) {
        guard var s = session, let i = s.timers.firstIndex(where: { $0.id == step }) else { return }
        s.timers[i].end = max(Date(), s.timers[i].end).addingTimeInterval(60)
        save(s); notify(s, s.timers[i], text)
    }

    func stop(_ step: Int) {
        guard var s = session else { return }
        s.timers.removeAll { $0.id == step }; save(s)
        clear([note(s.dish, step)])
    }

    func finish() {
        guard let s = session else { return }
        clear(s.timers.map { note(s.dish, $0.id) })
        session = nil; wait?.cancel()
        UserDefaults.standard.removeObject(forKey: key)
    }

    /// Незавершене готування старше шести годин більше не пропонується.
    func refresh() { if let s = session, Date().timeIntervalSince(s.saved) >= life { finish() } }

    private func save(_ value: CookSession) {
        var s = value; s.saved = Date(); session = s
        if let d = try? JSONEncoder().encode(s) { UserDefaults.standard.set(d, forKey: key) }
        watch()
    }

    private func watch() {
        wait?.cancel()
        guard let next = session?.timers.map(\.end).filter({ $0 > Date() }).min() else { return }
        wait = Task { [weak self] in
            try? await Task.sleep(for: .seconds(max(0.1, next.timeIntervalSinceNow + 0.1)))
            guard !Task.isCancelled else { return }
            self?.rang += 1; self?.watch()
        }
    }

    // MARK: Сповіщення: одне місцеве на таймер, лунає й тоді, коли iPhone заблоковано.

    private func note(_ dish: String, _ step: Int) -> String { "cook.\(dish).\(step)" }
    private func clear(_ ids: [String]) {
        let c = UNUserNotificationCenter.current()
        c.removePendingNotificationRequests(withIdentifiers: ids); c.removeDeliveredNotifications(withIdentifiers: ids)
    }
    private func notify(_ s: CookSession, _ t: CookTimer, _ text: String) {
        #if targetEnvironment(simulator)
        if ProcessInfo.processInfo.arguments.contains("--daily-visual-test") { return }
        #endif
        let c = UNMutableNotificationContent()
        c.title = "Час вийшов · крок \(t.id + 1)"; c.subtitle = s.name; c.body = text
        c.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: max(1, t.end.timeIntervalSinceNow), repeats: false)
        UNUserNotificationCenter.current().add(UNNotificationRequest(identifier: note(s.dish, t.id), content: c, trigger: trigger))
    }
}

/// Режим готування: один крок на екрані, великий текст, таймери. Екран не гасне, доки він відкритий.
struct CookView: View {
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @ObservedObject private var store = CookStore.shared
    @State private var page = 0
    @State private var parts = false
    @State private var confirm = false
    let d: VDish

    private var last: Bool { page >= d.steps.count - 1 }

    var body: some View {
        VStack(spacing: 14) {
            top
            segments
            TabView(selection: $page) {
                ForEach(Array(d.steps.enumerated()), id: \.offset) { i, text in
                    CookPage(index: i, text: text, seconds: d.timer(i), next: i + 1 < d.steps.count ? d.steps[i + 1] : nil).tag(i)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: .never))
            others
            bottom
        }
        .padding(.vertical, 12)
        .background(DailyPalette.back.ignoresSafeArea())
        .onAppear {
            store.begin(d); page = store.session?.step ?? 0
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear { UIApplication.shared.isIdleTimerDisabled = false }
        .onChange(of: page) { _, p in store.go(p) }
        .sensoryFeedback(.selection, trigger: page)
        .sensoryFeedback(.warning, trigger: store.rang)
        .sheet(isPresented: $parts) { CookParts(d: d).presentationDetents([.medium, .large]) }
        .confirmationDialog("Таймер ще йде. Завершити готування?", isPresented: $confirm, titleVisibility: .visible) {
            Button("Завершити й зупинити таймер", role: .destructive) { close() }
        }
    }

    private var top: some View {
        HStack(spacing: 12) {
            Button { dismiss() } label: { Image(systemName: "chevron.down").font(.headline).frame(width: 44, height: 44).background(DailyPalette.surface, in: Circle()) }
                .accessibilityLabel("Згорнути готування")
            VStack(spacing: 1) {
                Text(d.name).font(.headline).lineLimit(2).multilineTextAlignment(.center).minimumScaleFactor(0.8)
                Text("Крок \(page + 1) з \(d.steps.count)").font(.subheadline.monospacedDigit()).foregroundStyle(DailyPalette.quiet)
            }
            .frame(maxWidth: .infinity)
            .accessibilityElement(children: .combine)
            Button { parts = true } label: { Image(systemName: "list.bullet").font(.headline).frame(width: 44, height: 44).background(DailyPalette.surface, in: Circle()) }
                .accessibilityLabel("Інгредієнти")
        }
        .buttonStyle(.plain)
        .padding(.horizontal, DailySpace.edge)
    }

    private var segments: some View {
        HStack(spacing: 5) {
            ForEach(d.steps.indices, id: \.self) { i in Capsule().fill(i <= page ? DailyTone.food.color : Color.primary.opacity(0.14)).frame(height: 6) }
        }
        .padding(.horizontal, DailySpace.edge)
        .accessibilityHidden(true)
    }

    /// Таймери інших кроків: дотик повертає до того кроку.
    @ViewBuilder private var others: some View {
        let list = (store.session?.timers ?? []).filter { $0.id != page }
        if !list.isEmpty {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(list) { t in
                        Button { turn(t.id) } label: {
                            HStack(spacing: 6) {
                                Image(systemName: t.end > Date() ? "timer" : "bell.fill")
                                Text(t.name)
                                if t.end > Date() { Text(timerInterval: t.start...t.end, countsDown: true).monospacedDigit().frame(minWidth: 44) } else { Text("готово") }
                            }
                            .font(.subheadline.weight(.semibold)).foregroundStyle(DailyTone.food.color)
                            .padding(.horizontal, 14).frame(minHeight: 44).background(DailyTone.food.soft, in: Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, DailySpace.edge)
            }
            .fixedSize(horizontal: false, vertical: true)
        }
    }

    private var bottom: some View {
        HStack(spacing: 10) {
            if page > 0 {
                Button { turn(page - 1) } label: { Image(systemName: "arrow.left").font(.headline).frame(width: 54, height: 54).background(DailyPalette.surface, in: Circle()) }
                    .buttonStyle(.plain).accessibilityLabel("Попередній крок")
            }
            Button {
                if !last { turn(page + 1) } else if (store.session?.timers ?? []).contains(where: { $0.end > Date() }) { confirm = true } else { close() }
            } label: { Label(last ? "Готово" : "Далі", systemImage: last ? "checkmark" : "arrow.right").frame(maxWidth: .infinity) }
                .buttonStyle(DailyPrimaryButtonStyle(tone: .food))
                .accessibilityIdentifier("cook.next")
        }
        .padding(.horizontal, DailySpace.edge)
    }

    private func turn(_ i: Int) { withAnimation(reduceMotion ? nil : .snappy) { page = i } }
    private func close() { store.finish(); dismiss() }
}

/// Один крок: великий номер, великий текст і таймер, якщо в кроці є тривалість.
private struct CookPage: View {
    @ObservedObject private var store = CookStore.shared
    let index: Int
    let text: String
    let seconds: Int
    let next: String?

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 20) {
                Text("\(index + 1)").font(.system(size: 64, weight: .heavy, design: .rounded)).foregroundStyle(DailyTone.food.color).accessibilityHidden(true)
                Text(DailyFormat.glue(text)).font(.title2.weight(.semibold)).lineSpacing(5).fixedSize(horizontal: false, vertical: true)
                if let t = store.running(index) { clock(t) }
                else if seconds > 0 {
                    Button { store.start(index, seconds: seconds, text: text) } label: { Label("Таймер " + CookLength.text(seconds), systemImage: "timer") }
                        .buttonStyle(CookChipStyle())
                        .accessibilityIdentifier("cook.timer")
                }
            }
            .padding(24)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(DailyPalette.surface, in: RoundedRectangle(cornerRadius: 30, style: .continuous))
            .padding(.horizontal, DailySpace.edge)
            if let next {
                VStack(alignment: .leading, spacing: 4) {
                    Text("Потім").font(.subheadline.weight(.bold)).foregroundStyle(DailyTone.food.color)
                    Text(DailyFormat.glue(next)).font(.body).foregroundStyle(DailyPalette.quiet).fixedSize(horizontal: false, vertical: true)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.horizontal, 24 + DailySpace.edge).padding(.top, 14)
                .accessibilityElement(children: .combine)
            }
        }
        .scrollBounceBehavior(.basedOnSize)
    }

    @ViewBuilder private func clock(_ t: CookTimer) -> some View {
        let going = t.end > Date()
        VStack(alignment: .leading, spacing: 12) {
            if going {
                Text(timerInterval: t.start...t.end, countsDown: true)
                    .font(.system(size: 56, weight: .bold, design: .rounded).monospacedDigit()).lineLimit(1).minimumScaleFactor(0.5)
                    .foregroundStyle(DailyTone.food.color)
            } else {
                Label("Час вийшов", systemImage: "bell.fill").font(.title.weight(.bold)).foregroundStyle(DailyTone.food.color)
            }
            HStack(spacing: 8) {
                Button("+1 хв") { store.addMinute(index, text: text) }
                Button(going ? "Зупинити" : "Прибрати") { store.stop(index) }
            }
            .buttonStyle(CookChipStyle())
        }
    }
}

struct CookChipStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(.headline.monospacedDigit()).foregroundStyle(DailyTone.food.color)
            .padding(.horizontal, 18).frame(minHeight: 48)
            .background(DailyTone.food.color.opacity(configuration.isPressed ? 0.28 : 0.16), in: Capsule())
            .contentShape(Capsule())
    }
}

/// Склад страви поверх кроку, щоб не виходити з готування.
private struct CookParts: View {
    @Environment(\.dismiss) private var dismiss
    let d: VDish
    var body: some View {
        NavigationStack {
            List { ForEach(d.ingText, id: \.self) { Text($0) } }
                .navigationTitle("Інгредієнти").navigationBarTitleDisplayMode(.inline)
                .toolbar { ToolbarItem(placement: .confirmationAction) { Button("Готово") { dismiss() } } }
        }
    }
}

/// «Готуєш: …» на головному екрані, доки рецепт не завершено.
struct CookResumeCard: View {
    @EnvironmentObject var model: AppModel
    @ObservedObject private var store = CookStore.shared
    @State private var cooking: VDish?
    var body: some View {
        Group {
            if let s = store.session, let d = model.engine.dishes().first(where: { $0.id == s.dish }), !d.steps.isEmpty {
                Button { cooking = d } label: {
                    HStack(spacing: 12) {
                        Text(s.pict).font(.title).accessibilityHidden(true)
                        VStack(alignment: .leading, spacing: 1) {
                            Text("Готуєш: " + s.name).font(.headline).lineLimit(2).multilineTextAlignment(.leading)
                            HStack(spacing: 6) {
                                Text("Крок \(min(s.step + 1, d.steps.count)) з \(d.steps.count)")
                                if let t = s.timers.filter({ $0.end > Date() }).min(by: { $0.end < $1.end }) {
                                    Image(systemName: "timer"); Text(timerInterval: t.start...t.end, countsDown: true).frame(maxWidth: 70, alignment: .leading)
                                }
                            }
                            .font(.subheadline.monospacedDigit()).foregroundStyle(DailyPalette.quiet)
                        }
                        Spacer(minLength: 8)
                        Text("Далі").font(.subheadline.weight(.bold)).foregroundStyle(DailyTone.food.on).padding(.horizontal, 14).padding(.vertical, 8).background(DailyTone.food.color, in: Capsule())
                    }
                    .padding(14)
                    .background { RoundedRectangle(cornerRadius: DailySpace.radius, style: .continuous).fill(DailyPalette.surface); RoundedRectangle(cornerRadius: DailySpace.radius, style: .continuous).fill(DailyTone.food.soft) }
                    .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityIdentifier("cook.resume")
            }
        }
        .onAppear { store.refresh() }
        .fullScreenCover(item: $cooking) { CookView(d: $0) }
    }
}
