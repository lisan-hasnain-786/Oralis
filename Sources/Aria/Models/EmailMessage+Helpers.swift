import Foundation

extension EmailMessage {
    static func placeholder(accountID: UUID) -> EmailMessage {
        EmailMessage(
            id: UUID(), remoteID: "", accountID: accountID,
            from: EmailAddress(name: "", address: ""),
            to: [], cc: [], subject: "", bodyPlain: "", bodyHTML: "",
            date: Date(), isRead: true, isStarred: false,
            labels: [], links: [],
            unsubscribeURL: nil, unsubscribeEmail: nil, calendarInvite: nil
        )
    }
}

extension DraftMessage {
    /// Plain-text RFC 5322 message.
    func toMIME() -> String {
        func addresses(_ list: [EmailAddress]) -> String {
            list.map { Self.headerSafe($0.bare) }.joined(separator: ", ")
        }
        var lines = ["To: \(addresses(to))"]
        if !cc.isEmpty { lines.append("Cc: \(addresses(cc))") }
        if !bcc.isEmpty { lines.append("Bcc: \(addresses(bcc))") }
        lines.append("Subject: \(Self.encodedHeader(subject))")
        if let inReplyTo, !inReplyTo.isEmpty {
            let id = Self.headerSafe(inReplyTo)
            lines.append("In-Reply-To: \(id)")
            let earlier = Self.headerSafe(references ?? "")
            lines.append("References: \(earlier.isEmpty ? id : earlier + " " + id)")
        }
        lines += ["MIME-Version: 1.0", "Content-Type: text/plain; charset=UTF-8", "Content-Transfer-Encoding: base64"]
        let text = body.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\n", with: "\r\n")
        let encoded = Data(text.utf8).base64EncodedString(options: [.lineLength76Characters, .endLineWithCarriageReturn, .endLineWithLineFeed])
        return lines.joined(separator: "\r\n") + "\r\n\r\n" + encoded
    }

    /// One header line: a line break in it would start a new header.
    static func headerSafe(_ value: String) -> String {
        value.components(separatedBy: .newlines).map { $0.trimmingCharacters(in: .whitespaces) }
            .filter { !$0.isEmpty }.joined(separator: " ")
    }

    /// Headers are ASCII only, so other characters go in RFC 2047 encoded words.
    static func encodedHeader(_ value: String) -> String {
        let line = headerSafe(value)
        guard !line.allSatisfy(\.isASCII) else { return line }
        var words: [String] = []
        var current = ""
        for ch in line {
            if current.utf8.count + String(ch).utf8.count > 45 { words.append(current); current = "" }
            current.append(ch)
        }
        words.append(current)
        return words.map { "=?UTF-8?B?\(Data($0.utf8).base64EncodedString())?=" }.joined(separator: "\r\n ")
    }

    static func subject(_ subject: String, prefixed prefix: String) -> String {
        subject.lowercased().hasPrefix(prefix.lowercased()) ? subject : "\(prefix) \(subject)"
    }

    static func reply(to thread: EmailThread, body: String) -> DraftMessage? {
        let recipients = thread.replyRecipients
        guard let message = thread.latestReceived, !recipients.isEmpty else { return nil }
        return DraftMessage(to: recipients, subject: subject(thread.subject, prefixed: "Re:"), body: body,
                            replyToMessageID: message.remoteID, inReplyTo: message.messageIDHeader,
                            references: message.referencesHeader, remoteThreadID: thread.remoteThreadID)
    }

    /// A forward carries the original email under whatever the user wrote.
    static func forward(_ thread: EmailThread, to address: EmailAddress, body: String) -> DraftMessage? {
        guard let message = thread.latestReceived else { return nil }
        let date = DateFormatter()
        date.dateStyle = .full
        date.timeStyle = .short
        let original = """
        ---------- Forwarded message ---------
        From: \(message.from.display)
        Date: \(date.string(from: message.date))
        Subject: \(message.subject)

        \(message.bodyPlain)
        """
        return DraftMessage(to: [address], subject: subject(thread.subject, prefixed: "Fwd:"),
                            body: body.isEmpty ? original : "\(body)\n\n\(original)",
                            forwardOfMessageID: message.remoteID)
    }
}
