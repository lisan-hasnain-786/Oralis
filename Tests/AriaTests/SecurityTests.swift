import XCTest
@testable import Oralis

final class SecurityTests: XCTestCase {

    private func meetingLink(_ location: String) -> String? {
        ICSParser.parse("""
        BEGIN:VCALENDAR
        BEGIN:VEVENT
        DTSTART:20270105T150000Z
        SUMMARY:Test
        LOCATION:\(location)
        END:VEVENT
        END:VCALENDAR
        """)?.meetingURL?.absoluteString
    }

    func testRealMeetingLinksAreFound() {
        XCTAssertEqual(meetingLink("https://zoom.us/j/123"), "https://zoom.us/j/123")
        XCTAssertEqual(meetingLink("https://us02web.zoom.us/j/123?pwd=abc"), "https://us02web.zoom.us/j/123?pwd=abc")
        XCTAssertEqual(meetingLink("https://meet.google.com/abc-defg-hij"), "https://meet.google.com/abc-defg-hij")
        XCTAssertEqual(meetingLink("http://zoom.us/j/123"), "https://zoom.us/j/123")
    }

    func testLookalikeMeetingLinksAreIgnored() {
        XCTAssertNil(meetingLink("https://zoom.us.example.com/j/123"))
        XCTAssertNil(meetingLink("https://notzoom.us/j/123"))
        XCTAssertNil(meetingLink("https://example.com/zoom.us"))
    }

    func testARealLinkAfterALookalikeIsStillFound() {
        XCTAssertEqual(meetingLink("https://zoom.us.example.com/a https://zoom.us/j/9"), "https://zoom.us/j/9")
    }

    func testUnencryptedMailPortIsRefused() async {
        do {
            try await IMAPClient().connect(host: "127.0.0.1", port: 143)
            XCTFail("Port 143 must be refused")
        } catch {
            XCTAssertTrue("\(error)".contains("143"), "\(error)")
        }
    }
}
