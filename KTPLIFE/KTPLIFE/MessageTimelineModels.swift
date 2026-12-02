import SwiftUI

struct ConversationRenderWindow {
    private let pageSize = 50
    private(set) var visibleCount = 0

    mutating func reset(totalCount: Int) {
        visibleCount = min(pageSize, totalCount)
    }

    mutating func loadEarlierMessages(totalCount: Int) {
        visibleCount = min(totalCount, visibleCount + pageSize)
    }

    /// Keeps a user-expanded history window intact when an incremental delta
    /// arrives, while still handling a concurrent deletion.
    mutating func clamp(to totalCount: Int) {
        visibleCount = min(visibleCount, totalCount)
    }

    func hasEarlierMessages(totalCount: Int) -> Bool {
        visibleCount < totalCount
    }
}

struct ConversationMessageMerge {
    let messages: [KTPMessage]
    let updatedMessages: [KTPMessage]
    let newMessageIDs: Set<String>
    let deletedMessageIDs: Set<String>
}

enum MessageGrouping {
    /// Consecutive messages from one person remain a single visual group unless
    /// there has been a meaningful pause in the conversation.
    static let maximumInterval: TimeInterval = 5 * 60
}

enum ConversationScrollRequest: Equatable {
    case preservePosition(String)
    case latest(UUID)
}

struct MessageSender {
    let id: String?
    let name: String
    let imageURL: URL?
}

struct MessageReactionDetails: Identifiable {
    let messageID: String
    let reaction: MessageReactionSummary

    var id: String { "\(messageID)-\(reaction.emoji)" }
}
