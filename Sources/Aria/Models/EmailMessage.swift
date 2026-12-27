import Foundation

// MARK: - EmailAddress

struct EmailAddress: Codable, Equatable, Hashable {
    var name: String
    var address: String

    var display: String { name.isEmpty ? address : "\(name) <\(address)>" }

    /// Only the address itself. Gmail gives whole header values such as
    /// `"Lee, Sam" <sam@example.com>`, and the name part may hold another address.
    var bare: String {
        if let close = address.lastIndex(of: ">"),
           let open = address[..<close].lastIndex(of: "<") {
            return address[address.index(after: open)..<close].trimmingCharacters(in: .whitespacesAndNewlines)
        }
        return address.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Splits a To or Reply-To header into its addresses. Commas inside quoted names don't count.
    static func list(fromHeader header: String) -> [EmailAddress] {
        var parts: [String] = [""]
        var quoted = false
        for ch in header {
            if ch == "\"" { quoted.toggle() }
            if ch == ",", !quoted { parts.append("") } else { parts[parts.count - 1].append(ch) }
        }
        return parts.map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { $0.contains("@") }
            .map { EmailAddress(name: "", address: $0) }
    }
}

// MARK: - EmailMessage

struct EmailMessage: Identifiable, Codable, Equatable {
    let id: UUID
    var remoteID: String          // server-side UID / message-id
    var accountID: UUID

    var from: EmailAddress
    var to: [EmailAddress]
    var cc: [EmailAddress]
    var subject: String
    var bodyPlain: String         // plain-text body
    var bodyHTML: String          // HTML body (empty if none)
    var date: Date
    var isRead: Bool
    var isStarred: Bool
    var labels: [String]          // Gmail labels / Outlook categories

    // Links found in the email body, extracted on fetch
    var links: [EmailLink]

    // Unsubscribe info parsed from List-Unsubscribe header
    var unsubscribeURL: URL?
    var unsubscribeEmail: String?
    var unsubscribeEmailSubject: String? = nil
    /// The sender supports RFC 8058 one-click unsubscribe (List-Unsubscribe-Post header).
    var unsubscribeOneClick: Bool = false

    // Calendar invite attachment, if present
    var calendarInvite: CalendarInvite?
    /// Gmail attachment holding the .ics, fetched after the thread loads.
    var calendarAttachmentID: String? = nil

    /// Where the sender asked for replies to go, if not to the From address.
    var replyTo: [EmailAddress]? = nil
    /// The Message-ID and References headers, which keep a reply in its conversation.
    var messageIDHeader: String? = nil
    var referencesHeader: String? = nil
    var attachmentCount: Int? = nil

    var isDraft: Bool { labels.contains("DRAFT") }
    /// Sent by the account's owner rather than received.
    var isFromOwner: Bool { labels.contains("SENT") && !labels.contains("INBOX") }

    var accessibilityLabel: String {
        let readState = isRead ? "" : "Unread. "
        let dateStr = RelativeDateTimeFormatter().localizedString(for: date, relativeTo: Date())
        return "\(readState)\(from.display), \(subject), \(dateStr)"
    }

    var hasUnsubscribeOption: Bool {
        unsubscribeURL != nil || unsubscribeEmail != nil || bodyUnsubscribeLink != nil
    }

    /// A link in the body that looks like an unsubscribe page, for senders without the header.
    var bodyUnsubscribeLink: URL? {
        links.first { ($0.title + " " + $0.url.absoluteString).lowercased().contains("unsubscribe") }?.url
    }
}

// MARK: - EmailLink

struct EmailLink: Identifiable, Codable, Equatable {
    let id: UUID
    var title: String
    var url: URL
}

// MARK: - CalendarInvite

struct CalendarInvite: Codable, Equatable {
    var title: String
    var startDate: Date
    var endDate: Date
    var organizer: EmailAddress
    var location: String
    var meetingURL: URL?         // Zoom / Teams / Meet link
    var icsData: Data            // raw iCalendar data
    var isAllDay: Bool = false

    var accessibilityDescription: String {
        let formatter = DateFormatter()
        formatter.dateStyle = .full
        formatter.timeStyle = .short
        var desc = "\(title), \(formatter.string(from: startDate))."
        if let url = meetingURL { desc += " Virtual meeting at \(url.host ?? url.absoluteString)." }
        return desc
    }
}
