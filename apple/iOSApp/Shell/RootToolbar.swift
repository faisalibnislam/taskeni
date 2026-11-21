import SwiftUI
import TaskeniKit

extension View {
    /// The toolbar every tab's first page shares: Keni AI and New Task together, then your
    /// account (Settings). Quick add zooms out of its button.
    func rootToolbar() -> some View { modifier(RootToolbar()) }
}

private struct RootToolbar: ViewModifier {
    @Environment(\.sheetZoom) private var zoom
    @Environment(\.horizontalSizeClass) private var hSize

    func body(content: Content) -> some View {
        let state = AppState.shared
        content.toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    state.router.showAssistant = true
                } label: {
                    Label("Ask Keni AI", lucide: "keni-ai")
                }
                .accessibilityIdentifier("toolbar.keni")
                Button {
                    state.router.sheetSource = "quickAdd"
                    state.router.showQuickAdd = true
                } label: {
                    Label("New Task", lucide: "plus")
                }
                .accessibilityIdentifier("toolbar.addTask")
                .modifier(ZoomSource(id: "quickAdd", namespace: zoom))
            }
            // iPhone: your account beside them. iPad: in the sidebar's header (MainView), so the
            // top tab bar of a narrow window leaves Keni and New Task in view.
            if hSize != .regular {
                ToolbarSpacer(.fixed, placement: .topBarTrailing)
                ToolbarItem(placement: .topBarTrailing) {
                    AccountButton()
                }
                .sharedBackgroundVisibility(.hidden)
            }
        }
    }
}

/// Your photo (or initials): opens Settings.
struct AccountButton: View {
    var body: some View {
        let state = AppState.shared
        let account = AccountStore.shared
        let me = state.home?.me
        Button {
            state.router.openSettings()
        } label: {
            Avatar(name: me?.name ?? account.me?.name ?? "Me", color: me?.color ?? account.me?.color, image: me?.avatar ?? account.me?.avatar, size: 34)
        }
        .buttonStyle(.plain)
        .frame(minWidth: 44, minHeight: 44)
        .accessibilityLabel("Account and Settings")
        .accessibilityIdentifier("toolbar.account")
    }
}

/// A zoom transition source when there's a namespace to zoom in.
struct ZoomSource: ViewModifier {
    let id: String
    let namespace: Namespace.ID?
    func body(content: Content) -> some View {
        if let namespace {
            content.matchedTransitionSource(id: id, in: namespace)
        } else {
            content
        }
    }
}
