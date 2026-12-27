import SwiftUI
import AppKit

@main
struct OralisApp: App {
    @NSApplicationDelegateAdaptor(OralisAppDelegate.self) var appDelegate
    @StateObject private var appState = AppState()

    init() { KeyboardNavigation.turnOn() }

    var body: some Scene {
        WindowGroup {
            if appState.showOnboarding {
                OnboardingView()
                    .environmentObject(appState)
                    .frame(minWidth: 540, minHeight: 480)
            } else {
                ContentView()
                    .environmentObject(appState)
                    .frame(minWidth: 900, minHeight: 600)
                    .onAppear {
                        if appState.accounts.isEmpty {
                            appState.showAccountSetup = true
                        }
                        // Boot menu bar on first appearance
                        appDelegate.menuBar.refreshPanel(appState: appState)
                    }
            }
        }
        .windowStyle(.titleBar)
        .windowToolbarStyle(.unified)
        .windowResizability(.contentMinSize)
        .commands {
            OralisCommands(appState: appState)
        }
        // Keep menu bar booted after account changes
        .onChange(of: appState.accounts.count) { _, _ in
            appDelegate.menuBar.refreshPanel(appState: appState)
        }
    }
}

// MARK: - App Delegate

@MainActor
final class OralisAppDelegate: NSObject, NSApplicationDelegate {
    let menuBar = MenuBarController()

    func applicationDidFinishLaunching(_ notification: Notification) {
        // Customize the app-level About panel title
        NSApplication.shared.applicationIconImage = NSImage(systemSymbolName: "waveform.circle.fill",
                                                             accessibilityDescription: "Oralis")
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        if !flag {
            NSApp.windows.first(where: { !($0 is FloatingPanel) })?.makeKeyAndOrderFront(nil)
        }
        return true
    }

    // Keep the app running even with no windows (menu bar app pattern)
    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }
}

/// macOS leaves buttons, menus, switches, sliders and date fields out of the Tab order until
/// "Keyboard navigation" is switched on in System Settings. This turns it on inside this app
/// only, for as long as it runs. Nothing is saved.
enum KeyboardNavigation {
    static func turnOn(_ defaults: UserDefaults = .standard) {
        var arguments = defaults.volatileDomain(forName: UserDefaults.argumentDomain)
        arguments["AppleKeyboardUIMode"] = 2
        defaults.setVolatileDomain(arguments, forName: UserDefaults.argumentDomain)
    }
}
