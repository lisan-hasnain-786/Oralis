import Foundation

struct EmailThread: Identifiable, Codable, Equatable {
    let id: UUID
    var remoteThreadID: String
    var accountID: UUID
    var subject: String
    var participants: [EmailAddress]
    var messages: [EmailMessage]
    var latestDate: Date
    var isRead: Bool
    var isStarred: Bool
    var labels: [String]
    var snippet: String           // one-line preview

    /// The newest email in the conversation, leaving out unsent drafts.
    var latestMessage: EmailMessage? { messages.last { !$0.isDraft } ?? messages.last }

    /// The newest email from someone else. A conversation also holds the owner's own replies,
    /// and those are not what "read it" or "reply to it" means.
    var latestReceived: EmailMessage? { messages.last { !$0.isDraft && !$0.isFromOwner } ?? latestMessage }

    /// Who a reply goes to.
    var replyRecipients: [EmailAddress] {
        guard let message = latestReceived else { return [] }
        if message.isFromOwner { return message.to }
        if let replyTo = message.replyTo, !replyTo.isEmpty { return replyTo }
        return [message.from]
    }

    var accessibilityLabel: String {
        let readState = isRead ? "" : "Unread. "
        let count = messages.count > 1 ? "\(messages.count) messages. " : ""
        let dateStr = RelativeDateTimeFormatter().localizedString(for: latestDate, relativeTo: Date())
        let from = (latestReceived?.from ?? participants.first)?.display ?? ""
        return "\(readState)\(count)\(from), \(subject), \(snippet), \(dateStr)"
    }
}
