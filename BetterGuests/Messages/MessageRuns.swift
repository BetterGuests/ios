import Foundation

enum MessageRuns {
    static func runEndIDs(_ messages: [ChatMessage], leaving: [String: Bool]) -> Set<String> {
        let after = settled(messages, leaving: leaving)
        let staying = after.indices
            .filter { leaving[after[$0].id] == nil && endsRun(after, $0) }
            .map { after[$0].id }
        let departing = messages.indices
            .filter { leaving[messages[$0].id] != nil && endsRun(messages, $0) }
            .map { messages[$0].id }
        return Set(staying + departing)
    }

    static func dayRemains(_ messages: [ChatMessage], leaving: [String: Bool], createdAt: String) -> Bool {
        settled(messages, leaving: leaving).contains { Dates.sameDay($0.createdAt, createdAt) }
    }

    private static func endsRun(_ messages: [ChatMessage], _ index: Int) -> Bool {
        guard index + 1 < messages.count else { return true }
        let current = messages[index]
        let next = messages[index + 1]
        if next.isRemoved { return true }
        return next.senderRole != current.senderRole || !Dates.sameDay(current.createdAt, next.createdAt)
    }

    private static func settled(_ messages: [ChatMessage], leaving: [String: Bool]) -> [ChatMessage] {
        messages.compactMap { message in
            guard let leavesNote = leaving[message.id] else { return message }
            return leavesNote ? message.asRemovalNote : nil
        }
    }
}
