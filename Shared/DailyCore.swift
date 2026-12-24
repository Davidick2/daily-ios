import Foundation
import JavaScriptCore
import WidgetKit
import UIKit
import Darwin

// MARK: - Спільний контейнер застосунку та віджетів

enum DailyShared {
    static let defaultGroup = "group.ua.daily.app"
    static let version = "3.1"

    /// Застосунок і віджет усередині нього: у розширенні Bundle.main вказує на .appex.
    static var appBundle: Bundle {
        let url = Bundle.main.bundleURL
        if url.pathExtension == "appex", let b = Bundle(url: url.deletingLastPathComponent().deletingLastPathComponent()) { return b }
        return Bundle.main
    }

    /// App Group. Інструменти безкоштовного підписання можуть змінити ідентифікатор групи,
    /// AltStore записує новий у ALTAppGroups. Тому перевіряються всі варіанти.
    static let groupURL: URL? = {
        var ids: [String]
        if let signed = SigningInfo.commonGroups {
            // Both signatures were readable: only try the groups actually granted to both targets.
            ids = signed
        } else {
            ids = SigningInfo.app.profileGroups ?? []
            for b in [Bundle.main, appBundle] {
                if let list = b.object(forInfoDictionaryKey: "ALTAppGroups") as? [String] { ids.append(contentsOf: list) }
            }
            ids.append(defaultGroup)
            if let bid = appBundle.bundleIdentifier { ids.append("group." + bid) }
        }
        for id in ids {
            if let u = FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: id) {
                let folder = u.appendingPathComponent("Daily", isDirectory: true)
                do {
                    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
                    if FileManager.default.isWritableFile(atPath: folder.path) { return u }
                } catch { continue }
            }
        }
        return nil
    }()

    static var containerURL: URL {
        groupURL ?? FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
    }
    /// Застосунок і віджет бачать ті самі дані: через App Group або через спільний Keychain.
    static var isShared: Bool { groupURL != nil || KeychainBridge.group != nil }
}

/// Поточний час розкладу. У симуляторі його можна задати для знімків і тестів; на iPhone це завжди справжній час.
enum DailyClock {
    #if targetEnvironment(simulator)
    static let offset: TimeInterval = {
        guard let s = ProcessInfo.processInfo.environment["DAILY_CLOCK"], s.count == 16 else { return 0 }
        return DailyFormat.date(String(s.prefix(10)), minute: DailyFormat.minutes(String(s.suffix(5)))).timeIntervalSince(Date())
    }()
    static var now: Date { Date().addingTimeInterval(offset) }
    #else
    static var now: Date { Date() }
    #endif
}

// MARK: - Файл даних

final class DataStore {
    static let shared = DataStore()
    let dir: URL
    private let accessLock = NSRecursiveLock()
    private var lockDepth = 0
    private var lockDescriptor: Int32 = -1
    var file: URL { dir.appendingPathComponent("db.json") }
    var backup: URL { dir.appendingPathComponent("db.bak.json") }
    /// Імпортований файл даних (розклад, раціон, засоби). Без нього працюють демо-дані зі збірки.
    var defaults: URL { dir.appendingPathComponent("defaults.json") }
    var photos: URL { dir.appendingPathComponent("photos", isDirectory: true) }
    var snapshots: URL { dir.appendingPathComponent("backups", isDirectory: true) }

    private init() {
        dir = DailyShared.containerURL.appendingPathComponent("Daily", isDirectory: true)
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        // A corrected signing profile may make the group available after a previous local-only install.
        if DailyShared.groupURL != nil && Bundle.main.bundleURL.pathExtension != "appex" {
            let fm = FileManager.default
            let old = fm.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("Daily", isDirectory: true)
            if old != dir {
                _ = exclusive {
                    guard !fm.fileExists(atPath: file.path), !fm.fileExists(atPath: defaults.path) else { return }
                    for name in ["defaults.json", "db.json", "db.bak.json", "photos", "backups"] {
                        let source = old.appendingPathComponent(name)
                        if fm.fileExists(atPath: source.path) {
                            try? fm.copyItem(at: source, to: dir.appendingPathComponent(name))
                        }
                    }
                }
            }
        }
    }

    // Both the app and widget use the same advisory lock in the shared container.
    func exclusive<T>(_ body: () -> T) -> T? {
        accessLock.lock(); defer { accessLock.unlock() }
        if lockDepth == 0 {
            let path = dir.appendingPathComponent("db.lock").path
            let fd = path.withCString { Darwin.open($0, O_CREAT | O_RDWR, mode_t(S_IRUSR | S_IWUSR)) }
            guard fd >= 0 else { return nil }
            guard Darwin.lockf(fd, F_LOCK, 0) == 0 else { Darwin.close(fd); return nil }
            lockDescriptor = fd
        }
        lockDepth += 1
        defer {
            lockDepth -= 1
            if lockDepth == 0 {
                Darwin.close(lockDescriptor)
                lockDescriptor = -1
            }
        }
        return body()
    }

    func read(_ url: URL) -> String? {
        guard let d = try? Data(contentsOf: url), let s = String(data: d, encoding: .utf8), !s.isEmpty else { return nil }
        return s
    }

    var modified: Date? {
        (try? FileManager.default.attributesOfItem(atPath: file.path))?[.modificationDate] as? Date
    }

    // MARK: обмін через Keychain, коли немає App Group

    private var known: [String: String] {
        get { (try? JSONDecoder().decode([String: String].self, from: Data(contentsOf: dir.appendingPathComponent("bridge.json")))) ?? [:] }
        set { try? JSONEncoder().encode(newValue).write(to: dir.appendingPathComponent("bridge.json"), options: .atomic) }
    }

    /// Відбиток файла рахується заново лише тоді, коли файл змінився.
    private struct Print { var modified: Date; var size: Int; var revision: String }
    private var prints: [String: Print] = [:]
    private func localRevision(_ name: String, _ url: URL) -> String? {
        guard let a = try? FileManager.default.attributesOfItem(atPath: url.path), let m = a[.modificationDate] as? Date, let n = (a[.size] as? NSNumber)?.intValue else { return nil }
        if let p = prints[name], p.modified == m, p.size == n { return p.revision }
        guard let data = try? Data(contentsOf: url) else { return nil }
        let r = KeychainBridge.hash(data)
        prints[name] = Print(modified: m, size: n, revision: r)
        return r
    }

    /// Звірити файли цього процесу зі спільною версією. Локальна зміна надсилається,
    /// зміна з іншого процесу (застосунок або віджет) записується сюди.
    @discardableResult func sync() -> Bool {
        guard KeychainBridge.group != nil else { return true }
        return exclusive { () -> Bool in
            let before = known
            var revisions = before, ok = true, pulled = false
            // Спочатку розклад, потім відмітки: історія не повинна випередити дані, до яких належить.
            for (name, url) in [("defaults", defaults), ("db", file)] {
                let mine = localRevision(name, url)
                let shared = KeychainBridge.revision(name)
                if let shared, shared == mine {
                    revisions[name] = shared
                } else if let shared, shared != before[name] || mine == nil {
                    guard let data = KeychainBridge.read(name), KeychainBridge.hash(data) == shared,
                          (try? data.write(to: url, options: .atomic)) != nil else { ok = false; continue }
                    revisions[name] = shared
                    pulled = true
                } else if let local = try? Data(contentsOf: url) {
                    if KeychainBridge.write(name, local) { revisions[name] = mine } else { ok = false }
                }
            }
            if revisions != before { known = revisions }
            // Рушій стежить за часом файла відміток: новий розклад теж має його перезапустити.
            if pulled { try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path) }
            return ok
        } ?? false
    }

    @discardableResult func write(_ s: String) -> Bool {
        DailyPerf.shared.writes += 1
        let fm = FileManager.default
        if fm.fileExists(atPath: file.path), read(file) != nil {
            try? fm.removeItem(at: backup)
            try? fm.copyItem(at: file, to: backup)
        }
        do { try Data(s.utf8).write(to: file, options: .atomic) } catch { return false }
        dailySnapshot(s)
        return true
    }

    /// Одна копія на день, 14 днів.
    private func dailySnapshot(_ s: String) {
        let fm = FileManager.default
        try? fm.createDirectory(at: snapshots, withIntermediateDirectories: true)
        let name = "daily-" + DailyFormat.key(DailyClock.now) + ".json"
        // Денна копія оновлюється не частіше разу на годину: кожна відмітка й так є в db.json та db.bak.json.
        let old = (try? fm.attributesOfItem(atPath: snapshots.appendingPathComponent(name).path))?[.modificationDate] as? Date
        if let old, Date().timeIntervalSince(old) < 3600 { return }
        try? Data(s.utf8).write(to: snapshots.appendingPathComponent(name), options: .atomic)
        let all = ((try? fm.contentsOfDirectory(atPath: snapshots.path)) ?? []).filter { $0.hasPrefix("daily-") }.sorted()
        for old in all.dropLast(14) { try? fm.removeItem(at: snapshots.appendingPathComponent(old)) }
    }

    /// Повна копія перед імпортом або відновленням. Зберігаються останні десять.
    @discardableResult func keepBefore(_ s: String) -> Bool {
        let fm = FileManager.default, f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX"); f.timeZone = DailyFormat.tz; f.dateFormat = "yyyy-MM-dd-HHmmss"
        try? fm.createDirectory(at: snapshots, withIntermediateDirectories: true)
        do { try Data(s.utf8).write(to: snapshots.appendingPathComponent("before-import-" + f.string(from: Date()) + ".json"), options: .atomic) } catch { return false }
        let all = ((try? fm.contentsOfDirectory(at: snapshots, includingPropertiesForKeys: [.creationDateKey])) ?? []).filter { $0.lastPathComponent.hasPrefix("before-import-") }
            .sorted { ((try? $0.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast) < ((try? $1.resourceValues(forKeys: [.creationDateKey]))?.creationDate ?? .distantPast) }
        for old in all.dropLast(10) { try? fm.removeItem(at: old) }
        return true
    }

    func snapshotList() -> [URL] {
        let names = ((try? FileManager.default.contentsOfDirectory(atPath: snapshots.path)) ?? []).filter { $0.hasSuffix(".json") }.sorted().reversed()
        return names.map { snapshots.appendingPathComponent($0) }
    }
}

// MARK: - Формати

enum DailyFormat {
    static let tz = TimeZone(identifier: "Europe/Madrid") ?? .current
    static let uk = Locale(identifier: "uk_UA")
    static var calendar: Calendar {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = tz
        return calendar
    }

    static func key(_ d: Date) -> String {
        let c = calendar
        let x = c.dateComponents([.year, .month, .day], from: d)
        return String(format: "%04d-%02d-%02d", x.year ?? 2000, x.month ?? 1, x.day ?? 1)
    }
    static func date(_ key: String, minute: Int = 720) -> Date {
        let p = key.split(separator: "-").compactMap { Int($0) }
        return calendar.date(from: DateComponents(year: p.count > 0 ? p[0] : 2000, month: p.count > 1 ? p[1] : 1, day: p.count > 2 ? p[2] : 1, hour: minute / 60, minute: minute % 60)) ?? Date()
    }
    static func ms(_ d: Date) -> Double { (d.timeIntervalSince1970 * 1000).rounded() }
    static func fromMs(_ x: Double) -> Date { Date(timeIntervalSince1970: x / 1000) }
    static func hm(_ x: Double) -> String { hm(fromMs(x)) }
    static func hm(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = uk; f.timeZone = tz; f.dateFormat = "HH:mm"; return f.string(from: d)
    }
    static func hmMin(_ m: Int) -> String { String(format: "%02d:%02d", ((m % 1440) + 1440) % 1440 / 60, ((m % 1440) + 1440) % 1440 % 60) }
    static func minutes(_ s: String) -> Int {
        let p = s.split(separator: ":").compactMap { Int($0) }
        return (p.first ?? 0) * 60 + (p.count > 1 ? p[1] : 0)
    }
    static func title(_ d: Date) -> String {
        let f = DateFormatter(); f.locale = uk; f.timeZone = tz; f.dateFormat = "EEEE, d MMMM"
        let s = f.string(from: d); return s.prefix(1).uppercased() + s.dropFirst()
    }
    static func shortDay(_ d: Date) -> String { let f = DateFormatter(); f.locale = uk; f.timeZone = tz; f.dateFormat = "d MMM"; return f.string(from: d) }
    static func weekday(_ d: Date) -> String { let f = DateFormatter(); f.locale = uk; f.timeZone = tz; f.dateFormat = "EE"; return f.string(from: d) }
    static func dayMonth(_ d: Date) -> String { let f = DateFormatter(); f.locale = uk; f.timeZone = tz; f.dateFormat = "d MMMM"; return f.string(from: d) }
    static func monthYear(_ d: Date) -> String { let f = DateFormatter(); f.locale = uk; f.timeZone = tz; f.dateFormat = "LLLL yyyy"; let s = f.string(from: d); return s.prefix(1).uppercased() + s.dropFirst() }
    /// 21–27 груд. або 28 груд. – 3 січ.: рік і зайвий місяць у заголовок не вміщаються.
    static func span(_ a: Date, _ b: Date) -> String {
        let same = calendar.component(.month, from: a) == calendar.component(.month, from: b)
        return same ? "\(calendar.component(.day, from: a))–" + shortDay(b) : shortDay(a) + " – " + shortDay(b)
    }
    /// 2026-12-18 → 18 грудня 2026. Інший запис лишається як є.
    static func fullDate(_ key: String) -> String {
        guard key.range(of: "^\\d{4}-\\d{2}-\\d{2}$", options: .regularExpression) != nil else { return key }
        return dayMonth(date(key)) + " " + key.prefix(4)
    }
    /// «5–6 хв», «180 г» і «200 °C» не розриваються між рядками.
    static func glue(_ s: String) -> String {
        s.replacingOccurrences(of: "(\\d)–(\\d)", with: "$1\u{2060}–\u{2060}$2", options: .regularExpression)
            .replacingOccurrences(of: "(\\d) (хв|с|год|г|кг|мл|л|шт|см|°C)(?![а-яіїєґ])", with: "$1\u{00A0}$2", options: .regularExpression)
    }
    /// 1 зміна, 2–4 зміни, 5–20 змін, 21 зміна, 23 зміни.
    static func shifts(_ n: Int) -> String {
        let d = n % 10, h = n % 100
        if d == 1 && h != 11 { return "\(n) зміна" }
        return "\(n) " + ((2...4).contains(d) && !(12...14).contains(h) ? "зміни" : "змін")
    }
    static func dur(_ minutes: Int) -> String {
        let n = max(0, minutes)
        return n < 60 ? "\(n) хв" : "\(n / 60) год" + (n % 60 > 0 ? " \(n % 60) хв" : "")
    }
}

// MARK: - Моделі (те, що повертає native.js)

struct VStep: Codable, Hashable {
    var k: String; var s: Double; var e: Double; var sMs: Double; var eMs: Double
    var t: String; var sub: String; var items: [String]; var ok: String
}

struct VBlock: Codable, Hashable, Identifiable {
    var id: String; var cat: String; var icon: String; var label: String; var title: String; var sub: String
    var s: Double; var e: Double; var sMs: Double; var eMs: Double; var st: String; var type: String
    var items: [String]; var gap: Bool; var over: Bool; var group: String; var lesson: Int; var brk: Bool
    var way: String; var steps: [VStep]; var counted: Bool; var meal: String; var planEnd: Double; var moved: Bool; var big: Bool
    var ask: Bool; var pend: Bool; var soft: Bool; var card: String; var hint: String; var pause: String; var own: Bool
    var chk: [Int]?
    var dishes: [String]?

    var start: Date { DailyFormat.fromMs(sMs) }
    var end: Date { DailyFormat.fromMs(eMs) }
    var isClosed: Bool { st == "done" || st == "skipped" || st == "cancelled" }
    var isDone: Bool { st == "done" }
    var symbol: String { DailySymbols.safe(icon) }
}

struct VProgress: Codable, Hashable { var total: Int; var done: Int; var missed: Int; var left: Int; var pct: Int }
struct VAction: Codable, Hashable { var id: String; var arg: String; var n: Int; var t: String; var icon: String; var main: Bool }
struct VNext: Codable, Hashable { var t: String; var at: String }

struct VView: Codable, Hashable {
    var key: String; var at: Double; var day: String; var date: String; var id: String; var cat: String; var icon: String
    var label: String; var head: String; var time: String; var title: String; var sub: String; var items: [String]; var big: Bool
    var note: String; var mode: String; var actions: [VAction]; var link: String; var next: VNext?; var nextMs: Double
    var curStartMs: Double; var curEndMs: Double; var timerMs: Double; var untilMs: Double; var step: Int; var steps: Int
    var up: [VBlock]; var progress: VProgress; var warn: [String]; var cd: String; var cdMs: Double
    var leaveT: String; var leaveMs: Double; var leaveSoon: Bool; var free: Bool; var ask: Bool; var counted: Bool; var edgeMs: Double

    /// Найближчий вихід із дому за сьогодні.
    var leave: Date? { leaveMs > at ? DailyFormat.fromMs(leaveMs) : nil }
    var isSleep: Bool { id == "night" || id == "sleep" }
    /// Головний відлік екрана й віджета: до виходу, прибуття або кінця справи.
    var target: Date? {
        if let c = countdown, c > date0 { return c }
        return curEnd > date0 ? curEnd : nil
    }
    var targetText: String {
        if cdMs > at { return cd }
        return isSleep ? "до підйому" : free ? "вільно" : "до кінця"
    }
    /// Плановий час минув, а справу ще не завершено: лічити вже нічого.
    var overdue: Bool { !isSleep && !free && !ask && target == nil }
    /// Відлік до виходу, прибуття або кінця зміни.
    var countdown: Date? { cdMs > 0 ? DailyFormat.fromMs(cdMs) : nil }
    var date0: Date { DailyFormat.fromMs(at) }
    var nextDate: Date { DailyFormat.fromMs(nextMs) }
    var curStart: Date { DailyFormat.fromMs(curStartMs) }
    var curEnd: Date { DailyFormat.fromMs(curEndMs) }
    var symbol: String { DailySymbols.safe(icon) }
    var mainAction: VAction? { actions.first(where: { $0.main }) ?? actions.first }
}

struct VPlan: Codable, Hashable {
    var how: String; var leaveMs: Double; var bus: [Double]; var metroLine: String; var metroDepMs: Double; var metroArrMs: Double
    var alight: String; var arriveMs: Double; var homeMs: Double; var tight: Bool; var late: Double; var stale: Bool; var user: Bool; var walk: Double
}

struct VDayInfo: Codable, Hashable {
    var key: String; var dow: Int; var kind: String; var label: String; var college: Bool; var work: Bool; var offDay: Bool; var weekend: Bool
    var offName: String; var flags: [String]; var tpl: String
}

struct VDay: Codable, Hashable {
    var key: String; var info: VDayInfo; var blocks: [VBlock]; var warn: [String]; var progress: VProgress
    var wakeMs: Double; var bedMs: Double; var homeMs: Double; var out: VPlan?; var ret: VPlan?
    var asks: [VAsk]; var edit: VDayEdit
    var visible: [VBlock] { blocks.filter { $0.id != "night" } }
}

/// Питання дня: свято або перетин, які треба підтвердити.
struct VAsk: Codable, Hashable, Identifiable { var key: String; var id: String; var kind: String; var title: String; var text: String; var s: String; var e: String }
struct VDayEdit: Codable, Hashable {
    var wake: String; var bed: String; var leave: String; var home: String; var gym: [String]; var spanish: [String]; var work: [String]; var college: [String]
    var period: String; var planned: Bool; var extra: Bool; var done: Bool; var factS: String; var factE: String; var breakSnack: String; var breakLunch: String; var changed: [String]
    var lead: Int; var short: Bool; var diffs: [VDiff]
}
/// Ручний запис дати, що розходиться з шаблоном канікул.
struct VDiff: Codable, Hashable, Identifiable { var id: String; var title: String; var mine: String; var plan: String }

/// Активний режим і найближча зміна розкладу.
struct VMode: Codable, Hashable {
    var id: String; var kind: String; var name: String; var from: String; var to: String; var tpl: String
    var nextKey: String; var next: String; var nextKind: String; var wake: String
}
struct VSleepStep: Codable, Hashable, Identifiable { var id: String; var t: String; var s: String; var e: String; var min: Int }
/// Підйом і сон вибраної дати: застосовані години та причина кожної.
struct VSleep: Codable, Hashable {
    var key: String; var day: String; var mode: String; var tpl: String; var range: String; var rangeFrom: String; var rangeTo: String; var canRange: Bool
    var wake: String; var wakeWhy: String; var bed: String; var bedWhy: String; var lead: Int; var eve: String; var short: Bool
    var nextWake: String; var nextWhy: String; var sleepMin: Int; var remind: Bool; var nextRemind: Bool
    var recommended: String; var leave: String; var woke: String; var changed: [String]; var rangeChanged: [String]; var weekday: String
    var steps: [VSleepStep]
    /// Чому нагадування мовчить: all — сповіщення вимкнено, cat — вимкнено цей вид, off — у вихідні його не просили.
    var remindOff: String; var offAlarm: Bool
    /// Години всього періоду та звичайного тижня: на вибраній даті можуть діяти інші.
    var rangeWake: String; var rangeBed: String; var rangeLead: Int; var weekWake: String; var weekBed: String; var weekLead: Int
}
struct VReset: Codable, Hashable { var ok: Bool; var err: String; var any: Bool; var from: String; var to: String; var msg: String }
/// Години всього періоду: заняття за днями тижня, закупи й заготовки, накладання та окремо змінені дати.
struct VSlot: Codable, Hashable, Identifiable { var dow: Int; var day: String; var on: Bool; var s: String; var e: String; var name: String; var changed: Bool; var id: Int { dow } }
struct VChore: Codable, Hashable, Identifiable { var id: String; var title: String; var on: Bool; var day: Int; var s: String; var e: String; var changed: Bool }
struct VRangeOwn: Codable, Hashable { var key: String; var what: String }
struct VRangePlan: Codable, Hashable {
    var from: String; var to: String; var name: String; var tpl: String; var tplName: String; var past: Bool
    var wake: String; var bed: String; var sleepChanged: Bool
    var gym: [VSlot]; var spanish: [VSlot]; var chores: [VChore]; var warn: [String]; var own: [VRangeOwn]
}
struct VRange: Codable, Hashable, Identifiable {
    var from: String; var to: String; var name: String; var kind: String; var tpl: String; var tplName: String; var suggest: String; var changed: Bool
    var id: String { from + to + name }
}
struct VTemplate: Codable, Hashable, Identifiable { var id: String; var name: String; var wake: String; var bed: String; var def: Bool }
struct VHorizon: Codable, Hashable { var count: Int; var total: Int; var all: String; var important: String; var end: String }
struct VSig: Codable, Hashable { var sig: String }
struct VWorkMonth: Codable, Hashable, Identifiable { var name: String; var n: Int; var min: Int; var id: String { name } }
struct VWorkRow: Codable, Hashable, Identifiable { var key: String; var plan: Int; var act: Int; var s: String; var e: String; var st: String; var extra: Bool; var id: String { key } }
/// Період практики: план і фактично відпрацьований час окремо.
struct VWork: Codable, Hashable {
    var id: String; var name: String; var official: String; var via: String; var place: String; var from: String; var to: String; var back: String
    var active: Bool; var over: Bool; var planned: Int; var planMin: Int; var done: Int; var actMin: Int; var extraMin: Int; var off: Int; var unmarked: Int
    var months: [VWorkMonth]; var rows: [VWorkRow]
}
struct VOwn: Codable, Hashable { var id: String; var name: String; var s: String; var e: String }
struct VHist: Codable, Hashable { var t: Int; var d: Int; var m: Int; var pct: Int; var gym: String?; var col: String?; var miss: [String] }
struct VMonthDay: Codable, Hashable, Identifiable {
    var key: String; var info: VDayInfo; var events: [String]; var own: [VOwn]; var spanish: String; var gym: String; var work: String; var ask: Bool; var changed: Bool; var college: String; var hist: VHist?
    var id: String { key }
}

struct VCount: Codable, Hashable { var planned: Int; var done: Int }
struct VCollege: Codable, Hashable { var present: Int; var absent: Int; var unknown: Int }
struct VTop: Codable, Hashable { var t: String; var n: Int }
struct VSeries: Codable, Hashable, Identifiable { var key: String; var pct: Int; var d: Int; var t: Int; var id: String { key } }
struct VStats: Codable, Hashable {
    var from: String; var to: String; var days: Int; var total: Int; var done: Int; var missed: Int; var pct: Int
    var streak: Int; var best: Int; var threshold: Int; var gym: VCount; var college: VCollege; var top: [VTop]; var series: [VSeries]
    var plan: VPair; var fact: VPair
}
struct VPair: Codable, Hashable { var gym: Int; var spanish: Int }

struct VNotif: Codable, Hashable { var id: String; var at: Double; var title: String; var body: String; var cat: String; var block: String }

struct VProduct: Codable, Hashable, Identifiable {
    var id: String; var name: String; var short: String?; var when: String?; var how: String?
    var confirmed: Bool?; var source: String?; var off: Bool?; var photo: String?
    var category: String?; var purpose: String?; var caution: String?; var medication: Bool?
}
struct VCareItem: Codable, Hashable { var text: String; var id: String }
struct VCare: Codable, Hashable { var products: [VProduct]; var lists: [String: [VCareItem]]; var notAdded: [String]; var source: String }

struct VMeal: Codable, Hashable, Identifiable {
    var id: String; var t: String; var role: String; var title: String; var kcal: Double?; var bzv: [Double]?
    var rows: [String]; var dishes: [String]; var go: Bool; var pdfT: String
}
struct VMeals: Codable, Hashable { var menu: [VMeal]; var total: [Double]?; var note: String }
struct VDish: Codable, Hashable, Identifiable {
    var id: String; var name: String; var ingText: [String]; var steps: [String]; var prep: String?; var portions: Double?
    var heat: String?; var fresh: String?; var minutes: Double?; var store: String?; var extra: Bool?; var k: [Double]?
    var src: String?
    /// Таймер кожного кроку в секундах (0 — без таймера), дні тижня в меню, прийом їжі, значок.
    var timers: [Int]?; var days: [Int]?; var role: String?; var pict: String?; var how: String?
    func timer(_ step: Int) -> Int { guard let timers, timers.indices.contains(step) else { return 0 }; return timers[step] }
}
struct VMealInfo: Codable, Hashable { var safety: [String]; var weigh: String; var source: String }
struct VShopItem: Codable, Hashable, Identifiable { var id: String; var text: String; var name: String; var have: Bool; var bought: Bool; var extra: String; var es: String }
struct VShop: Codable, Hashable { var items: [VShopItem]; var unknown: [String] }
struct VEvent: Codable, Hashable, Identifiable {
    var id: String; var name: String; var date: String; var s: String; var e: String
    var place: String?; var note: String?; var rep: String?; var until: String?; var skip: [String]?
}
/// Поле, яке змінили й користувач, і оновлення: діє варіант користувача, доки він не вирішить інакше.
struct VConflict: Codable, Hashable, Identifiable { var path: String; var title: String; var mine: String; var plan: String; var id: String { path } }
struct VResult: Codable, Hashable { var ok: Bool?; var err: String?; var msg: String?; var id: String?; var conflicts: [VConflict]? }
struct VImportPlan: Codable { var ok: Bool; var err: String?; var packed: String?; var conflicts: [VConflict]? }

/// Лічильники роботи: скільки разів Daily звертався до рушія, писав файл і оновлював віджет. Лише для діагностики.
final class DailyPerf: @unchecked Sendable {
    static let shared = DailyPerf()
    let started = Date()
    var calls = 0, hits = 0, writes = 0, skippedWrites = 0, widgetReloads = 0, activityUpdates = 0, notificationSyncs = 0, launchMs = 0
    func report(builds: Int) -> String {
        "calls=\(calls) hits=\(hits) builds=\(builds) writes=\(writes) skippedWrites=\(skippedWrites) widgetReloads=\(widgetReloads) activityUpdates=\(activityUpdates) notificationSyncs=\(notificationSyncs) launchMs=\(launchMs)"
    }
}

struct ActionSpec: Codable, Hashable {
    var id: String; var arg: String = ""; var n: Int = 0; var to: Int? = nil; var text: String? = nil
}

// MARK: - SF Symbols: назви з рушія, перевірені на наявність

enum DailySymbols {
    static func safe(_ name: String) -> String {
        let map: [String: String] = ["comb": "sparkles", "drop": "drop", "face.smiling": "face.smiling", "frying.pan": "frying.pan"]
        return map[name] ?? (name.isEmpty ? "circle" : name)
    }
}

// MARK: - Фото засобів: з каталогу ресурсів або з імпортованого файла даних

enum DailyPhotos {
    static func image(_ name: String?) -> UIImage? {
        guard let name, !name.isEmpty else { return nil }
        if let i = cache.object(forKey: name as NSString) { return i }
        guard let full = UIImage(contentsOfFile: DataStore.shared.photos.appendingPathComponent(file(name)).path) ?? UIImage(named: name) else { return nil }
        cache.setObject(full, forKey: name as NSString)
        return full
    }
    /// Мініатюра для списків: повне фото 1000+ px у рядку 40 pt марно займає пам'ять.
    static func thumb(_ name: String?) -> UIImage? {
        guard let name, !name.isEmpty else { return nil }
        let key = "thumb." + name as NSString
        if let i = cache.object(forKey: key) { return i }
        guard let small = image(name)?.preparingThumbnail(of: CGSize(width: 150, height: 150)) else { return nil }
        cache.setObject(small, forKey: key)
        return small
    }
    private static let cache: NSCache<NSString, UIImage> = { let c = NSCache<NSString, UIImage>(); c.countLimit = 40; return c }()
    static func file(_ name: String) -> String {
        String(name.filter { $0.isLetter || $0.isNumber || $0 == "-" || $0 == "_" }) + ".jpg"
    }
    @discardableResult static func save(_ list: [String: String]) -> Int {
        guard !list.isEmpty else { return 0 }
        let dir = DataStore.shared.photos
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        var saved = 0
        for (k, v) in list {
            guard file(k) != ".jpg", let d = Data(base64Encoded: v), UIImage(data: d) != nil else { continue }
            do { try d.write(to: dir.appendingPathComponent(file(k)), options: .atomic); cache.removeAllObjects(); saved += 1 }
            catch { continue }
        }
        return saved
    }

    static func export() -> [String: String] {
        let dir = DataStore.shared.photos
        let files = (try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: nil)) ?? []
        var result: [String: String] = [:]
        for url in files where url.pathExtension.lowercased() == "jpg" {
            if let data = try? Data(contentsOf: url) {
                result[url.deletingPathExtension().lastPathComponent] = data.base64EncodedString()
            }
        }
        return result
    }
}

// MARK: - Рушій

/// Один екземпляр на процес: застосунок і розширення віджетів мають власні копії.
final class Engine {
    static let shared = Engine()

    private let ctx: JSContext
    private let lock = NSRecursiveLock()
    private var stamp: Date?
    private(set) var defaultsText = "{}" { didSet { personal = nil } }
    private var personal: Bool?
    private(set) var loadNote = ""
    /// Зростає з кожною зміною даних. Пам'ять готових відповідей живе до зміни даних або до найближчої межі справ.
    private(set) var revision = 0
    private var memory: [String: Any] = [:]
    private var memoryUntil = Date.distantPast
    private var config: [String: Any]?
    private var savedPack: String?
    private var widgetSig: String?
    private static let writers: Set<String> = ["init", "act", "answer", "settle", "setCfg", "setPath", "resetPath", "setSleep", "setRange", "resetRange", "copyTemplate", "saveEvent", "deleteEvent",
                                               "setDay", "toggleItem", "setOff", "shopMark", "shopReset", "importText", "importLegacy", "reset"]

    private init() {
        ctx = JSContext()
        ctx.name = "Daily"
        ctx.exceptionHandler = { _, e in NSLog("Daily JS: %@", e?.toString() ?? "") }
        for name in ["engine", "native"] {
            if let u = Bundle.main.url(forResource: name, withExtension: "js"), let s = try? String(contentsOf: u, encoding: .utf8) {
                ctx.evaluateScript(s, withSourceURL: u)
            }
        }
        load()
    }

    /// Імпортований файл даних, інакше демо-дані зі збірки.
    private func readDefaults() {
        if let s = DataStore.shared.read(DataStore.shared.defaults) { defaultsText = s; return }
        if let u = Bundle.main.url(forResource: "defaults", withExtension: "json"), let s = try? String(contentsOf: u, encoding: .utf8) {
            defaultsText = s
        }
    }

    /// Чи імпортовано власний розклад. Файл розбирається один раз, а не під час кожного перемальовування.
    var hasPersonalData: Bool {
        lock.lock(); defer { lock.unlock() }
        if let personal { return personal }
        let found = findPersonalData()
        personal = found
        return found
    }
    private func findPersonalData() -> Bool {
        guard FileManager.default.fileExists(atPath: DataStore.shared.defaults.path),
              let cfg = (try? JSONSerialization.jsonObject(with: Data(defaultsText.utf8))) as? [String: Any] else { return false }
        return cfg["_fixture"] == nil
    }

    // MARK: виклик JS

    @discardableResult
    func call(_ fn: String, _ args: [Any] = []) -> String {
        lock.lock(); defer { lock.unlock() }
        DailyPerf.shared.calls += 1
        if Self.writers.contains(fn) { forget() }
        guard let n = ctx.objectForKeyedSubscript("N"), !n.isUndefined, let f = n.objectForKeyedSubscript(fn), !f.isUndefined else {
            return "{\"ok\":false,\"err\":\"Рушій не завантажився\"}"
        }
        let r = f.call(withArguments: args)
        if let ex = ctx.exception {
            let msg = ex.toString() ?? "помилка"
            ctx.exception = nil
            NSLog("Daily %@: %@", fn, msg)
            let safe = msg.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
            return "{\"ok\":false,\"err\":\"\(safe)\"}"
        }
        return r?.toString() ?? "null"
    }

    private func forget() { memory.removeAll(); memoryUntil = .distantPast; config = nil; revision += 1 }

    /// Готова відповідь для екрана. Ключ містить усі аргументи; дату й межу подій враховує memoryUntil.
    private func remembered<T>(_ key: String, _ make: () -> T) -> T {
        lock.lock(); defer { lock.unlock() }
        let now = DailyClock.now
        if now >= memoryUntil || memoryUntil.timeIntervalSince(now) > 90_000 {
            memory.removeAll()
            let v = decode(VView.self, call("view", [DailyFormat.ms(now)]))
            let midnight = DailyFormat.calendar.dateInterval(of: .day, for: now)?.end ?? now.addingTimeInterval(60)
            memoryUntil = min(midnight, max(now.addingTimeInterval(1), v.map { DailyFormat.fromMs($0.edgeMs) } ?? now.addingTimeInterval(60)))
            if let v { memory["view"] = v }
        }
        if let raw = memory[key], let ready = raw as? T { DailyPerf.shared.hits += 1; return ready }
        let fresh = make()
        memory[key] = fresh
        return fresh
    }
    /// Коли екран «Сьогодні» зміниться наступного разу.
    var nextEdge: Date { lock.lock(); defer { lock.unlock() }; return memoryUntil }
    /// Системний час або часовий пояс змінився.
    func clockChanged() { lock.lock(); defer { lock.unlock() }; memory.removeAll(); memoryUntil = .distantPast }

    func decode<T: Decodable>(_ type: T.Type, _ s: String) -> T? {
        guard let d = s.data(using: .utf8) else { return nil }
        do { return try JSONDecoder().decode(T.self, from: d) } catch { NSLog("Daily decode %@: %@", String(describing: T.self), String(describing: error)); return nil }
    }

    static func json(_ v: Any) -> String {
        if let s = v as? String { if let d = try? JSONSerialization.data(withJSONObject: [s]), let t = String(data: d, encoding: .utf8) { return String(t.dropFirst().dropLast()) } }
        if v is NSNull { return "null" }
        if let d = try? JSONSerialization.data(withJSONObject: v, options: [.fragmentsAllowed]), let t = String(data: d, encoding: .utf8) { return t }
        return "null"
    }
    static func encode<T: Encodable>(_ v: T) -> String {
        (try? String(data: JSONEncoder().encode(v), encoding: .utf8)) ?? "null"
    }

    // MARK: збереження

    func load() {
        lock.lock(); defer { lock.unlock() }
        let store = DataStore.shared
        let loaded = store.exclusive {
            store.sync()
            readDefaults()
            let saved: Any = store.read(store.file).map { $0 as Any } ?? NSNull()
            var r = decode(VResult.self, call("init", [defaultsText, saved]))
            if r?.ok == false, let bak = store.read(store.backup) {
                let r2 = decode(VResult.self, call("init", [defaultsText, bak]))
                if r2?.ok == true { r = r2; loadNote = "Основний файл пошкоджено, відновлено резервну копію" }
            }
            if let e = r?.err, !e.isEmpty { loadNote = e }
            stamp = store.modified
            savedPack = r?.ok == true && loadNote.isEmpty ? call("pack") : nil
            widgetSig = nil
            return true
        }
        if loaded != true { loadNote = "Не вдалося відкрити спільне сховище" }
    }

    /// Віджет або застосунок могли змінити файл: перечитати.
    func refreshIfNeeded() {
        lock.lock(); defer { lock.unlock() }
        DataStore.shared.sync()
        if DataStore.shared.modified != stamp { load() }
    }

    @discardableResult func save() -> Bool {
        lock.lock(); defer { lock.unlock() }
        let store = DataStore.shared
        let success = store.exclusive {
            store.sync()
            guard store.modified == stamp else { load(); return false }
            let packed = call("pack")
            // Нічого не змінилося: файл не переписується.
            if packed == savedPack, store.modified != nil { DailyPerf.shared.skippedWrites += 1; return true }
            let written = store.write(packed)
            savedPack = written ? packed : nil
            if written { store.sync() }
            stamp = store.modified
            return written
        } ?? false
        if success { reloadWidgetsIfNeeded() }
        return success
    }
    /// Віджет перезавантажується лише тоді, коли змінилося те, що він показує: сьогодні або наступні два дні.
    func reloadWidgetsIfNeeded(force: Bool = false) {
        lock.lock(); defer { lock.unlock() }
        let now = decode(VSig.self, call("sig", [DailyFormat.ms(DailyClock.now)]))?.sig
        guard force || now == nil || now != widgetSig else { return }
        widgetSig = now
        DailyPerf.shared.widgetReloads += 1
        WidgetCenter.shared.reloadAllTimelines()
    }
    /// Лічильник для діагностики: сам себе у виклики не рахує.
    var builds: Int { lock.lock(); defer { lock.unlock() }; let n = Int(call("builds")) ?? 0; DailyPerf.shared.calls -= 1; return n }

    // MARK: API

    func view(_ d: Date = DailyClock.now) -> VView? { decode(VView.self, call("view", [DailyFormat.ms(d)])) }
    /// Поточний стан для екрана: той самий, доки не змінилися дані або справа.
    func now() -> VView? { remembered("view") { view() } }
    func timeline(from d: Date, count: Int) -> [VView] { decode([VView].self, call("timeline", [DailyFormat.ms(d), count])) ?? [] }
    func day(_ key: String) -> VDay? { remembered("day." + key) { day(key, now: DailyClock.now) } }
    func day(_ key: String, now: Date) -> VDay? { decode(VDay.self, call("day", [key, DailyFormat.ms(now)])) }
    func month(year: Int, month0: Int) -> [VMonthDay] { remembered("month.\(year).\(month0)") { decode([VMonthDay].self, call("month", [year, month0])) ?? [] } }
    func stats(from: String, to: String) -> VStats? { remembered("stats." + from + to) { decode(VStats.self, call("stats", [from, to, DailyFormat.ms(DailyClock.now)])) } }
    func mode() -> VMode? { remembered("mode") { decode(VMode.self, call("mode", [DailyFormat.ms(DailyClock.now)])) } }
    func sleep(_ key: String) -> VSleep? { remembered("sleep." + key) { decode(VSleep.self, call("sleep", [key])) } }
    /// scope: date — лише ця дата, range — ці канікули, week — звичайний тиждень.
    @discardableResult func setSleep(_ key: String, _ scope: String, _ field: String, _ value: Any) -> VResult? { decode(VResult.self, call("setSleep", [key, scope, field, Engine.json(value), DailyFormat.ms(DailyClock.now)])) }
    /// Без apply — лише перегляд: що було б скинуто й що стало б. Екран питає про це під час кожного перемальовування, тому відповідь запам'ятовується.
    func resetSleep(_ key: String, _ scope: String, _ field: String, apply: Bool) -> VReset? {
        lock.lock(); defer { lock.unlock() }
        let ask = { self.decode(VReset.self, self.call("resetSleep", [key, scope, field, apply, DailyFormat.ms(DailyClock.now)])) }
        guard apply else { return remembered("reset." + key + "." + scope + "." + field, ask) }
        let r = ask()
        forget()
        return r
    }
    func ranges() -> [VRange] { remembered("ranges") { decode([VRange].self, call("ranges")) ?? [] } }
    /// Години періоду від сьогодні; nil — періоду немає або він без шаблону.
    func rangePlan(_ from: String) -> VRangePlan? {
        let list: [VRangePlan] = remembered("range." + from) { [decode(VRangePlan?.self, call("rangePlan", [DailyFormat.ms(DailyClock.now), from])) ?? nil].compactMap { $0 } }
        return list.first
    }
    /// what: gym, spanish — день тижня і [початок, кінець, назва] або NSNull; shopping, mealprep — day, start, end. Минулі дні не змінюються.
    @discardableResult func setRange(_ from: String, _ what: String, _ value: [String: Any]) -> VResult? { decode(VResult.self, call("setRange", [DailyFormat.ms(DailyClock.now), from, what, Engine.json(value)])) }
    @discardableResult func resetRange(_ from: String, _ what: String) -> VResult? { decode(VResult.self, call("resetRange", [DailyFormat.ms(DailyClock.now), from, what])) }
    func templates() -> [VTemplate] { remembered("templates") { decode([VTemplate].self, call("templates")) ?? [] } }
    @discardableResult func copyTemplate(_ id: String, name: String) -> VResult? { decode(VResult.self, call("copyTemplate", [id, name])) }
    @discardableResult func settle(_ key: String, _ id: String, keep: Bool) -> VResult? { decode(VResult.self, call("settle", [key, id, keep])) }
    func horizon(days: Int, max: Int) -> VHorizon? { decode(VHorizon.self, call("horizon", [DailyFormat.ms(DailyClock.now), days, max])) }
    func notifications(from d: Date, days: Int, max: Int) -> [VNotif] { decode([VNotif].self, call("notifications", [DailyFormat.ms(d), days, max])) ?? [] }
    func care() -> VCare? { remembered("care") { decode(VCare.self, call("care")) } }
    func meals(dow: Int) -> VMeals? { remembered("meals.\(dow)") { decode(VMeals.self, call("meals", [dow])) } }
    func dishes() -> [VDish] { remembered("dishes") { decode([VDish].self, call("dishes")) ?? [] } }
    func mealInfo() -> VMealInfo? { remembered("mealInfo") { decode(VMealInfo.self, call("mealInfo")) } }
    func shop() -> VShop? { remembered("shop") { decode(VShop.self, call("shop", [DailyFormat.ms(DailyClock.now)])) } }
    func events() -> [VEvent] { remembered("events") { decode([VEvent].self, call("events")) ?? [] } }
    func unconfirmed() -> [String] { remembered("unconfirmed") { decode([String].self, call("unconfirmed")) ?? [] } }
    /// Налаштування розбираються один раз на кожну зміну даних.
    func configObject() -> [String: Any] {
        lock.lock(); defer { lock.unlock() }
        if let config { return config }
        let fresh = readConfig()
        config = fresh
        return fresh
    }
    private func readConfig() -> [String: Any] {
        guard let d = call("cfg").data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return [:] }
        return o
    }
    func value(_ path: String) -> Any? {
        var o: Any? = configObject()
        for p in path.split(separator: ".").map(String.init) {
            if let d = o as? [String: Any] { o = d[p] } else if let a = o as? [Any], let i = Int(p), i >= 0, i < a.count { o = a[i] } else { return nil }
        }
        return o
    }
    func string(_ path: String) -> String { (value(path) as? String) ?? "" }
    func int(_ path: String) -> Int { (value(path) as? NSNumber)?.intValue ?? 0 }
    func bool(_ path: String) -> Bool { (value(path) as? NSNumber)?.boolValue ?? false }

    @discardableResult func act(_ a: ActionSpec, at d: Date = DailyClock.now) -> String {
        decode(VResult.self, call("act", [DailyFormat.ms(d), Engine.encode(a)]))?.msg ?? ""
    }
    @discardableResult func applyAction(_ a: ActionSpec, at d: Date = DailyClock.now) -> String? {
        lock.lock(); defer { lock.unlock() }
        return DataStore.shared.exclusive { () -> String? in
            refreshIfNeeded()
            let message = act(a, at: d)
            return save() ? message : nil
        } ?? nil
    }
    @discardableResult func set(_ path: String, _ value: Any) -> VResult? { decode(VResult.self, call("setPath", [path, Engine.json(value)])) }
    @discardableResult func resetPath(_ path: String) -> VResult? { decode(VResult.self, call("resetPath", [path])) }
    @discardableResult func saveEvent(_ e: VEvent) -> VResult? { decode(VResult.self, call("saveEvent", [Engine.encode(e)])) }
    @discardableResult func deleteEvent(_ id: String, onlyDay: String? = nil) -> VResult? { decode(VResult.self, call("deleteEvent", [id, onlyDay.map { $0 as Any } ?? NSNull()])) }
    @discardableResult func setDay(_ key: String, _ field: String, _ value: Any) -> VResult? { decode(VResult.self, call("setDay", [key, field, Engine.json(value)])) }
    func dayState(_ key: String) -> [String: Any] {
        guard let d = call("dayState", [key]).data(using: .utf8), let o = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else { return [:] }
        return o
    }
    @discardableResult func toggleItem(_ key: String, block: String, index: Int) -> VResult? { decode(VResult.self, call("toggleItem", [key, block, index, DailyFormat.ms(DailyClock.now)])) }
    /// old — попередній вигляд цього ж діапазону під час редагування; tpl == nil лишає прив'язку без змін.
    @discardableResult func setOff(from: String, to: String, name: String, tpl: String? = nil, old: VRange? = nil, remove: Bool = false) -> VResult? {
        var x: [String: Any] = ["from": from, "to": to, "name": name, "kind": old?.kind ?? "vacation", "remove": remove]
        if let tpl { x["tpl"] = tpl }
        if let old { x["old"] = ["from": old.from, "to": old.to, "name": old.name] }
        return decode(VResult.self, call("setOff", [Engine.json(x)]))
    }
    func asks(days: Int = 8) -> [VAsk] { remembered("asks.\(days)") { decode([VAsk].self, call("asks", [DailyFormat.ms(DailyClock.now), days])) ?? [] } }
    @discardableResult func answer(_ a: VAsk, _ choice: String, _ s: String, _ e: String) -> VResult? { decode(VResult.self, call("answer", [a.key, a.id, choice, s, e])) }
    func work(_ id: String? = nil) -> VWork? {
        let list: [VWork] = remembered("work." + (id ?? "")) { [decode(VWork?.self, call("work", [DailyFormat.ms(DailyClock.now), id ?? ""])) ?? nil].compactMap { $0 } }
        return list.first
    }
    func shopMark(_ id: String, _ field: String) { call("shopMark", [id, field]) }
    func shopReset() { call("shopReset") }
    func importText(_ s: String) -> VResult? {
        lock.lock(); defer { lock.unlock() }
        return DataStore.shared.exclusive { () -> VResult? in
            refreshIfNeeded()
            // Файл даних Daily: стає початковими даними замість демо, відмітки й історія лишаються.
            if let d = s.data(using: .utf8), let o = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
               let type = o["type"] as? String, ["daily.defaults", "daily.fullbackup"].contains(type), let cfg = o["cfg"] as? [String: Any] {
                guard cfg["_fixture"] == nil else { return VResult(ok: false, err: "Це демонстраційний файл, потрібні персональні дані") }
                let text = Engine.json(cfg)
                let chk = decode(VResult.self, call("checkDefaults", [text]))
                guard chk?.ok == true else { return chk ?? VResult(ok: false, err: "Файл даних не пройшов перевірку") }
                let store = DataStore.shared
                let previousPack = call("pack")
                let previousDefaults = defaultsText
                let previousFile = store.read(store.defaults)
                var packed = previousPack
                var conflicts: [VConflict] = []
                if type == "daily.fullbackup" {
                    guard let backup = o["backup"] as? [String: Any], backup["type"] as? String == "daily.backup" else {
                        return VResult(ok: false, err: "Повна копія не містить історії")
                    }
                    packed = Engine.json(backup)
                } else {
                    let paths = Engine.json(o["replacePaths"] as? [String] ?? [])
                    let plan = decode(VImportPlan.self, call("prepareImport", [text, packed, !hasPersonalData, paths]))
                    guard let plan, plan.ok, let migrated = plan.packed else {
                        return VResult(ok: false, err: plan?.err ?? "Не вдалося підготувати імпорт")
                    }
                    packed = migrated
                    conflicts = plan.conflicts ?? []
                }
                let migration = decode(VResult.self, call("checkImport", [text, packed]))
                guard migration?.ok == true else { return migration ?? VResult(ok: false, err: "Не вдалося перевірити збережені зміни") }
                do {
                    guard store.keepBefore(exportText()) else { return VResult(ok: false, err: "Не вдалося зробити копію перед імпортом") }
                    try Data(text.utf8).write(to: store.defaults, options: .atomic)
                } catch {
                    return VResult(ok: false, err: "Не вдалося зберегти файл даних")
                }
                defaultsText = text
                let r = decode(VResult.self, call("init", [defaultsText, packed]))
                // Новий розклад записано окремим файлом: відмітки зберігаються завжди, навіть якщо вони не змінилися.
                savedPack = nil; widgetSig = nil
                guard r?.ok == true, save() else {
                    if let previousFile { try? Data(previousFile.utf8).write(to: store.defaults, options: .atomic) }
                    else { try? FileManager.default.removeItem(at: store.defaults) }
                    defaultsText = previousDefaults
                    _ = call("init", [previousDefaults, previousPack])
                    return VResult(ok: false, err: "Не вдалося зберегти імпортовані дані")
                }
                let photos = o["photos"] as? [String: String] ?? [:]
                if DailyPhotos.save(photos) < photos.count { return VResult(ok: true, msg: "Дані імпортовано, деякі фото не збережено", conflicts: conflicts) }
                return VResult(ok: true, msg: "Дані Daily імпортовано", conflicts: conflicts)
            }
            // Legacy Scriptable history files intentionally keep the current confirmed native schedule.
            var function = "importText"
            if let d = s.data(using: .utf8), let old = (try? JSONSerialization.jsonObject(with: d)) as? [String: Any],
               old["type"] as? String == "daily.backup", old["_origin"] as? String == "scriptable" {
                guard hasPersonalData else { return VResult(ok: false, err: "Спочатку імпортуй актуальні персональні дані") }
                function = "importLegacy"
            }
            let result = decode(VResult.self, call(function, [s]))
            if result?.ok == true, !save() { return VResult(ok: false, err: "Не вдалося записати імпорт") }
            return result
        } ?? nil
    }
    /// Відновити автоматичну копію. Поточний стан спершу теж стає копією.
    func restore(_ s: String) -> VResult? {
        guard DataStore.shared.keepBefore(exportText()) else { return VResult(ok: false, err: "Не вдалося зберегти поточний стан") }
        return importText(s)
    }
    func exportText() -> String {
        lock.lock(); defer { lock.unlock() }
        let packed = call("pack")
        guard hasPersonalData,
              let cfg = try? JSONSerialization.jsonObject(with: Data(defaultsText.utf8)),
              let backup = try? JSONSerialization.jsonObject(with: Data(packed.utf8)) else { return packed }
        return Engine.json(["type": "daily.fullbackup", "version": DailyShared.version, "cfg": cfg, "backup": backup, "photos": DailyPhotos.export()] as [String: Any])
    }
    func resetAll() { call("reset"); savedPack = nil }
    /// Підсумок дня для статистики. Розклад від нього не змінюється, тож черга нагадувань лишається.
    func record() {
        lock.lock(); defer { lock.unlock() }
        call("record", [DailyFormat.ms(DailyClock.now)])
        memory.removeAll(); memoryUntil = .distantPast
    }
}

extension Notification.Name {
    /// Дані змінила кнопка віджета, Live Activity або сповіщення, поки застосунок відкритий.
    static let dailyChanged = Notification.Name("daily.changed")
}
