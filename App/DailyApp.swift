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
                #if targetEnvironment(simulator)
                .modifier(VisualTestSheet())
                #endif
                .environmentObject(model)
                .environment(\.timeZone, DailyFormat.tz)
                .preferredColorScheme(model.theme)
                .tint(DailyPalette.accent)
                .onOpenURL { model.open(url: $0) }
                .task {
                    #if targetEnvironment(simulator)
                    let arguments = ProcessInfo.processInfo.arguments
                    if !arguments.contains("--daily-visual-test") {
                        _ = await NotificationScheduler.shared.requestAuthorization()
                    } else if let index = arguments.firstIndex(of: "--daily-tab"),
                              arguments.indices.contains(index + 1), let tab = AppTab(rawValue: arguments[index + 1]) {
                        model.tab = tab
                    }
                    #else
                    _ = await NotificationScheduler.shared.requestAuthorization()
                    #endif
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
        let _ = model.tick
        TabView(selection: $model.tab) {
            Tab("Сьогодні", systemImage: "sun.max", value: AppTab.today) { if model.engine.hasPersonalData { TodayView() } else { ImportRequiredView() } }
            Tab("Календар", systemImage: "calendar", value: AppTab.calendar) { if model.engine.hasPersonalData { CalendarScreen() } else { ImportRequiredView() } }
            Tab("Розпорядок", systemImage: "list.bullet.rectangle", value: AppTab.routine) { if model.engine.hasPersonalData { RoutineScreen() } else { ImportRequiredView() } }
            Tab("Статистика", systemImage: "chart.bar", value: AppTab.stats) { if model.engine.hasPersonalData { StatsScreen() } else { ImportRequiredView() } }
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

struct ImportRequiredView: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        NavigationStack {
            ContentUnavailableView {
                Label("Налаштуй Daily", systemImage: "calendar.badge.plus")
            } description: {
                Text("Імпортуй свій розклад, щоб активувати календар, нагадування та віджет.")
            } actions: {
                Button("Імпортувати дані") { model.tab = .settings }
                    .buttonStyle(DailyPrimaryButtonStyle())
            }
            .navigationTitle("Daily")
            .navigationBarTitleDisplayMode(.inline)
        }
    }
}
