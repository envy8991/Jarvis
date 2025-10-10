import Foundation

struct ConversationEntry: Identifiable, Codable, Equatable {
    enum Role: String, Codable {
        case user
        case assistant
        case system
    }

    let id: UUID
    let role: Role
    let text: String
    let timestamp: Date

    init(id: UUID = UUID(), role: Role, text: String, timestamp: Date = Date()) {
        self.id = id
        self.role = role
        self.text = text
        self.timestamp = timestamp
    }
}

struct ConversationStore {
    private let encoder: JSONEncoder
    private let decoder: JSONDecoder

    init() {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        encoder.outputFormatting = [.sortedKeys]
        self.encoder = encoder

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        self.decoder = decoder
    }

    func load() -> [ConversationEntry] {
        guard let data = UserDefaults.standard.data(forKey: UserDefaultsKeys.conversationHistory) else {
            return []
        }

        do {
            let entries = try decoder.decode([ConversationEntry].self, from: data)
            return entries.sorted { $0.timestamp < $1.timestamp }
        } catch {
            UserDefaults.standard.removeObject(forKey: UserDefaultsKeys.conversationHistory)
            return []
        }
    }

    func save(_ entries: [ConversationEntry]) {
        do {
            let data = try encoder.encode(entries)
            UserDefaults.standard.set(data, forKey: UserDefaultsKeys.conversationHistory)
        } catch {
            // Silently fail; persistence is a best-effort enhancement.
        }
    }

    func clear() {
        UserDefaults.standard.removeObject(forKey: UserDefaultsKeys.conversationHistory)
    }
}
