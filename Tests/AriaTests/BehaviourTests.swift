import SwiftUI
import XCTest
@testable import Oralis

/// Answers every request that the services make, so that no test reaches the network.
final class StubProtocol: URLProtocol {
    nonisolated(unsafe) static var answer: (URLRequest) -> (Int, String) = { _ in (200, "{}") }
    nonisolated(unsafe) static var requests: [(url: String, body: String)] = []

    override class func canInit(with request: URLRequest) -> Bool {
        ["gmail.googleapis.com", "api.anthropic.com"].contains(request.url?.host ?? "")
    }
    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }
    override func stopLoading() {}
    override func startLoading() {
        var body = request.httpBody ?? Data()
        if let stream = request.httpBodyStream {
            stream.open()
            var buffer = [UInt8](repeating: 0, count: 65_536)
            while case let count = stream.read(&buffer, maxLength: buffer.count), count > 0 { body.append(contentsOf: buffer[0..<count]) }
        }
        Self.requests.append((request.url!.absoluteString, String(data: body, encoding: .utf8) ?? ""))
        let (status, text) = Self.answer(request)
        client?.urlProtocol(self, didReceive: HTTPURLResponse(url: request.url!, statusCode: status, httpVersion: nil, headerFields: nil)!, cacheStoragePolicy: .notAllowed)
        client?.urlProtocol(self, didLoad: Data(text.utf8))
        client?.urlProtocolDidFinishLoading(self)
    }
}

/// What a user meets, tested through the same calls that the app makes.
@MainActor
final class BehaviourTests: XCTestCase {
    private let account = EmailAccount(id: UUID(), displayName: "Test Person", emailAddress: "me@example.com",
                                       provider: .gmail, imapHost: "", imapPort: 993, smtpHost: "", smtpPort: 587, useOAuth: true)
    private let keyName = "oralis.anthropicAPIKey"
    private var savedKey: String?

    override func setUp() async throws {
        URLProtocol.registerClass(StubProtocol.self)
        StubProtocol.requests = []
        KeychainService.shared.save(key: "oauth.access.\(account.id)", value: "test")
        savedKey = UserDefaults.standard.string(forKey: keyName)
        UserDefaults.standard.set("test", forKey: keyName)
    }

    override func tearDown() async throws {
        URLProtocol.unregisterClass(StubProtocol.self)
        KeychainService.shared.delete(key: "oauth.access.\(account.id)")
        UserDefaults.standard.set(savedKey, forKey: keyName)
    }

    private func encoded(_ data: Data) -> String {
        data.base64EncodedString().replacingOccurrences(of: "+", with: "-").replacingOccurrences(of: "/", with: "_")
    }

    func testSearchKeepsSymbols() async throws {
        StubProtocol.answer = { _ in (200, "{}") }
        _ = try await GmailService(account: account).searchThreads(query: "R&D invoice c++")
        let url = try XCTUnwrap(URLComponents(string: StubProtocol.requests.first?.url ?? ""))
        XCTAssertEqual(url.percentEncodedQueryItems?.first { $0.name == "q" }?.value?.removingPercentEncoding, "R&D invoice c++")
        XCTAssertFalse(url.percentEncodedQuery?.contains("+") ?? true, "A plus sign reaches Gmail as a space")
    }

    func testEmailInAnOlderCharacterSetIsNotEmpty() async throws {
        let body = encoded(Data([0x43, 0x61, 0x66, 0xE9]))   // Café in windows-1252
        StubProtocol.answer = { request in
            request.url!.path.hasSuffix("/threads") ? (200, #"{"threads":[{"id":"t1"}]}"#) : (200, """
            {"id":"t1","messages":[{"id":"m1","internalDate":"0","labelIds":["INBOX"],"payload":{"mimeType":"text/plain",
            "headers":[{"name":"From","value":"A <a@example.com>"},{"name":"Content-Type","value":"text/plain; charset=windows-1252"}],
            "body":{"data":"\(body)"}}}]}
            """)
        }
        let threads = try await GmailService(account: account).fetchThreads(limit: 1)
        XCTAssertEqual(threads.first?.messages.first?.bodyPlain, "Café")
    }

    func testSubjectWithAccentsIsEncoded() {
        let mime = DraftMessage(to: [EmailAddress(name: "", address: "a@example.com")], subject: "Résumé", body: "Hi").toMIME()
        XCTAssertTrue(mime.components(separatedBy: "\r\n\r\n")[0].allSatisfy(\.isASCII), mime)
    }

    func testSubjectCannotAddARecipient() {
        let mime = DraftMessage(to: [EmailAddress(name: "", address: "a@example.com")], subject: "Hi\r\nBcc: x@example.com", body: "Hi").toMIME()
        XCTAssertFalse(mime.components(separatedBy: "\r\n").contains { $0.hasPrefix("Bcc:") }, mime)
    }

    func testKeyProblemIsReadableAloud() async {
        StubProtocol.answer = { _ in (401, #"{"type":"error","error":{"type":"authentication_error","message":"invalid x-api-key"}}"#) }
        do {
            _ = try await AIAgentService().send(userMessage: "Hi", history: [], context: EmailAgentContext(inboxSummary: ""))
            XCTFail("A refused key must be an error")
        } catch {
            XCTAssertFalse(error.localizedDescription.contains("{"), error.localizedDescription)
        }
    }

    func testAnswerThatNeverArrivedIsNotSilence() async {
        StubProtocol.answer = { _ in (200, #"{"content":[{"type":"thinking","thinking":""}],"stop_reason":"max_tokens"}"#) }
        do {
            let answer = try await AIAgentService().send(userMessage: "Hi", history: [], context: EmailAgentContext(inboxSummary: ""))
            XCTFail("Oralis would say nothing at all: '\(answer.text)'")
        } catch {}
    }

    /// The page says what will happen, and the click fails.
    func testUnsubscribeIsNotReportedBeforeItHappens() async throws {
        let html = """
        <p id=p>Confirm, and you will no longer receive our emails.</p>
        <button onclick="document.body.innerHTML='Sorry, something went wrong.'">Confirm unsubscribe</button>
        """
        let url = try XCTUnwrap(URL(string: "data:text/html;base64," + Data(html.utf8).base64EncodedString()))
        let outcome = await UnsubscribeBrowser().run(url)
        guard case .clicked = outcome else { return XCTFail("Expected an unconfirmed click, got \(outcome)") }
    }

    func testRemoveAccountIsAButtonOfItsOwn() async throws {
        // SwiftUI builds its accessibility tree only once a screen reader asks for it.
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXEnhancedUserInterface"))
        NSApp.accessibilitySetValue(true, forAttribute: NSAccessibility.Attribute(rawValue: "AXManualAccessibility"))
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 500, height: 100), styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSHostingView(rootView: AccountDetailRow(account: account) {})
        window.orderFrontRegardless()
        defer { window.close() }
        try await Task.sleep(nanoseconds: 500_000_000)
        var found: [String] = []
        func walk(_ element: Any, _ depth: Int) {
            guard depth < 12, let item = element as? NSAccessibilityProtocol else { return }
            found.append("\(item.accessibilityRole()?.rawValue ?? "?"): \(item.accessibilityLabel() ?? "")")
            for child in item.accessibilityChildren() ?? [] { walk(child, depth + 1) }
        }
        walk(window.contentView!, 0)
        print("accessibility tree: \(found)")
        XCTAssertTrue(found.contains("AXButton: Remove Test Person"), "\(found)")
    }
}
