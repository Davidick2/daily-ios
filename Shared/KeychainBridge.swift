import CryptoKit
import Foundation
import Security

/// Спільне сховище застосунку й віджета, коли підпис не має App Group.
/// Sideloadly з безкоштовним Apple ID прибирає App Group, але обидві програми підписує однією
/// командою зі спільною групою Keychain. Файли тоді лежать у контейнері кожного процесу,
/// а зміни передаються через два записи Keychain: розклад (defaults) і відмітки (db).
enum KeychainBridge {
    private static let service = "ua.daily.shared"
    private static let heartbeat = "widget-seen"

    /// Група, у яку цей процес справді може записати. nil, якщо працює App Group або групи немає.
    static let group: String? = {
        guard DailyShared.groupURL == nil else { return nil }
        return SigningInfo.keychainCandidates.first(where: probe)
    }()

    private static func query(_ name: String, _ group: String) -> [String: Any] {
        [kSecClass as String: kSecClassGenericPassword,
         kSecAttrService as String: service,
         kSecAttrAccount as String: name,
         kSecAttrAccessGroup as String: group]
    }

    private static func store(_ name: String, _ data: Data, revision: String, group: String) -> Bool {
        let values: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrLabel as String: revision,
            // Віджет оновлюється й на заблокованому iPhone, дані не переносяться на інший пристрій.
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        let base = query(name, group)
        let status = SecItemUpdate(base as CFDictionary, values as CFDictionary)
        if status == errSecSuccess { return true }
        guard status == errSecItemNotFound else { return false }
        return SecItemAdd(base.merging(values) { $1 } as CFDictionary, nil) == errSecSuccess
    }

    private static func probe(_ group: String) -> Bool {
        store("probe-" + (Bundle.main.bundleIdentifier ?? "daily"), Data([1]), revision: "1", group: group)
    }

    static func hash(_ data: Data) -> String {
        SHA256.hash(data: data).map { String(format: "%02x", $0) }.joined()
    }

    /// Відбиток спільної версії. Читає лише атрибути, без самих даних.
    static func revision(_ name: String) -> String? {
        guard let group else { return nil }
        var q = query(name, group)
        q[kSecReturnAttributes as String] = true
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let item = out as? [String: Any] else { return nil }
        return item[kSecAttrLabel as String] as? String
    }

    static func read(_ name: String) -> Data? {
        guard let group else { return nil }
        var q = query(name, group)
        q[kSecReturnData as String] = true
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let packed = out as? Data else { return nil }
        return try? (packed as NSData).decompressed(using: .lzfse) as Data
    }

    static func write(_ name: String, _ data: Data) -> Bool {
        guard let group, let packed = try? (data as NSData).compressed(using: .lzfse) as Data else { return false }
        return store(name, packed, revision: hash(data), group: group)
    }

    /// Віджет залишає позначку, коли прочитав спільні дані: застосунок показує її в діагностиці.
    static func markWidgetSeen() {
        guard let group else { return }
        _ = store(heartbeat, Data([1]), revision: ISO8601DateFormatter().string(from: Date()), group: group)
    }
    static var widgetSeen: Date? { revision(heartbeat).flatMap { ISO8601DateFormatter().date(from: $0) } }
}
