import AppIntents
import Foundation
import WidgetKit
#if canImport(ActivityKit)
import ActivityKit
#endif

/// Подвійний дотик до кнопки віджета не повинен двічі відкласти справу чи перестрибнути крок.
enum TapGuard {
    private struct Tap: Codable { var key: String; var at: Date }
    static func isRepeat(_ key: String) -> Bool {
        let url = DataStore.shared.dir.appendingPathComponent("tap.json"), now = Date()
        return DataStore.shared.exclusive { () -> Bool in
            if let d = try? Data(contentsOf: url), let last = try? JSONDecoder().decode(Tap.self, from: d),
               last.key == key, abs(now.timeIntervalSince(last.at)) < 1.5 { return true }
            try? JSONEncoder().encode(Tap(key: key, at: now)).write(to: url, options: .atomic)
            return false
        } ?? false
    }
}

/// Дія над справою дня. LiveActivityIntent система виконує у процесі застосунку, не показуючи його:
/// так одна дія одразу оновлює дані, віджет, Live Activity і нагадування.
struct BlockActionIntent: LiveActivityIntent {
    static var title: LocalizedStringResource = "Дія Daily"
    static var description = IntentDescription("Відмітити справу в розкладі Daily.")
    static var isDiscoverable: Bool = false
    static var openAppWhenRun: Bool = false

    @Parameter(title: "Дія") var action: String
    @Parameter(title: "Справа") var arg: String
    @Parameter(title: "Хвилини") var minutes: Int
    @Parameter(title: "Дата") var expectedDay: String

    init() {
        self.action = "done"
        self.arg = ""
        self.minutes = 0
        self.expectedDay = ""
    }

    init(action: String, arg: String, minutes: Int = 0, expectedDay: String = "") {
        self.action = action
        self.arg = arg
        self.minutes = minutes
        self.expectedDay = expectedDay
    }

    func perform() async throws -> some IntentResult {
        guard DailyShared.isShared else { return .result() }
        let e = Engine.shared
        e.refreshIfNeeded()
        guard e.hasPersonalData else { return .result() }
        guard expectedDay.isEmpty || expectedDay == DailyFormat.key(DailyClock.now) else {
            e.reloadWidgetsIfNeeded(force: true)
            return .result()
        }
        guard !TapGuard.isRepeat([expectedDay, action, arg, String(minutes)].joined(separator: "|")) else { return .result() }
        if e.applyAction(ActionSpec(id: action, arg: arg, n: minutes), at: DailyClock.now) != nil {
            LiveActivityManager.shared.update()
            NotificationCenter.default.post(name: .dailyChanged, object: nil)
            await NotificationScheduler.shared.sync()
        }
        return .result()
    }
}

/// «Що зараз за розкладом?» для Siri, Spotlight і кнопки дії.
struct CurrentActivityIntent: AppIntent {
    static var title: LocalizedStringResource = "Що зараз у Daily"
    static var description = IntentDescription("Поточна та наступна справа з розкладу.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        Engine.shared.refreshIfNeeded()
        guard Engine.shared.hasPersonalData else { return .result(dialog: "Спочатку імпортуй свої дані в Daily") }
        guard let v = Engine.shared.view() else { return .result(dialog: "Розклад недоступний") }
        var text = v.title + (v.time.isEmpty ? "" : ", " + v.time)
        if let n = v.next { text += ". Далі: " + n.t + (n.at.isEmpty ? "" : " о " + n.at) }
        return .result(dialog: "\(text)")
    }
}

/// Позначити поточну справу виконаною.
struct CompleteCurrentIntent: AppIntent {
    static var title: LocalizedStringResource = "Виконати поточну справу"
    static var description = IntentDescription("Відмічає поточну справу Daily як виконану.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let e = Engine.shared
        e.refreshIfNeeded()
        guard e.hasPersonalData else { return .result(dialog: "Спочатку імпортуй свої дані в Daily") }
        guard let v = e.view(), let a = v.mainAction else { return .result(dialog: "Зараз нічого відмічати") }
        guard let msg = e.applyAction(ActionSpec(id: a.id, arg: a.arg, n: a.n)) else { return .result(dialog: "Не вдалося зберегти дію") }
        LiveActivityManager.shared.update()
        NotificationCenter.default.post(name: .dailyChanged, object: nil)
        await NotificationScheduler.shared.sync()
        let reply = msg.isEmpty ? "Готово" : msg
        return .result(dialog: "\(reply)")
    }
}

// MARK: - Live Activity

#if canImport(ActivityKit)
struct DailyActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var title: String
        var sub: String
        var icon: String
        var start: Date
        var end: Date
        var next: String
        var blockId: String
        var action: String
        var actionTitle: String
        var arg: String
        var day: String
        /// Що саме відлічує таймер: «до кінця», «до виходу».
        var caption: String
        /// Категорія справи: задає колір. Старіші активності її не мають.
        var cat: String?
    }
    var kind: String
}

// MARK: - Live Activity: дорога, коледж, практика, тренування, іспанська

final class LiveActivityManager: @unchecked Sendable {
    static let shared = LiveActivityManager()
    private let kinds: Set<String> = ["transport", "car", "college", "gym", "spanish", "mealprep", "work", "walk"]

    func update() {
        guard Bundle.main.bundleURL.pathExtension != "appex", ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let e = Engine.shared
        let current = Activity<DailyActivityAttributes>.activities
        let enabled = e.hasPersonalData && ((e.value("app.liveActivities") as? NSNumber)?.boolValue ?? true)
        guard enabled, let v = e.now(), kinds.contains(v.cat), !v.ask, let end = v.target else {
            for a in current { Task { await a.end(nil, dismissalPolicy: .immediate) } }
            return
        }
        let main = v.mainAction, start = min(v.curStart, end.addingTimeInterval(-60))
        let state = DailyActivityAttributes.ContentState(
            title: v.title, sub: v.sub, icon: v.symbol, start: start, end: end,
            next: v.next.map { $0.at.isEmpty ? $0.t : $0.at + " · " + $0.t } ?? "", blockId: v.id,
            action: main?.id ?? "", actionTitle: main?.t ?? "", arg: main?.arg ?? "", day: v.key, caption: v.targetText, cat: v.leaveSoon && v.cdMs > 0 ? "walk" : v.cat)
        let content = ActivityContent(state: state, staleDate: end.addingTimeInterval(15 * 60))
        if let a = current.first(where: { $0.attributes.kind == v.cat }) {
            // Той самий вміст не надсилається повторно.
            if a.content.state != state { DailyPerf.shared.activityUpdates += 1; Task { await a.update(content) } }
            for other in current where other.id != a.id { Task { await other.end(nil, dismissalPolicy: .immediate) } }
        } else {
            for a in current { Task { await a.end(nil, dismissalPolicy: .immediate) } }
            DailyPerf.shared.activityUpdates += 1
            _ = try? Activity.request(attributes: DailyActivityAttributes(kind: v.cat), content: content, pushType: nil)
        }
    }
}
#endif
