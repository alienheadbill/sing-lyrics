import Foundation
import Security

// The app and its widget extension share small items through one keychain group.
enum SharedKeychain {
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

    private static func query(_ group: String, _ service: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: "current",
            kSecAttrAccessGroup as String: group
        ]
    }

    static func save(_ data: Data, service: String) -> Bool {
        let attributes: [String: Any] = [
            kSecValueData as String: data,
            kSecAttrAccessible as String: kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        ]
        for group in groups {
            let item = query(group, service)
            var status = SecItemUpdate(item as CFDictionary, attributes as CFDictionary)
            if status == errSecItemNotFound {
                status = SecItemAdd(item.merging(attributes) { _, value in value } as CFDictionary, nil)
            }
            if status == errSecSuccess { return true }
        }
        return false
    }

    static func load(service: String) -> Data? {
        for group in groups {
            var lookup = query(group, service)
            lookup[kSecReturnData as String] = true
            lookup[kSecMatchLimit as String] = kSecMatchLimitOne
            var result: AnyObject?
            if SecItemCopyMatching(lookup as CFDictionary, &result) == errSecSuccess,
               let data = result as? Data { return data }
        }
        return nil
    }

    static func clear(service: String) {
        for group in groups { SecItemDelete(query(group, service) as CFDictionary) }
    }
}

enum SnapshotStore {
    private static let service = "Sing.LyricsSnapshot"

    static func save(_ snapshot: LyricsSnapshot) -> Bool {
        guard let data = try? JSONEncoder().encode(snapshot) else { return false }
        return SharedKeychain.save(data, service: service)
    }

    static func load() -> LyricsSnapshot? {
        SharedKeychain.load(service: service).flatMap { try? JSONDecoder().decode(LyricsSnapshot.self, from: $0) }
    }

    static func clear() { SharedKeychain.clear(service: service) }
}

// A sharper cover than the tiny thumbnail that fits in the Live Activity state.
enum CoverStore {
    private struct Cover: Codable {
        let id: String
        let data: Data
    }
    private static let service = "Sing.Cover"

    static func save(_ data: Data, id: String) {
        guard let encoded = try? JSONEncoder().encode(Cover(id: id, data: data)) else { return }
        _ = SharedKeychain.save(encoded, service: service)
    }

    static func load(id: String) -> Data? {
        guard let data = SharedKeychain.load(service: service),
              let cover = try? JSONDecoder().decode(Cover.self, from: data), cover.id == id else { return nil }
        return cover.data
    }
}
