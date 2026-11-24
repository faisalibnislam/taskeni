import SwiftUI
import TaskeniKit

/// The native Mac app (docs/MAC_NATIVE.md): main windows with native tabs, the Settings window,
/// and (from the AppKit delegate) the menu bar item, the floating quick-add bar, the global
/// shortcut, the Dock menu, notifications, links and Sparkle.
@main
struct TaskeniMacApp: App {
    @NSApplicationDelegateAdaptor(MacAppDelegate.self) private var delegate
    private let state = AppState.shared

    var body: some Scene {
        // The window that opens at launch (and New Window).
        WindowGroup("Taskeni", id: "main") {
            window(nil)
        }
        .defaultSize(width: 1280, height: 820)
        .windowResizability(.contentMinSize)
        .windowToolbarStyle(.unified)
        // Windows come back through WindowRestoration (SwiftUI's own skips them after Quit).
        .restorationBehavior(.disabled)
        .commands { TaskeniCommands() }

        // A window opened at a place: a board, a task, or a new tab (`openWindow(id: "place", value:)`).
        WindowGroup("Taskeni", id: "place", for: WindowPlace.self) { $place in
            window(place)
        }
        .defaultSize(width: 1280, height: 820)
        .windowResizability(.contentMinSize)
        .windowToolbarStyle(.unified)
        .restorationBehavior(.disabled)

        Settings {
            MacSettingsView()
                .tint(Palette.accent)
        }
    }
}

extension TaskeniMacApp {
    private func window(_ place: WindowPlace?) -> some View {
        MainWindow(place: place)
            // Sidebar 200 + Inbox 750, or sidebar 200 + page 440 + task panel 320: every size the
            // window can reach is one the layouts were designed for.
            .frame(minWidth: 960, minHeight: 600)
            .onOpenURL { delegate.handle($0) }
            // Handoff from another device (iPhone, iPad or another Mac): the task or page it had open.
            .onContinueUserActivity("app.taskeni.task.view") { delegate.continueActivity($0) }
            .onContinueUserActivity("app.taskeni.page.view") { delegate.continueActivity($0) }
            .onReceive(NotificationCenter.default.publisher(for: NSApplication.didBecomeActiveNotification)) { _ in
                guard state.isLinked else { return }
                Task {
                    await state.refreshAll(automatic: true)
                    await state.flushQueue()
                }
            }
            .modifier(OpenWindowBridge())
    }
}

/// Hands the scene's `openWindow` and `openSettings` to the AppKit delegate, so the Dock, the menu
/// bar panel, links and notifications can open a window when none is open, and Settings directly.
private struct OpenWindowBridge: ViewModifier {
    @Environment(\.openWindow) private var openWindow
    @Environment(\.openSettings) private var openSettings
    func body(content: Content) -> some View {
        content.onAppear {
            MacAppDelegate.shared?.openWindowAction = { place in openWindow(id: "place", value: place) }
            MacAppDelegate.shared?.openSettingsAction = { openSettings() }
        }
    }
}
