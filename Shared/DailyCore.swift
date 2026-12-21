import Foundation
import JavaScriptCore
import WidgetKit
import UIKit
import Darwin

// MARK: - Спільний контейнер застосунку та віджетів

enum DailyShared {
    static let defaultGroup = "group.ua.daily.app"
    static let version = "2.4"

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

    /// Звірити файли цього процесу зі спільною версією. Локальна зміна надсилається,
    /// зміна з іншого процесу (застосунок або віджет) записується сюди.
    @discardableResult func sync() -> Bool {
        guard KeychainBridge.group != nil else { return true }
        return exclusive { () -> Bool in
            let before = known
            var revisions = before, ok = true, pulled = false
            // Спочатку розклад, потім відмітки: історія не повинна випередити дані, до яких належить.
            for (name, url) in [("defaults", defaults), ("db", file)] {
                let local = try? Data(contentsOf: url)
                let localRevision = local.map(KeychainBridge.hash)
                let shared = KeychainBridge.revision(name)
                if let shared, shared == localRevision {
                    revisions[name] = shared
                } else if let shared, shared != before[name] || local == nil {
                    guard let data = KeychainBridge.read(name), KeychainBridge.hash(data) == shared,
                          (try? data.write(to: url, options: .atomic)) != nil else { ok = false; continue }
                    revisions[name] = shared
                    pulled = true
                } else if let local {
                    if KeychainBridge.write(name, local) { revisions[name] = localRevision } else { ok = false }
                }
            }
            if revisions != before { known = revisions }
            // Рушій стежить за часом файла відміток: новий розклад теж має його перезапустити.
            if pulled { try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: file.path) }
            return ok
        } ?? false
    }

    @discardableResult func write(_ s: String) -> Bool {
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
        let name = "daily-" + DailyFormat.key(Date()) + ".json"
        try? Data(s.utf8).write(to: snapshots.appendingPathComponent(name), options: .atomic)
        let all = ((try? fm.contentsOfDirectory(atPath: snapshots.path)) ?? []).filter { $0.hasPrefix("daily-") }.sorted()
        for old in all.dropLast(14) { try? fm.removeItem(at: snapshots.appendingPathComponent(old)) }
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
    static func dayMonth(_ d: Date) -> String { let f = DateFormatter(); f.locale = uk; f.timeZone = tz; f.dateFormat = "d MMMM"; return f.string(from: d) }
    static func monthYear(_ d: Date) -> String { let f = DateFormatter(); f.locale = uk; f.timeZone = tz; f.dateFormat = "LLLL yyyy"; let s = f.string(from: d); return s.prefix(1).uppercased() + s.dropFirst() }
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
    var ask: Bool; var pend: Bool
    var chk: [Int]?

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
    var offName: String; var flags: [String]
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
}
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
    var key: String; var info: VDayInfo; var events: [String]; var own: [VOwn]; var spanish: String; var gym: String; var work: String; var ask: Bool; var college: String; var hist: VHist?
    var id: String { key }
}

struct VCount: Codable, Hashable { var planned: Int; var done: Int }
struct VCollege: Codable, Hashable { var present: Int; var absent: Int; var unknown: Int }
struct VTop: Codable, Hashable { var t: String; var n: Int }
struct VSeries: Codable, Hashable, Identifiable { var key: String; var pct: Int; var d: Int; var t: Int; var id: String { key } }
struct VStats: Codable, Hashable {
    var from: String; var to: String; var days: Int; var total: Int; var done: Int; var missed: Int; var pct: Int
    var streak: Int; var best: Int; var threshold: Int; var gym: VCount; var college: VCollege; var top: [VTop]; var series: [VSeries]
}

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
}
struct VMealInfo: Codable, Hashable { var safety: [String]; var weigh: String; var source: String }
struct VShopItem: Codable, Hashable, Identifiable { var id: String; var text: String; var name: String; var have: Bool; var bought: Bool; var extra: String; var es: String }
struct VShop: Codable, Hashable { var items: [VShopItem]; var unknown: [String] }
struct VEvent: Codable, Hashable, Identifiable {
    var id: String; var name: String; var date: String; var s: String; var e: String
    var place: String?; var note: String?; var rep: String?; var until: String?; var skip: [String]?
}
struct VResult: Codable, Hashable { var ok: Bool?; var err: String?; var msg: String?; var id: String? }
struct VImportPlan: Codable { var ok: Bool; var err: String?; var packed: String? }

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
        if let i = UIImage(named: name) { return i }
        return UIImage(contentsOfFile: DataStore.shared.photos.appendingPathComponent(file(name)).path)
    }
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
            do { try d.write(to: dir.appendingPathComponent(file(k)), options: .atomic); saved += 1 }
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
    private(set) var defaultsText = "{}"
    private(set) var loadNote = ""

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

    var hasPersonalData: Bool {
        guard FileManager.default.fileExists(atPath: DataStore.shared.defaults.path),
              let cfg = (try? JSONSerialization.jsonObject(with: Data(defaultsText.utf8))) as? [String: Any] else { return false }
        return cfg["_fixture"] == nil
    }

    // MARK: виклик JS

    @discardableResult
    func call(_ fn: String, _ args: [Any] = []) -> String {
        lock.lock(); defer { lock.unlock() }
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
            let written = store.write(call("pack"))
            if written { store.sync() }
            stamp = store.modified
            return written
        } ?? false
        if success { WidgetCenter.shared.reloadAllTimelines() }
        return success
    }

    // MARK: API

    func view(_ d: Date = Date()) -> VView? { decode(VView.self, call("view", [DailyFormat.ms(d)])) }
    func timeline(from d: Date, count: Int) -> [VView] { decode([VView].self, call("timeline", [DailyFormat.ms(d), count])) ?? [] }
    func day(_ key: String, now: Date = Date()) -> VDay? { decode(VDay.self, call("day", [key, DailyFormat.ms(now)])) }
    func month(year: Int, month0: Int) -> [VMonthDay] { decode([VMonthDay].self, call("month", [year, month0])) ?? [] }
    func stats(from: String, to: String, now: Date = Date()) -> VStats? { decode(VStats.self, call("stats", [from, to, DailyFormat.ms(now)])) }
    func notifications(from d: Date, days: Int = 5, max: Int = 55) -> [VNotif] { decode([VNotif].self, call("notifications", [DailyFormat.ms(d), days, max])) ?? [] }
    func care() -> VCare? { decode(VCare.self, call("care")) }
    func meals(dow: Int) -> VMeals? { decode(VMeals.self, call("meals", [dow])) }
    func dishes() -> [VDish] { decode([VDish].self, call("dishes")) ?? [] }
    func mealInfo() -> VMealInfo? { decode(VMealInfo.self, call("mealInfo")) }
    func shop() -> VShop? { decode(VShop.self, call("shop", [DailyFormat.ms(Date())])) }
    func events() -> [VEvent] { decode([VEvent].self, call("events")) ?? [] }
    func unconfirmed() -> [String] { decode([String].self, call("unconfirmed")) ?? [] }
    func configObject() -> [String: Any] {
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

    @discardableResult func act(_ a: ActionSpec, at d: Date = Date()) -> String {
        decode(VResult.self, call("act", [DailyFormat.ms(d), Engine.encode(a)]))?.msg ?? ""
    }
    @discardableResult func applyAction(_ a: ActionSpec, at d: Date = Date()) -> String? {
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
    @discardableResult func toggleItem(_ key: String, block: String, index: Int) -> VResult? { decode(VResult.self, call("toggleItem", [key, block, index, DailyFormat.ms(Date())])) }
    @discardableResult func setOff(from: String, to: String, name: String, remove: Bool = false) -> VResult? {
        decode(VResult.self, call("setOff", [Engine.json(["from": from, "to": to, "name": name, "kind": "vacation", "remove": remove] as [String: Any])]))
    }
    func asks(days: Int = 8) -> [VAsk] { decode([VAsk].self, call("asks", [DailyFormat.ms(Date()), days])) ?? [] }
    @discardableResult func answer(_ a: VAsk, _ choice: String, _ s: String, _ e: String) -> VResult? { decode(VResult.self, call("answer", [a.key, a.id, choice, s, e])) }
    func work(_ id: String? = nil) -> VWork? { decode(VWork?.self, call("work", [DailyFormat.ms(Date()), id ?? ""])) ?? nil }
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
                }
                let migration = decode(VResult.self, call("checkImport", [text, packed]))
                guard migration?.ok == true else { return migration ?? VResult(ok: false, err: "Не вдалося перевірити збережені зміни") }
                do {
                    try FileManager.default.createDirectory(at: store.snapshots, withIntermediateDirectories: true)
                    let before = store.snapshots.appendingPathComponent("before-import-" + UUID().uuidString + ".json")
                    try Data(exportText().utf8).write(to: before, options: .atomic)
                    try Data(text.utf8).write(to: store.defaults, options: .atomic)
                } catch {
                    return VResult(ok: false, err: "Не вдалося зберегти файл даних")
                }
                defaultsText = text
                let r = decode(VResult.self, call("init", [defaultsText, packed]))
                guard r?.ok == true, save() else {
                    if let previousFile { try? Data(previousFile.utf8).write(to: store.defaults, options: .atomic) }
                    else { try? FileManager.default.removeItem(at: store.defaults) }
                    defaultsText = previousDefaults
                    _ = call("init", [previousDefaults, previousPack])
                    return VResult(ok: false, err: "Не вдалося зберегти імпортовані дані")
                }
                let photos = o["photos"] as? [String: String] ?? [:]
                if DailyPhotos.save(photos) < photos.count { return VResult(ok: true, msg: "Дані імпортовано, деякі фото не збережено") }
                return VResult(ok: true, msg: "Дані Daily імпортовано")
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
    func exportText() -> String {
        lock.lock(); defer { lock.unlock() }
        let packed = call("pack")
        guard hasPersonalData,
              let cfg = try? JSONSerialization.jsonObject(with: Data(defaultsText.utf8)),
              let backup = try? JSONSerialization.jsonObject(with: Data(packed.utf8)) else { return packed }
        return Engine.json(["type": "daily.fullbackup", "version": DailyShared.version, "cfg": cfg, "backup": backup, "photos": DailyPhotos.export()] as [String: Any])
    }
    func resetAll() { call("reset") }
    func record() { call("record", [DailyFormat.ms(Date())]) }
}
