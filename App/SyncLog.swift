import Combine
import Foundation

// A short on-device history, to tell "iOS suspended Sing" from "iOS ignored the updates".
@MainActor
final class SyncLog: ObservableObject {
    struct Event: Codable, Identifiable {
        var id = UUID()
        let date: Date
        let text: String
    }

    static let shared = SyncLog()
    private static let key = "syncLog"
    @Published private(set) var events: [Event]

    private init() {
        events = UserDefaults.standard.data(forKey: Self.key)
            .flatMap { try? JSONDecoder().decode([Event].self, from: $0) } ?? []
    }

    func add(_ text: String) {
        events = Array(([Event(date: Date(), text: text)] + events).prefix(80))
        UserDefaults.standard.set(try? JSONEncoder().encode(events), forKey: Self.key)
    }

    var report: String {
        events.map { "\($0.date.formatted(date: .numeric, time: .standard))  \($0.text)" }.joined(separator: "\n")
    }
}
