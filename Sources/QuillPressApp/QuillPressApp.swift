import AppKit
import QuillPressCore
import SwiftUI

final class QuillPressAppDelegate: NSObject, NSApplicationDelegate {
    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            _ = NativeURLCallbackBroker.shared.handleIncomingURL(url)
        }
    }
}

/// Pure MIT Open-Source Community Edition Entrypoint (zero dependency on QuillPressPro)
@main
struct QuillPressCommunityApp: App {
    @NSApplicationDelegateAdaptor(QuillPressAppDelegate.self) var appDelegate
    @State private var state = AppState()

    var body: some Scene {
        WindowGroup("QuillPress") {
            MainStudioView(state: state)
                .frame(minWidth: 1080, minHeight: 700)
                .onOpenURL { url in
                    _ = NativeURLCallbackBroker.shared.handleIncomingURL(url)
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    state.saveStateImmediately()
                }
                .onAppear {
                    state.scheduleAutomaticUpdateCheck()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1320, height: 840)
        .commands {
            TextEditingCommands()

            CommandGroup(after: .appInfo) {
                Button("Check for Updates…") {
                    Task { await state.checkForUpdates(silent: false) }
                }
            }

            CommandGroup(replacing: .newItem) {
                Button("New Story") { state.createNewStory() }
                    .keyboardShortcut("n", modifiers: .command)
                Button("Draft with AI…") { state.showBriefGeneratorSheet = true }
                    .keyboardShortcut("g", modifiers: .command)
                Divider()
                Button("Connect WordPress Blog…") { state.showAddBlogSheet = true }
            }

            CommandMenu("Studio") {
                Button("Command Palette") { state.showCommandPalette.toggle() }
                    .keyboardShortcut("k", modifiers: .command)
                Button(state.isFocusMode ? "Exit Focus Mode" : "Focus Mode") {
                    withAnimation(.spring(response: 0.3, dampingFraction: 0.85)) {
                        state.isFocusMode.toggle()
                    }
                }
                .keyboardShortcut("\\", modifiers: .command)
                Divider()
                Button("Publish Pre-Flight…") {
                    if state.selectedDraftIndex != nil { state.showPublishSheet = true }
                }
                .keyboardShortcut("p", modifiers: [.command, .shift])
                Button("Sync Active Blog") {
                    Task { await state.syncWordPress() }
                }
                .keyboardShortcut("r", modifiers: .command)
            }
        }

        Settings {
            SettingsView(state: state)
        }
    }
}
