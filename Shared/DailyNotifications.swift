import Foundation
import UserNotifications

// MARK: - Локальні сповіщення

actor NotificationScheduler {
    static let shared = NotificationScheduler()
    static let category = "DAILY_BLOCK"
    private let center = UNUserNotificationCenter.current()

    nonisolated func registerCategories() {
        let done = UNNotificationAction(identifier: "done", title: "Виконано", options: [])
        let snooze = UNNotificationAction(identifier: "snooze", title: "+10 хв", options: [])
        let cat = UNNotificationCategory(identifier: Self.category, actions: [done, snooze], intentIdentifiers: [], options: [])
        UNUserNotificationCenter.current().setNotificationCategories([cat])
    }

    func requestAuthorization() async -> Bool {
        (try? await center.requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    var authorized: Bool {
        get async {
            let s = await center.notificationSettings()
            return s.authorizationStatus == .authorized || s.authorizationStatus == .provisional
        }
    }

    /// Виходи, заняття й питання плануються на 16 днів, решта заповнює найближчі дні.
    /// Разом до 60 штук і ще два нагадування про підпис (ліміт iOS — 64). Лише власні id з префіксом daily., без дублікатів.
    static let days = 16
    static let limit = 60
    private var syncing = false
    private var needsSync = false
    private var lastKey = ""

    func sync() async {
        if syncing { needsSync = true; return }
        syncing = true
        repeat {
            needsSync = false
            await syncOnce()
        } while needsSync
        syncing = false
    }

    private func syncOnce() async {
        guard await authorized else { lastKey = ""; return }
        let engine = Engine.shared
        engine.refreshIfNeeded()
        // Черга перебудовується, коли змінилися дані або почався новий день: інакше вона така сама.
        let key = "\(engine.revision)." + DailyFormat.key(DailyClock.now)
        guard key != lastKey else { return }
        lastKey = key
        DailyPerf.shared.notificationSyncs += 1
        var want = engine.hasPersonalData ? engine.notifications(from: DailyClock.now, days: Self.days, max: Self.limit) : []
        if engine.hasPersonalData, engine.bool("notify.on"), let end = SigningTerm.end { want += SigningTerm.reminders(end: end, now: DailyClock.now) }
        let wantIds = Set(want.map { $0.id })
        let pending = await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix("daily.") }
        var same = Set<String>()
        var drop: [String] = []
        for p in pending {
            guard wantIds.contains(p.identifier), let n = want.first(where: { $0.id == p.identifier }) else { drop.append(p.identifier); continue }
            let t = (p.trigger as? UNCalendarNotificationTrigger)?.nextTriggerDate()
            let at = DailyFormat.fromMs(n.at)
            if let t, abs(t.timeIntervalSince(at)) < 30, p.content.title == n.title, p.content.body == n.body { same.insert(p.identifier) } else { drop.append(p.identifier) }
        }
        if !drop.isEmpty { center.removePendingNotificationRequests(withIdentifiers: drop) }
        var cal = Calendar(identifier: .gregorian); cal.timeZone = DailyFormat.tz
        for n in want where !same.contains(n.id) {
            let c = UNMutableNotificationContent()
            c.title = n.title
            c.body = n.body
            c.sound = .default
            c.threadIdentifier = "daily." + n.cat
            c.userInfo = ["block": n.block, "key": String(n.id.split(separator: ".").dropFirst().first ?? "")]
            if !n.block.isEmpty && n.cat != "wake" { c.categoryIdentifier = Self.category }
            var comps = cal.dateComponents([.year, .month, .day, .hour, .minute], from: DailyFormat.fromMs(n.at))
            comps.timeZone = DailyFormat.tz
            let req = UNNotificationRequest(identifier: n.id, content: c, trigger: UNCalendarNotificationTrigger(dateMatching: comps, repeats: false))
            try? await center.add(req)
        }
    }

    func pendingCount() async -> Int { await center.pendingNotificationRequests().filter { $0.identifier.hasPrefix("daily.") }.count }
}

