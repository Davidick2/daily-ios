import SwiftUI
import UserNotifications
import AppIntents

final class AppDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        NotificationScheduler.shared.registerCategories()
        return true
    }

    func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        [.banner, .sound, .list]
    }

    /// Кнопки «Виконано» і «+10 хв» у сповіщенні.
    func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        let block = response.notification.request.content.userInfo["block"] as? String ?? ""
        guard !block.isEmpty else { return }
        let expectedKey = response.notification.request.content.userInfo["key"] as? String ?? ""
        guard expectedKey.isEmpty || expectedKey == DailyFormat.key(Date()) else { return }
        let e = Engine.shared
        e.refreshIfNeeded()
        switch response.actionIdentifier {
        case "done": e.applyAction(ActionSpec(id: "done", arg: block))
        case "snooze": e.applyAction(ActionSpec(id: "snooze", arg: block, n: 10))
        default: return
        }
        await NotificationScheduler.shared.sync()
    }
}

@main
struct DailyApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) var delegate
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .environment(\.timeZone, DailyFormat.tz)
                .preferredColorScheme(model.theme)
                .tint(.primary)
                .onOpenURL { model.open(url: $0) }
                .task {
                    _ = await NotificationScheduler.shared.requestAuthorization()
                    model.refresh()
                }
        }
        .onChange(of: phase) { _, p in if p == .active { model.refresh() } }
    }
}

struct DailyShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: CurrentActivityIntent(), phrases: ["Що зараз у \(.applicationName)", "What now in \(.applicationName)"],
                    shortTitle: "Що зараз", systemImageName: "clock")
        AppShortcut(intent: CompleteCurrentIntent(), phrases: ["Виконано в \(.applicationName)", "Done in \(.applicationName)"],
                    shortTitle: "Виконано", systemImageName: "checkmark.circle")
    }
}

struct RootView: View {
    @EnvironmentObject var model: AppModel

    var body: some View {
        TabView(selection: $model.tab) {
            Tab("Сьогодні", systemImage: "sun.max", value: AppTab.today) { TodayView() }
            Tab("Календар", systemImage: "calendar", value: AppTab.calendar) { CalendarScreen() }
            Tab("Розпорядок", systemImage: "list.bullet.rectangle", value: AppTab.routine) { RoutineScreen() }
            Tab("Статистика", systemImage: "chart.bar", value: AppTab.stats) { StatsScreen() }
            Tab("Налаштування", systemImage: "gearshape", value: AppTab.settings) { SettingsScreen() }
        }
        .overlay(alignment: .top) {
            if let t = model.toast {
                Text(t)
                    .font(.subheadline.weight(.medium))
                    .padding(.horizontal, 16).padding(.vertical, 10)
                    .glassEffect(.regular, in: Capsule())
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.snappy, value: model.toast)
        .sensoryFeedback(.success, trigger: model.haptic)
    }
}
