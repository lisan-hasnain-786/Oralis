import Carbon.HIToolbox
import SwiftUI
import XCTest
@testable import Oralis

@MainActor
final class BugFixTests: XCTestCase {
    private let accountID = UUID()

    private func message(_ from: String, labels: [String] = ["INBOX"], body: String = "Body", to: String = "", replyTo: String = "") -> EmailMessage {
        var m = EmailMessage.placeholder(accountID: accountID)
        m.from = EmailAddress(name: "", address: from)
        m.to = EmailAddress.list(fromHeader: to)
        m.replyTo = EmailAddress.list(fromHeader: replyTo)
        m.labels = labels
        m.bodyPlain = body
        m.subject = "Lunch"
        m.messageIDHeader = "<\(body)@mail>"
        return m
    }

    private func thread(_ messages: [EmailMessage]) -> EmailThread {
        EmailThread(id: UUID(), remoteThreadID: "t1", accountID: accountID, subject: "Lunch", participants: messages.map(\.from),
                    messages: messages, latestDate: Date(), isRead: true, isStarred: false, labels: [], snippet: "")
    }

    func testGreetingNamesNobodyUntilANameIsSet() {
        for name in [nil, "", "  "] { XCTAssertEqual(AppState.greeting(name: name), "Hi, how can I help you?") }
        XCTAssertEqual(AppState.greeting(name: " Sam "), "Hi Sam, how can I help you?")
    }

    func testReplyGoesToTheOtherPerson() throws {
        let t = thread([message("Ann <ann@example.com>", body: "one"),
                        message("Bob <bob@example.com>", body: "two"),
                        message("Me <me@example.com>", labels: ["SENT"], body: "three"),
                        message("Me <me@example.com>", labels: ["DRAFT"], body: "four")])
        XCTAssertEqual(t.latestReceived?.bodyPlain, "two")
        let draft = try XCTUnwrap(DraftMessage.reply(to: t, body: "Yes"))
        XCTAssertEqual(draft.to.map(\.bare), ["bob@example.com"])
        XCTAssertEqual(draft.remoteThreadID, "t1")
        let mime = draft.toMIME()
        XCTAssertTrue(mime.hasPrefix("To: bob@example.com\r\nSubject: Re: Lunch\r\nIn-Reply-To: <two@mail>\r\nReferences: <two@mail>\r\n"), mime)
    }

    func testReplyWhenOnlyTheOwnerHasWritten() throws {
        let t = thread([message("Me <me@example.com>", labels: ["SENT"], to: "\"Lee, Sam\" <sam@example.com>, kim@example.com")])
        XCTAssertEqual(try XCTUnwrap(DraftMessage.reply(to: t, body: "Hi")).to.map(\.bare), ["sam@example.com", "kim@example.com"])
    }

    func testReplyToHeaderIsUsed() throws {
        let t = thread([message("List <list@example.com>", replyTo: "Ann <ann@example.com>")])
        XCTAssertEqual(try XCTUnwrap(DraftMessage.reply(to: t, body: "Hi")).to.map(\.bare), ["ann@example.com"])
    }

    func testAnAddressInsideANameIsNotARecipient() {
        XCTAssertEqual(EmailAddress(name: "", address: "\"x@evil.example\" <ann@example.com>").bare, "ann@example.com")
    }

    func testForwardCarriesTheOriginal() throws {
        let draft = try XCTUnwrap(DraftMessage.forward(thread([message("Ann <ann@example.com>", body: "Meet at noon")]),
                                                       to: EmailAddress(name: "", address: "bob@example.com"), body: "See below"))
        XCTAssertTrue(draft.body.hasPrefix("See below"))
        XCTAssertTrue(draft.body.contains("From: Ann <ann@example.com>"))
        XCTAssertTrue(draft.body.contains("Meet at noon"))
        XCTAssertEqual(draft.subject, "Fwd: Lunch")
    }

    func testLongAccentedSubjectSurvives() {
        let subject = String(repeating: "Prüfung für José 🎉 ", count: 8).trimmingCharacters(in: .whitespaces)
        let header = DraftMessage.encodedHeader(subject)
        let words = header.components(separatedBy: "\r\n ")
        XCTAssertTrue(words.allSatisfy { $0.count <= 75 })
        let decoded = words.compactMap { Data(base64Encoded: String($0.dropFirst(10).dropLast(2))) }.reduce(Data(), +)
        XCTAssertEqual(String(data: decoded, encoding: .utf8), subject)
    }

    func testCutOffActionIsNotReadOut() throws {
        let data = Data(#"{"content":[{"type":"thinking"},{"type":"text","text":"Sure. { \"action\": \"dele"}],"stop_reason":"max_tokens"}"#.utf8)
        XCTAssertEqual(try AIAgentService.reply(from: data), "Sure. ")
    }

    func testServiceErrorsAreSentences() {
        let google = #"{"error":{"code":400,"message":"Invalid To header"}}"#
        XCTAssertEqual(OralisError.apiError(google).localizedDescription, "Invalid To header")
        XCTAssertEqual(OralisError.apiError("2 of 3 emails could not be changed.").localizedDescription, "2 of 3 emails could not be changed.")
    }

    func testDatesThatCannotBeReadAreNotGuessed() {
        XCTAssertNotNil(AppState.parseDate("2026-11-15T14:00:00"))
        XCTAssertNil(AppState.parseDate("next Friday"))
    }

    func testFormValuesAreEscaped() throws {
        let body = try XCTUnwrap(["code": "4/a+b&c=d"].percentEncoded())
        XCTAssertEqual(String(data: body, encoding: .utf8), "code=4%2Fa%2Bb%26c%3Dd")
    }

    func testNumericEntities() {
        XCTAssertEqual(GmailMessage.stripHTML("<p>It&#8217;s &#x1F389; done</p>"), "It’s 🎉 done")
    }

    func testCalendarWithoutEventsNamesTheRightPeriod() {
        XCTAssertEqual(CalendarService.shared.formatEventSummary([], days: 30), "No upcoming events in the next 30 days.")
    }

    func testRemovingAnAccountRemovesItsLogin() {
        for key in ["oauth.access", "oauth.refresh", "oauth.expiry", "imap.password"] {
            KeychainService.shared.save(key: "\(key).\(accountID)", value: "secret")
        }
        XCTAssertNotNil(KeychainService.loadAccessToken(for: accountID))
        KeychainService.forget(accountID)
        XCTAssertNil(KeychainService.loadAccessToken(for: accountID))
        XCTAssertNil(KeychainService.loadRefreshToken(for: accountID))
        XCTAssertNil(KeychainService.loadPassword(for: accountID))
    }

    func testGlobalShortcutNeedsNoPermission() throws {
        var presses = 0
        let hotKey = try XCTUnwrap(GlobalHotKey(keyCode: UInt32(kVK_F19), modifiers: UInt32(controlKey | cmdKey)) { presses += 1 })
        var event: EventRef?
        XCTAssertEqual(CreateEvent(nil, OSType(kEventClassKeyboard), UInt32(kEventHotKeyPressed), 0, 0, &event), noErr)
        SendEventToEventTarget(try XCTUnwrap(event), GetApplicationEventTarget())
        XCTAssertEqual(presses, 1)
        withExtendedLifetime(hotKey) {}
    }

    /// Uses the app's real account list, so it runs only on a test machine.
    func testSwitchingAndRemovingAccountsDropsTheirMail() throws {
        try XCTSkipUnless(ProcessInfo.processInfo.environment["CI"] != nil)
        func account(_ address: String) -> EmailAccount {
            EmailAccount(id: UUID(), displayName: address, emailAddress: address, provider: .gmail,
                         imapHost: "", imapPort: 993, smtpHost: "", smtpPort: 587, useOAuth: true)
        }
        let state = AppState(), first = account("one@example.com"), second = account("two@example.com")
        state.addAccount(first)
        state.addAccount(second)
        state.threads = [thread([message("Ann <ann@example.com>")])]
        state.select(first)
        XCTAssertEqual(state.selectedAccount?.id, first.id)
        XCTAssertTrue(state.threads.isEmpty, "The other account's mail is still showing")

        let folder = try XCTUnwrap(FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask).first)
        let saved = folder.appendingPathComponent("Oralis/inbox-\(first.id.uuidString).json")
        try Data("[]".utf8).write(to: saved)
        state.removeAccount(first)
        XCTAssertFalse(FileManager.default.fileExists(atPath: saved.path), "The removed account's mail is still on disk")
        XCTAssertEqual(state.selectedAccount?.id, second.id)
        state.removeAccount(second)
        XCTAssertNil(state.selectedAccount)
    }
}

/// With VoiceOver on, the conversation is one text that can be read again.
@MainActor
final class TranscriptTests: XCTestCase {
    private let messages = [
        AgentMessage(role: .user, content: "Any mail?"),
        AgentMessage(role: .assistant, content: "Two emails."),
    ]

    func testEveryMessageIsThereWithWhoSaidIt() {
        XCTAssertEqual(TranscriptView.text(for: messages), "You: Any mail?\n\nOralis: Two emails.")
    }

    func testCaretStartsAtTheNewestMessageAndStaysWhileReading() {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 300, height: 200), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        let view = TranscriptTextView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
        window.contentView = view
        view.show(TranscriptView.text(for: messages))
        XCTAssertEqual((view.string as NSString).substring(from: view.selectedRange().location), "Oralis: Two emails.")

        XCTAssertTrue(window.makeFirstResponder(view))
        view.setSelectedRange(NSRange(location: 5, length: 0))
        view.show(TranscriptView.text(for: messages + [AgentMessage(role: .assistant, content: "Done.")]))
        XCTAssertEqual(view.selectedRange().location, 5)
        XCTAssertTrue(view.string.hasSuffix("Oralis: Done."))
    }

    func testTypingChangesNothing() {
        let view = TranscriptTextView(frame: NSRect(x: 0, y: 0, width: 300, height: 200))
        view.show("Oralis: Hello")
        view.insertText("x", replacementRange: NSRange(location: 0, length: 0))
        view.deleteBackward(nil)
        XCTAssertEqual(view.string, "Oralis: Hello")
    }

    /// The menu must be reachable whatever macOS's Keyboard navigation setting says.
    @MainActor
    func testAMenuTakesTheKeyboardAndReportsTheChoice() throws {
        var chosen = 1
        let view = NSHostingView(rootView: KeyPopUp("Size", selection: .init(get: { chosen }, set: { chosen = $0 }),
                                                    items: [(1, "One"), (2, "Two")]))
        view.frame = NSRect(x: 0, y: 0, width: 200, height: 40)
        let window = NSWindow(contentRect: view.frame, styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = view
        view.layoutSubtreeIfNeeded()
        func find(_ view: NSView) -> KeyPopUpButton? { view as? KeyPopUpButton ?? view.subviews.lazy.compactMap(find).first }
        let button = try XCTUnwrap(find(view))
        XCTAssertTrue(button.canBecomeKeyView)
        XCTAssertEqual(button.accessibilityLabel(), "Size")
        XCTAssertEqual(button.titleOfSelectedItem, "One")
        button.selectItem(withTitle: "Two")
        button.sendAction(button.action, to: button.target)
        XCTAssertEqual(chosen, 2)
    }
}
