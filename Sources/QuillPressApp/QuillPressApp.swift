import AppKit
import QuillPressCore
import SwiftUI

final class QuillPressAppDelegate: NSObject, NSApplicationDelegate {
    weak var studio: AppState?

    func applicationShouldTerminate(_ sender: NSApplication) -> NSApplication.TerminateReply {
        guard let studio, studio.blocked == nil else { return .terminateNow }
        studio.saveStateImmediately()
        guard studio.saveFailed || studio.isBusy else { return .terminateNow }
        let alert = NSAlert()
        alert.messageText = studio.saveFailed ? "Unsaved changes" : "A request is still running"
        alert.informativeText = studio.saveFailed ? studio.saveLabel : "Quitting now may leave a WordPress upload unconfirmed."
        alert.addButton(withTitle:"Keep Working")
        alert.addButton(withTitle:"Quit Anyway")
        return alert.runModal() == .alertSecondButtonReturn ? .terminateNow : .terminateCancel
    }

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
        Window("QuillPress", id: "studio") {
            MainStudioView(state: state)
                .frame(minWidth: 960, minHeight: 660)
                .onOpenURL { url in
                    _ = NativeURLCallbackBroker.shared.handleIncomingURL(url)
                }
                .onReceive(NotificationCenter.default.publisher(for: NSApplication.willTerminateNotification)) { _ in
                    state.saveStateImmediately()
                }
                .onAppear {
                    appDelegate.studio = state
                    state.scheduleAutomaticUpdateCheck()
                }
        }
        .windowStyle(.hiddenTitleBar)
        .defaultSize(width: 1320, height: 840)
        .commands {
            TextEditingCommands()
            LibraryCommands(state: state)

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
