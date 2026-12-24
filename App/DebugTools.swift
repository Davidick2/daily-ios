import SwiftUI

// Лише для симулятора: вигадані дані, час для знімків і лічильники. У збірку для iPhone не потрапляє.
#if targetEnvironment(simulator)
enum Fixture {
    /// DAILY_FIXTURE — шлях до вигаданого профілю. --daily-reset починає з чистого стану, --daily-empty лишає Daily без профілю.
    static func installIfAsked() {
        let p = ProcessInfo.processInfo, store = DataStore.shared, empty = p.arguments.contains("--daily-empty")
        let profile = p.environment["DAILY_FIXTURE"].flatMap { try? String(contentsOfFile: $0, encoding: .utf8) }
        guard empty || profile != nil else { return }
        if empty || p.arguments.contains("--daily-reset") {
            for u in [store.file, store.backup, store.defaults, store.snapshots, store.photos] { try? FileManager.default.removeItem(at: u) }
            UserDefaults.standard.removeObject(forKey: "daily.cook.session")
        }
        guard !empty, let text = profile, !FileManager.default.fileExists(atPath: store.defaults.path) else { return }
        try? Data(text.utf8).write(to: store.defaults, options: .atomic)
    }
}

/// Раз на секунду пише лічильники у Documents/perf.txt.
enum PerfLog {
    static func start() {
        guard ProcessInfo.processInfo.arguments.contains("--daily-perf") else { return }
        let url = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("perf.txt")
        Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
            try? DailyPerf.shared.report(builds: Engine.shared.builds).write(to: url, atomically: true, encoding: .utf8)
        }
    }
}

/// Усі розміри віджетів на одному екрані, для iPhone 17 і компактного iPhone.
struct WidgetGallery: View {
    @EnvironmentObject var model: AppModel
    var body: some View {
        let _ = model.tick
        ScrollView {
            if let v = model.engine.now() {
                VStack(spacing: 14) {
                    WidgetPreview(size: CGSize(width: 364, height: 170), v: v) { MediumView(v: v, next: 2, button: true) }
                    WidgetPreview(size: CGSize(width: 329, height: 155), v: v) { MediumView(v: v, next: 3, button: true) }
                    HStack { WidgetPreview(size: CGSize(width: 170, height: 170), v: v) { SmallView(v: v) }; WidgetPreview(size: CGSize(width: 155, height: 155), v: v) { SmallView(v: v) } }
                    WidgetPreview(size: CGSize(width: 364, height: 382), v: v) { LargeView(v: v, button: true) }
                    WidgetPreview(size: CGSize(width: 190, height: 96), v: v) { LockRectView(v: v) }
                }
                .padding(.vertical, 16).frame(maxWidth: .infinity)
            }
        }
        .background(DailyPalette.back)
    }
}

/// Лише для знімків у симуляторі: --daily-sheet work або --daily-sheet YYYY-MM-DD.
struct VisualTestSheet: ViewModifier {
    @State private var sheet: IdString?
    /// Перша вигадана страва, у якої є кроки.
    static var dish: VDish? { Engine.shared.dishes().first { !$0.steps.isEmpty } }
    func body(content: Content) -> some View {
        content
            .task {
                let a = ProcessInfo.processInfo.arguments
                if let i = a.firstIndex(of: "--daily-sheet"), a.indices.contains(i + 1), a[i + 1] != "none" { sheet = IdString(id: a[i + 1]) }
            }
            .sheet(item: $sheet) { x in
                switch x.id {
                case "work": NavigationStack { WorkView() }
                case "sleep": NavigationStack { SleepScreen(start: DailyFormat.key(DailyClock.now)) }
                case "ranges": NavigationStack { RangesScreen() }
                case "period": NavigationStack { PeriodScreen(from: Engine.shared.mode()?.from ?? "") }
                case "chores": NavigationStack { ChoresEditor() }
                case "notify": NavigationStack { NotificationSettings() }
                case "widget": WidgetGallery()
                case "meals": NavigationStack { MealsView() }
                case "dishes": NavigationStack { DishListView() }
                case "dish": if let d = VisualTestSheet.dish { NavigationStack { DishView(d: d, closable: true) } }
                case "cook": if let d = VisualTestSheet.dish { CookView(d: d) }
                default: DayEditor(key: x.id)
                }
            }
    }
}
#endif
