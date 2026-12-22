import SwiftUI
import UIKit

enum AppTab: String, Hashable { case today, calendar, routine, stats, settings }

@MainActor
final class AppModel: ObservableObject {
    @Published var tab: AppTab = .today
    /// Зростає, коли змінилися дані або поточна справа. Між межами справ екран не перераховується.
    @Published var tick = 0
    @Published var haptic = 0
    @Published var now = DailyClock.now
    @Published var toast: String?
    @Published var openBlock: String?
    @Published var calendarKey: String?
    @Published var conflicts: [VConflict] = []

    let engine = Engine.shared
    private var toastTask: Task<Void, Never>?
    private var edgeTask: Task<Void, Never>?
    private var notifyTask: Task<Void, Never>?
    private var lastRefresh = Date.distantPast
    private var observers: [NSObjectProtocol] = []

    init() {
        observers.append(NotificationCenter.default.addObserver(forName: .dailyChanged, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor in self?.redraw() }
        })
        // Зміна доби, часового поясу або системного годинника.
        for name in [UIApplication.significantTimeChangeNotification, .NSSystemClockDidChange, .NSSystemTimeZoneDidChange] {
            observers.append(NotificationCenter.default.addObserver(forName: name, object: nil, queue: .main) { [weak self] _ in
                Task { @MainActor in self?.engine.clockChanged(); self?.refresh(force: true) }
            })
        }
    }

    var theme: ColorScheme? {
        switch engine.string("app.theme") { case "light": return .light; case "dark": return .dark; default: return nil }
    }

    /// Застосунок відкрито або повернувся з фону. Запуск викликає це двічі: другий виклик нічого не робить.
    func refresh(force: Bool = false) {
        guard force || Date().timeIntervalSince(lastRefresh) > 1 else { return }
        lastRefresh = Date()
        engine.refreshIfNeeded()
        engine.record()
        redraw()
        settle()
    }

    func changed(_ message: String? = nil, persist: Bool = true) {
        guard !persist || engine.save() else { redraw(); show("Дані змінилися або не вдалося зберегти. Спробуй ще раз."); return }
        haptic += 1
        redraw()
        if let m = message, !m.isEmpty { show(m) }
        settle()
    }

    private func redraw() {
        now = DailyClock.now
        tick += 1
        waitForEdge()
    }

    /// Нагадування перебудовуються один раз після серії правок.
    private func settle() {
        LiveActivityManager.shared.update()
        notifyTask?.cancel()
        notifyTask = Task {
            try? await Task.sleep(for: .milliseconds(700))
            guard !Task.isCancelled else { return }
            await NotificationScheduler.shared.sync()
        }
    }

    /// Один таймер до найближчої межі справ. Відлік і прогрес між межами малює система.
    private func waitForEdge() {
        edgeTask?.cancel()
        _ = engine.now()
        let wait = max(1, engine.nextEdge.timeIntervalSince(DailyClock.now) + 0.2)
        edgeTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(wait))
            guard !Task.isCancelled else { return }
            self?.redraw()
            LiveActivityManager.shared.update()
        }
    }

    /// У фоні застосунок нічого не рахує; відкладена черга нагадувань записується одразу.
    func pause() {
        edgeTask?.cancel()
        notifyTask?.cancel()
        let id = UIApplication.shared.beginBackgroundTask()
        Task {
            await NotificationScheduler.shared.sync()
            UIApplication.shared.endBackgroundTask(id)
        }
        lastRefresh = .distantPast
    }

    func act(_ a: ActionSpec, at date: Date = DailyClock.now) {
        guard let msg = engine.applyAction(a, at: date) else { redraw(); show("Не вдалося зберегти дію"); return }
        changed(msg, persist: false)
    }

    func act(_ id: String, _ arg: String, n: Int = 0, at date: Date = DailyClock.now) {
        act(ActionSpec(id: id, arg: arg, n: n), at: date)
    }

    func set(_ path: String, _ value: Any) { finish(engine.set(path, value)) }

    /// Спільне завершення для будь-якої зміни: помилка показується, успіх зберігається.
    @discardableResult func finish(_ r: VResult?, _ message: String? = nil) -> Bool {
        guard r?.ok == true else { show(r?.err ?? "Не збережено"); tick += 1; return false }
        changed(message ?? r?.msg)
        return true
    }

    func show(_ text: String) {
        toast = text
        UIAccessibility.post(notification: .announcement, argument: text)
        toastTask?.cancel()
        toastTask = Task { [weak self] in
            try? await Task.sleep(for: .seconds(2.2))
            if !Task.isCancelled { self?.toast = nil }
        }
    }

    func open(url: URL) {
        guard url.scheme == "daily" else { return }
        refresh()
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
    }

    /// Дата для «сьогодні» у ключі рушія.
    var todayKey: String { DailyFormat.key(now) }
}