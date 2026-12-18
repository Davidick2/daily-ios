import AppIntents
import Foundation
import WidgetKit
#if canImport(ActivityKit)
import ActivityKit
#endif

/// Дія над справою дня. Виконується у віджеті без відкриття застосунку.
struct BlockActionIntent: AppIntent {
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
        guard expectedDay.isEmpty || expectedDay == DailyFormat.key(Date()) else {
            WidgetCenter.shared.reloadAllTimelines()
            return .result()
        }
        if e.applyAction(ActionSpec(id: action, arg: arg, n: minutes), at: Date()) != nil {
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
    }
    var kind: String
}
#endif
