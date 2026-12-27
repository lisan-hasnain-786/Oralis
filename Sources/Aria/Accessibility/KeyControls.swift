import AppKit
import SwiftUI

// macOS leaves menus and sliders out of the Tab order until "Keyboard navigation" is switched on
// in System Settings, and Tab in a SwiftUI scroll view only sees what is on screen. An app can't
// turn that setting on for itself, so these controls and this scroll view don't depend on it.

/// A pop-up menu that Tab always reaches. Space opens it.
struct KeyPopUp<Value: Hashable>: NSViewRepresentable {
    struct Group {
        var title: String? = nil
        var items: [(value: Value, name: String)]
    }

    let label: String
    @Binding var selection: Value
    let groups: [Group]
    /// Puts the keyboard here as soon as it appears.
    var takesFocus = false

    init(_ label: String, selection: Binding<Value>, groups: [Group], takesFocus: Bool = false) {
        self.label = label
        _selection = selection
        self.groups = groups
        self.takesFocus = takesFocus
    }

    init(_ label: String, selection: Binding<Value>, items: [(value: Value, name: String)], takesFocus: Bool = false) {
        self.init(label, selection: selection, groups: [Group(items: items)], takesFocus: takesFocus)
    }

    private var items: [(value: Value, name: String)] { groups.flatMap(\.items) }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> KeyPopUpButton {
        let button = KeyPopUpButton(frame: .zero, pullsDown: false)
        button.takesFocus = takesFocus
        button.target = context.coordinator
        button.action = #selector(Coordinator.picked(_:))
        return button
    }

    func updateNSView(_ button: KeyPopUpButton, context: Context) {
        context.coordinator.parent = self
        let titles = groups.flatMap { [$0.title ?? ""] + $0.items.map(\.name) }
        if context.coordinator.titles != titles {
            context.coordinator.titles = titles
            button.removeAllItems()
            var tag = 0
            for group in groups {
                if let title = group.title { button.menu?.addItem(.sectionHeader(title: title)) }
                for item in group.items {
                    // Added directly, because NSPopUpButton merges items with the same name.
                    let choice = NSMenuItem(title: item.name, action: nil, keyEquivalent: "")
                    choice.tag = tag
                    button.menu?.addItem(choice)
                    tag += 1
                }
            }
        }
        let chosen = items.firstIndex { $0.value == selection }
        button.select(chosen.flatMap { index in button.itemArray.first { $0.tag == index && !$0.isSectionHeader } })
        button.isEnabled = context.environment.isEnabled
        button.setAccessibilityLabel(label)
    }

    final class Coordinator: NSObject {
        var parent: KeyPopUp
        var titles: [String] = []
        init(_ parent: KeyPopUp) { self.parent = parent }

        @objc func picked(_ sender: NSPopUpButton) {
            let items = parent.items
            guard let tag = sender.selectedItem?.tag, items.indices.contains(tag) else { return }
            parent.selection = items[tag].value
        }
    }
}

final class KeyPopUpButton: NSPopUpButton {
    var takesFocus = false

    override var acceptsFirstResponder: Bool { isEnabled }
    override var canBecomeKeyView: Bool { isEnabled && !isHiddenOrHasHiddenAncestor }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        guard takesFocus, window != nil else { return }
        DispatchQueue.main.async { [weak self] in _ = self?.window?.makeFirstResponder(self) }
    }

    override func keyDown(with event: NSEvent) {
        if event.keyCode == 49 { performClick(nil); return } // Space opens the menu
        if !moveFocus(for: event) { super.keyDown(with: event) }
    }
}

extension NSView {
    /// Moves the keyboard for Tab and Shift+Tab. Returns false for any other key.
    func moveFocus(for event: NSEvent) -> Bool {
        guard event.keyCode == 48 else { return false }
        if event.modifierFlags.contains(.shift) { window?.selectPreviousKeyView(self) } else { window?.selectNextKeyView(self) }
        return true
    }
}

// MARK: - Scrolling

/// A scroll view in which Tab reaches every control, and which follows the keyboard.
///
/// Tab in SwiftUI's own scroll view skips what is not on screen, and can go round in circles there.
/// Here the page has its full height inside an AppKit scroll view, so all of it counts as on screen.
/// Its controls need `followsFocus()`.
struct FocusScrollView<Content: View>: View {
    @Environment(\.self) private var environment
    @ViewBuilder var content: Content

    var body: some View {
        FullHeightPage(content: content.environment(\.self, environment))
    }
}

private struct FullHeightPage<Content: View>: NSViewRepresentable {
    let content: Content

    func makeNSView(context: Context) -> NSScrollView {
        let scroll = NSScrollView()
        scroll.contentView = TopClipView()
        scroll.drawsBackground = false
        scroll.hasVerticalScroller = true
        scroll.verticalScroller?.refusesFirstResponder = true // Tab goes past the scroll bar
        let page = NSHostingView(rootView: content)
        page.translatesAutoresizingMaskIntoConstraints = false
        scroll.documentView = page
        NSLayoutConstraint.activate([
            page.topAnchor.constraint(equalTo: scroll.contentView.topAnchor),
            page.leadingAnchor.constraint(equalTo: scroll.contentView.leadingAnchor),
            page.widthAnchor.constraint(equalTo: scroll.contentView.widthAnchor),
        ])
        return scroll
    }

    func updateNSView(_ scroll: NSScrollView, context: Context) {
        (scroll.documentView as? NSHostingView<Content>)?.rootView = content
    }
}

/// Puts a page shorter than the window at the top instead of the bottom.
private final class TopClipView: NSClipView {
    override var isFlipped: Bool { true }
}

private struct FollowsFocus: ViewModifier {
    @FocusState private var isFocused: Bool

    func body(content: Content) -> some View {
        content.focused($isFocused).background(ScrollTarget(isFocused: isFocused))
    }
}

/// Brings its place on the page into view, with some room around it, when it gets the keyboard.
private struct ScrollTarget: NSViewRepresentable {
    let isFocused: Bool

    func makeNSView(context: Context) -> TargetView { TargetView() }

    func updateNSView(_ view: TargetView, context: Context) {
        guard isFocused != view.isFocused else { return }
        view.isFocused = isFocused
        guard isFocused else { return }
        DispatchQueue.main.async { view.scrollToVisible(view.bounds.insetBy(dx: 0, dy: -60)) }
    }

    final class TargetView: NSView {
        var isFocused = false
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
    }
}

extension View {
    func followsFocus() -> some View { modifier(FollowsFocus()) }
}

// MARK: - Slider

/// A slider that Tab always reaches. The arrow keys move it by a twentieth of its range.
struct KeySlider: NSViewRepresentable {
    let label: String
    @Binding var value: Float
    let range: ClosedRange<Float>

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeNSView(context: Context) -> KeySliderView {
        let slider = KeySliderView(value: Double(value), minValue: Double(range.lowerBound), maxValue: Double(range.upperBound),
                                   target: context.coordinator, action: #selector(Coordinator.moved(_:)))
        slider.setAccessibilityLabel(label)
        return slider
    }

    func updateNSView(_ slider: KeySliderView, context: Context) {
        context.coordinator.parent = self
        if slider.floatValue != value { slider.floatValue = value }
        slider.isEnabled = context.environment.isEnabled
    }

    final class Coordinator: NSObject {
        var parent: KeySlider
        init(_ parent: KeySlider) { self.parent = parent }
        @objc func moved(_ sender: NSSlider) { parent.value = sender.floatValue }
    }
}

final class KeySliderView: NSSlider {
    override var acceptsFirstResponder: Bool { isEnabled }
    override var canBecomeKeyView: Bool { isEnabled && !isHiddenOrHasHiddenAncestor }

    override func keyDown(with event: NSEvent) {
        switch event.keyCode {
        case 123, 125: step(-1) // Left, Down
        case 124, 126: step(1)  // Right, Up
        default: if !moveFocus(for: event) { super.keyDown(with: event) }
        }
    }

    func step(_ direction: Double) {
        doubleValue = min(maxValue, max(minValue, doubleValue + direction * (maxValue - minValue) / 20))
        sendAction(action, to: target)
        NSAccessibility.post(element: self, notification: .valueChanged)
    }

    override func accessibilityPerformIncrement() -> Bool { step(1); return true }
    override func accessibilityPerformDecrement() -> Bool { step(-1); return true }
    override func accessibilityValueDescription() -> String? {
        "\(Int(((doubleValue - minValue) / (maxValue - minValue) * 100).rounded())) percent"
    }
}
