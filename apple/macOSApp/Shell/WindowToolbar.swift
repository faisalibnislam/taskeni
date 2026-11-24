import SwiftUI
import TaskeniKit

/// The window's toolbar (the system's Liquid Glass): New Task, Keni AI and the task panel. Pages
/// add their own items (a board's view switcher and filters) with `.toolbar` on the page.
struct WindowToolbar: ToolbarContent {
    @Bindable var router: Router

    var body: some ToolbarContent {
        ToolbarItemGroup(placement: .primaryAction) {
            Button {
                router.openQuickAdd()
            } label: {
                Label("New Task", lucide: "plus")
            }
            .help("New Task (⌘N)")
            .accessibilityIdentifier("toolbar.newTask")

            Button {
                router.toggleAssistant()
            } label: {
                Label {
                    Text("Keni AI")
                } icon: {
                    Image(lucide: "keni-ai")
                }
            }
            .help("Keni AI (⌘J)")
            .accessibilityIdentifier("toolbar.keni")
        }

        ToolbarItem(placement: .primaryAction) {
            Button {
                router.showInspector.toggle()
                if !router.showInspector { router.showAssistant = false }
            } label: {
                Label(router.showInspector ? "Hide Task Panel" : "Show Task Panel", lucide: "panel-right")
            }
            .help("Task Panel (⌃⌘I)")
            .accessibilityIdentifier("toolbar.inspector")
        }

        // A gap before the page's own items (a board's filters, the Inbox's card actions), so the
        // window's actions and the page's read as separate groups.
        ToolbarSpacer(.fixed, placement: .primaryAction)
    }
}
