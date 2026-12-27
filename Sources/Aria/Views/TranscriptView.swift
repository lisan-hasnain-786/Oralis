import AppKit
import SwiftUI

/// The conversation as one text that VoiceOver and the arrow keys can read again.
///
/// It is an AppKit text view on purpose. On macOS 27, VoiceOver looking at a changing list of
/// SwiftUI messages can crash the app, which is why the message bubbles are hidden from it.
struct TranscriptView: NSViewRepresentable {
    let messages: [AgentMessage]

    static func text(for messages: [AgentMessage]) -> String {
        messages.map { ($0.role == .user ? "You: " : "Oralis: ") + $0.content }.joined(separator: "\n\n")
    }

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.hasVerticalScroller = true
        scroll.drawsBackground = false
        let view = TranscriptTextView(frame: .zero)
        view.isRichText = false
        view.allowsUndo = false
        view.drawsBackground = false
        view.font = .systemFont(ofSize: 14)
        view.textColor = .textColor
        view.textContainerInset = NSSize(width: 12, height: 12)
        view.isContinuousSpellCheckingEnabled = false
        view.isGrammarCheckingEnabled = false
        view.isAutomaticTextCompletionEnabled = false
        view.isVerticallyResizable = true
        view.maxSize = NSSize(width: CGFloat.greatestFiniteMagnitude, height: CGFloat.greatestFiniteMagnitude)
        view.autoresizingMask = [.width]
        view.textContainer?.widthTracksTextView = true
        view.setAccessibilityLabel("Conversation")
        scroll.documentView = view
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        (scroll.documentView as? TranscriptTextView)?.show(Self.text(for: messages))
    }
}

/// macOS only gives an editable text view a caret, and the caret is what lets the arrow keys
/// read lines, words and characters. So it is editable but refuses every change.
final class TranscriptTextView: NSTextView {
    func show(_ text: String) {
        guard text != string else { return }
        let caret = selectedRange()
        let reading = window?.firstResponder === self
        string = text
        let length = (text as NSString).length
        // Someone reading keeps their place. Otherwise start at the newest message.
        if reading, NSMaxRange(caret) <= length {
            setSelectedRange(caret)
        } else {
            let start = (text as NSString).range(of: "\n\n", options: .backwards)
            setSelectedRange(NSRange(location: start.location == NSNotFound ? 0 : NSMaxRange(start), length: 0))
            scrollToEndOfDocument(nil)
        }
    }

    override func shouldChangeText(in range: NSRange, replacementString: String?) -> Bool { false }

    /// Tab moves on instead of trying to type a tab.
    override func insertTab(_ sender: Any?) { window?.selectNextKeyView(self) }
    override func insertBacktab(_ sender: Any?) { window?.selectPreviousKeyView(self) }
}
