import Foundation
import Security

enum SnapshotStore {
    private static let service = "Sing.LyricsSnapshot"
    private static let account = "currentLyricsSnapshot"

    // Sideloading tools re-sign the app with another team, so the group baked in at build
    // time can lack the team prefix. Try the original group, then the same group with the
    // real prefix, then the default group (shared only if the signer grants it to both).
    private static let groups: [String] = {
        let configured = Bundle.main.object(forInfoDictionaryKey: "SharedKeychainGroup") as? String ?? ""
        let usable = !configured.isEmpty && !configured.contains("$(")
        var result = usable ? [configured] : []
        if let assigned = defaultGroup() {
            if usable, let team = assigned.split(separator: ".").first,
               !configured.hasPrefix("\(team).") {
                result.append("\(team).\(configured)")
            }
            if !result.contains(assigned) { result.append(assigned) }
        }
        return result
    }()

    // The system reports which group it assigned to an item saved without one.
    private static func defaultGroup() -> String? {
        let probe: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: "Sing.GroupProbe",
            kSecAttrAccount as String: "probe"
        ]
        var item = probe
        item[kSecValueData as String] = Data()
        item[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        let added = SecItemAdd(item as CFDictionary, nil)
        guard added == errSecSuccess || added == errSecDuplicateItem else { return nil }
        var lookup = probe
        lookup[kSecReturnAttributes as String] = true
        lookup[kSecMatchLimit as String] = kSecMatchLimitOne
        var result: AnyObject?
        guard SecItemCopyMatching(lookup as CFDictionary, &result) == errSecSuccess else { return nil }
        return (result as? [String: Any])?[kSecAttrAccessGroup as String] as? String
    }

    private static func query(_ group: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account,
            kSecAttrAccessGroup as String: group
        ]
    }

    static func save(_ snapshot: LyricsSnapshot) -> Bool {
        guard let data = try? JSONEncoder().encode(snapshot) else { return false }
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        for group in groups {
            let item = Self.query(group)
            var status = SecItemUpdate(item as CFDictionary, attributes as CFDictionary)
            if status == errSecItemNotFound {
                status = SecItemAdd(item.merging(attributes) { _, value in value } as CFDictionary, nil)
            }
            if status == errSecSuccess { return true }
        }
        return false
    }

    static func load() -> LyricsSnapshot? {
        for group in groups {
            var lookup = Self.query(group)
            lookup[kSecReturnData as String] = true
            lookup[kSecMatchLimit as String] = kSecMatchLimitOne
            var result: AnyObject?
            if SecItemCopyMatching(lookup as CFDictionary, &result) == errSecSuccess,
               let data = result as? Data,
               let snapshot = try? JSONDecoder().decode(LyricsSnapshot.self, from: data) {
                return snapshot
            }
        }
        return nil
    }

    static func clear() {
        for group in groups { SecItemDelete(query(group) as CFDictionary) }
    }
}
