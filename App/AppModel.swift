import SwiftUI
import WidgetKit

enum AppTab: String, Hashable { case today, calendar, routine, stats, settings }

@MainActor
final class AppModel: ObservableObject {
    @Published var tab: AppTab = .today
    @Published var tick = 0
    @Published var haptic = 0
    @Published var now = Date()
    @Published var toast: String?
    @Published var openBlock: String?
    @Published var calendarKey: String?

    let engine = Engine.shared
    private var toastTask: Task<Void, Never>?

    var theme: ColorScheme? {
        switch engine.string("app.theme") { case "light": return .light; case "dark": return .dark; default: return nil }
    }

    /// Застосунок відкрито або повернувся з фону: перечитати дані, оновити історію, сповіщення та Live Activity.
    func refresh() {
        engine.refreshIfNeeded()
        engine.record()
        now = Date()
        tick += 1
        Task { await NotificationScheduler.shared.sync() }
        LiveActivityManager.shared.update()
    }

    func changed(_ message: String? = nil, persist: Bool = true) {
        guard !persist || engine.save() else { tick += 1; show("Дані змінилися або не вдалося зберегти. Спробуй ще раз."); return }
        haptic += 1
        now = Date()
        tick += 1
        if let m = message, !m.isEmpty { show(m) }
        Task { await NotificationScheduler.shared.sync() }
        LiveActivityManager.shared.update()
    }

    func act(_ a: ActionSpec, at date: Date = Date()) {
        guard let msg = engine.applyAction(a, at: date) else { show("Не вдалося зберегти дію"); return }
        changed(msg, persist: false)
    }

    func act(_ id: String, _ arg: String, n: Int = 0, at date: Date = Date()) {
        act(ActionSpec(id: id, arg: arg, n: n), at: date)
    }

    func set(_ path: String, _ value: Any) {
        if let r = engine.set(path, value), r.ok == false { show(r.err ?? "Не збережено"); tick += 1; return }
        changed()
    }

    func show(_ text: String) {
        toast = text
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(nanoseconds: 2_200_000_000)
            if !Task.isCancelled { self?.toast = nil }
        }
    }

    func open(url: URL) {
        guard url.scheme == "daily" else { return }
        switch url.host ?? "" {
        case "calendar": tab = .calendar
        case "routine": tab = .routine
        case "stats": tab = .stats
        case "settings": tab = .settings
        case "block":
            tab = .today
            openBlock = url.pathComponents.dropFirst().first
        default: tab = .today
        }
        refresh()
    }

    /// Дата для «сьогодні» у ключі рушія.
    var todayKey: String { DailyFormat.key(now) }
}
