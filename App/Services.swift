import Foundation
import UserNotifications
import ActivityKit

// MARK: - Локальні сповіщення

final class NotificationScheduler {
    static let shared = NotificationScheduler()
    static let category = "DAILY_BLOCK"
    private let center = UNUserNotificationCenter.current()

    func registerCategories() {
        let done = UNNotificationAction(identifier: "done", title: "Виконано", options: [])
        let snooze = UNNotificationAction(identifier: "snooze", title: "+10 хв", options: [])
        let cat = UNNotificationCategory(identifier: Self.category, actions: [done, snooze], intentIdentifiers: [], options: [])
        center.setNotificationCategories([cat])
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

    /// Плани на 5 днів, до 55 штук (ліміт iOS 64). Лише власні id з префіксом daily., без дублікатів.
    func sync() async {
        guard await authorized else { return }
        let want = Engine.shared.notifications(from: Date(), days: 5, max: 55)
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

// MARK: - Live Activity: дорога, коледж, тренування, іспанська

final class LiveActivityManager {
    static let shared = LiveActivityManager()
    private let kinds: Set<String> = ["transport", "car", "college", "gym", "spanish", "mealprep"]

    func update() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let e = Engine.shared
        let enabled = (e.value("app.liveActivities") as? NSNumber)?.boolValue ?? true
        let v = e.view()
        let current = Activity<DailyActivityAttributes>.activities
        guard enabled, let v, kinds.contains(v.cat), v.curEnd > Date() else {
            for a in current { Task { await a.end(nil, dismissalPolicy: .immediate) } }
            return
        }
        let main = v.mainAction
        let state = DailyActivityAttributes.ContentState(
            title: v.title, sub: v.sub, icon: v.symbol, start: v.curStart, end: max(v.curEnd, v.curStart.addingTimeInterval(60)),
            next: v.next.map { $0.at.isEmpty ? $0.t : $0.at + " · " + $0.t } ?? "", blockId: v.id,
            action: main?.id ?? "", actionTitle: main?.t ?? "")
        let content = ActivityContent(state: state, staleDate: v.curEnd.addingTimeInterval(15 * 60))
        if let a = current.first(where: { $0.attributes.kind == v.cat }) {
            Task { await a.update(content) }
            for other in current where other.id != a.id { Task { await other.end(nil, dismissalPolicy: .immediate) } }
        } else {
            for a in current { Task { await a.end(nil, dismissalPolicy: .immediate) } }
            _ = try? Activity.request(attributes: DailyActivityAttributes(kind: v.cat), content: content, pushType: nil)
        }
    }
}
