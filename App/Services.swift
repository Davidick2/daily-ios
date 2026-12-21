import Foundation
import ActivityKit

// MARK: - Live Activity: дорога, коледж, тренування, іспанська

final class LiveActivityManager {
    static let shared = LiveActivityManager()
    private let kinds: Set<String> = ["transport", "car", "college", "gym", "spanish", "mealprep", "work", "walk"]

    func update() {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }
        let e = Engine.shared
        let enabled = e.hasPersonalData && ((e.value("app.liveActivities") as? NSNumber)?.boolValue ?? true)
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
