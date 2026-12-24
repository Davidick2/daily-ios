import Foundation

/// Reads the entitlements from the installed executable's Mach-O signature and its profile.
/// The result remains on the device; the profile itself is never exported.
struct SigningInfo {
    let bundle: Bundle
    let signature: [String: Any]?
    let profile: [String: Any]?
    /// До якої миті діє профіль. У симуляторі профілю немає.
    let expires: Date?

    init(bundle: Bundle) {
        self.bundle = bundle
        self.signature = Self.signedEntitlements(bundle)
        let file = (try? Data(contentsOf: bundle.bundleURL.appendingPathComponent("embedded.mobileprovision"))).flatMap { Self.profile(in: $0) }
        self.profile = file?["Entitlements"] as? [String: Any]
        self.expires = file?["ExpirationDate"] as? Date
    }

    var signedGroups: [String]? { signature.map { $0["com.apple.security.application-groups"] as? [String] ?? [] } }
    var profileGroups: [String]? { profile.map { $0["com.apple.security.application-groups"] as? [String] ?? [] } }
    var team: String? { signature?["com.apple.developer.team-identifier"] as? String }
    var profileTeam: String? { profile?["com.apple.developer.team-identifier"] as? String }

    private static func uint32(_ data: Data, _ offset: Int, big: Bool = false) -> UInt32? {
        guard offset >= 0, offset <= data.count - 4 else { return nil }
        let bytes = data.subdata(in: offset..<offset + 4)
        return (big ? bytes : Data(bytes.reversed())).reduce(UInt32(0)) { ($0 << 8) | UInt32($1) }
    }

    private static func plist(_ bytes: Data) -> [String: Any]? {
        (try? PropertyListSerialization.propertyList(from: bytes, options: [], format: nil)) as? [String: Any]
    }

    private static func signedEntitlements(_ bundle: Bundle) -> [String: Any]? {
        guard let executable = bundle.executableURL,
              let data = try? Data(contentsOf: executable, options: .mappedIfSafe),
              uint32(data, 0) == 0xfeedfacf, let count = uint32(data, 16), count < 10_000 else { return nil }
        var cursor = 32
        for _ in 0..<count {
            guard let command = uint32(data, cursor), let size = uint32(data, cursor + 4), size >= 8,
                  Int(size) <= data.count - cursor else { return nil }
            defer { cursor += Int(size) }
            guard command == 0x1d else { continue }  // LC_CODE_SIGNATURE
            guard let signatureOffset = uint32(data, cursor + 8), let signatureSize = uint32(data, cursor + 12),
                  Int(signatureOffset) <= data.count - Int(signatureSize) else { return nil }
            let start = Int(signatureOffset), end = start + Int(signatureSize)
            guard uint32(data, start, big: true) == 0xfade0cc0,
                  let blobs = uint32(data, start + 8, big: true), blobs < 10_000 else { return nil }
            for i in 0..<Int(blobs) {
                let index = start + 12 + i * 8
                guard index + 8 <= end, let slot = uint32(data, index, big: true),
                      let offset = uint32(data, index + 4, big: true) else { return nil }
                guard slot == 5 else { continue }  // CSSLOT_ENTITLEMENTS (XML)
                let blob = start + Int(offset)
                guard blob + 8 <= end, uint32(data, blob, big: true) == 0xfade7171,
                      let length = uint32(data, blob + 4, big: true), length >= 8,
                      Int(length) <= end - blob else { return nil }
                var payload = data.subdata(in: blob + 8..<blob + Int(length))
                while payload.last == 0 { payload.removeLast() }
                return plist(payload)
            }
            return nil
        }
        return nil
    }

    /// Профіль — підписаний контейнер, усередині якого лежить звичайний plist.
    static func profile(in data: Data) -> [String: Any]? {
        guard let start = data.range(of: Data("<?xml".utf8)),
              let end = data.range(of: Data("</plist>".utf8), in: start.lowerBound..<data.endIndex) else { return nil }
        return plist(data.subdata(in: start.lowerBound..<end.upperBound))
    }

    static let app = SigningInfo(bundle: DailyShared.appBundle)
    static let widget: SigningInfo? = {
        if Bundle.main.bundleURL.pathExtension == "appex" { return SigningInfo(bundle: Bundle.main) }
        guard let url = DailyShared.appBundle.builtInPlugInsURL?.appendingPathComponent("DailyWidgets.appex"),
              let bundle = Bundle(url: url) else { return nil }
        return SigningInfo(bundle: bundle)
    }()

    static var commonGroups: [String]? {
        guard let appGroups = app.signedGroups, let widgetGroups = widget?.signedGroups else { return nil }
        var allowed = Set(appGroups).intersection(widgetGroups)
        if let profile = app.profileGroups { allowed.formIntersection(profile) }
        if let profile = widget?.profileGroups { allowed.formIntersection(profile) }
        return allowed.sorted()
    }

    /// Групи Keychain, дозволені підписом і застосунку, і віджету, у порядку спроб.
    /// "TEAM.*" у підписі для Keychain є звичайною назвою групи, тому пробується й сама ця назва.
    static var keychainCandidates: [String] {
        func list(_ info: SigningInfo?) -> [String]? { info?.signature.map { $0["keychain-access-groups"] as? [String] ?? [] } }
        let own = list(Bundle.main.bundleURL.pathExtension == "appex" ? widget : app) ?? []
        guard let a = list(app), let w = list(widget) else { return own }
        return a.filter { w.contains($0) }
    }

    static func report() -> String {
        func groups(_ values: [String]?) -> String {
            guard let values else { return "Не вдалося прочитати" }
            return values.isEmpty ? "Відсутні" : values.joined(separator: ", ")
        }
        let teamMatches = app.team != nil && app.team == widget?.team
        let hasGroup = DailyShared.groupURL != nil
        let bridge: String = KeychainBridge.group ?? (hasGroup ? "не потрібен" : "недоступний")
        var seen = "—"
        if let date = KeychainBridge.widgetSeen { seen = DailyFormat.key(date) + " " + DailyFormat.hm(date) }
        var lines: [String] = []
        lines.append("Застосунок: " + (app.bundle.bundleIdentifier ?? "—"))
        lines.append("Віджет: " + (widget?.bundle.bundleIdentifier ?? "—"))
        lines.append("Team ID збігається: " + (teamMatches ? "так" : "ні / невідомо"))
        lines.append("Групи підпису застосунку: " + groups(app.signedGroups))
        lines.append("Групи профілю застосунку: " + groups(app.profileGroups))
        lines.append("Групи підпису віджета: " + groups(widget?.signedGroups))
        lines.append("Групи профілю віджета: " + groups(widget?.profileGroups))
        lines.append("Спільні дозволені групи: " + groups(commonGroups))
        lines.append("Запис у спільний контейнер: " + (hasGroup ? "доступний" : "недоступний"))
        lines.append("Групи Keychain в обох підписах: " + groups(keychainCandidates))
        lines.append("Обмін через Keychain: " + bridge)
        lines.append("Віджет востаннє читав дані: " + seen)
        return lines.joined(separator: "\n")
    }
}

/// Безкоштовний Apple ID підписує програму на 7 днів. Потім iOS її не відкриває, доки підпис не поновлено,
/// тому Daily показує дату й нагадує заздалегідь.
enum SigningTerm {
    static let end: Date? = {
        var dates = [SigningInfo.app.expires, SigningInfo.widget?.expires]
        #if targetEnvironment(simulator)
        let a = ProcessInfo.processInfo.arguments
        if let i = a.firstIndex(of: "--daily-signed-until"), a.indices.contains(i + 1), a[i + 1].count == 16 {
            dates = [DailyFormat.date(String(a[i + 1].prefix(10)), minute: DailyFormat.minutes(String(a[i + 1].suffix(5))))]
        }
        #endif
        return known(dates, launch: DailyClock.now)
    }()
    /// Раніша з дат. Якщо Daily запустився вже після неї, підпис поновлено без заміни файла, і стара дата нічого не означає.
    static func known(_ dates: [Date?], launch: Date) -> Date? { dates.compactMap { $0 }.min().flatMap { $0 > launch ? $0 : nil } }
    static let advice = "Потім iPhone не зможе його відкрити. Підключи телефон до ноутбука й онови Daily у Sideloadly, дані залишаться."

    static func text(_ end: Date) -> String { DailyFormat.dayMonth(end) + ", " + DailyFormat.hm(end) }
    static func title(_ end: Date) -> String { "Онови Daily до " + text(end) }
    /// Лишилося не більше двох діб.
    static func soon(_ now: Date) -> Date? { end.flatMap { $0.timeIntervalSince(now) <= 2 * 86_400 ? $0 : nil } }

    /// Нагадування за два дні й за день до кінця. О тій самій годині, але не раніше 10:00 і не пізніше 21:00.
    static func reminders(end: Date, now: Date) -> [VNotif] {
        [2, 1].compactMap { (n: Int) -> VNotif? in
            guard let day = DailyFormat.calendar.date(byAdding: .day, value: -n, to: end) else { return nil }
            let minute = min(1260, max(600, DailyFormat.minutes(DailyFormat.hm(day))))
            let at = DailyFormat.date(DailyFormat.key(day), minute: minute)
            guard at > now, at < end else { return nil }
            return VNotif(id: "daily." + DailyFormat.key(at) + ".sign", at: DailyFormat.ms(at), title: title(end), body: advice + " Уже оновлено? Просто відкрий Daily.", cat: "sign", block: "")
        }
    }
}
