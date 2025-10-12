import Foundation

@main
struct TrimVerification {
    static func makeEntry(_ index: Int) -> ConversationEntry {
        ConversationEntry(role: index % 2 == 0 ? .assistant : .user, text: "Message #\(index)")
    }

    @discardableResult
    static func trimConversation(entries: inout [ConversationEntry], limit: Int) -> Bool {
        let maxEntries = limit * 2
        guard entries.count > maxEntries else { return false }
        entries = Array(entries.suffix(maxEntries))
        return true
    }

    static func main() {
        let store = ConversationStore()

        UserDefaults.standard.removeObject(forKey: UserDefaultsKeys.conversationHistory)

        let entries = (1...6).map(makeEntry)
        store.save(entries)

        var loaded = store.load()
        precondition(loaded.count == 6, "Expected six entries before trimming")

        let reducedLimit = 2
        if trimConversation(entries: &loaded, limit: reducedLimit) {
            store.save(loaded)
        }

        let reloaded = store.load()

        print("Entries after relaunch: \(reloaded.map { $0.text })")
        precondition(reloaded.count == 4, "Expected four entries after trimming and relaunch")
        precondition(reloaded.first?.text == "Message #3", "Oldest entries should be trimmed")

        print("Trim verification succeeded")

        UserDefaults.standard.removeObject(forKey: UserDefaultsKeys.conversationHistory)
    }
}
