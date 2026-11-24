import SwiftUI
import TaskeniKit

extension View {
    /// The toolbar every tab's first page shares: Keni AI and New Task together, then your
    /// account (Settings). Quick add zooms out of New Task; `section` keeps each tab's source
    /// apart (every tab's root page is alive at once).
    ///
    /// `newBoard` (Boards): + becomes a menu of New Task and New Board; a tap still opens Quick add.
    func rootToolbar(_ section: AppSection, newBoard: (() -> Void)? = nil) -> some View {
        modifier(RootToolbar(section: section, newBoard: newBoard))
    }
}

private struct RootToolbar: ViewModifier {
    let section: AppSection
    let newBoard: (() -> Void)?
    @Environment(\.sheetZoom) private var zoom
    @Environment(\.horizontalSizeClass) private var hSize

    func body(content: Content) -> some View {
        let state = AppState.shared
        let source = QuickAddSource.root(section)
        content.toolbar {
            // Two items side by side share one glass group; New Task is its own item so the sheet
            // zooms out of it alone.
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    state.router.showAssistant = true
                } label: {
                    Label("Ask Keni AI", lucide: "keni-ai")
                }
                .accessibilityIdentifier("toolbar.keni")
            }
            ToolbarItem(placement: .topBarTrailing) {
                if let newBoard {
                    Menu {
                        Button { state.router.openQuickAdd(from: source) } label: { Label("New Task", lucide: "plus") }
                        Button(action: newBoard) { Label("New Board", lucide: "columns-3") }
                            .accessibilityIdentifier("boards.new")
                    } label: {
                        Label("New Task", lucide: "plus")
                    } primaryAction: {
                        state.router.openQuickAdd(from: source)
                    }
                    .accessibilityHint("Adds a task. Touch and hold for a new board.")
                    .accessibilityIdentifier("toolbar.addTask")
                } else {
                    Button {
                        state.router.openQuickAdd(from: source)
                    } label: {
                        Label("New Task", lucide: "plus")
                    }
                    .accessibilityIdentifier("toolbar.addTask")
                }
            }
            .zoomSource(source, in: zoom)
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
            Avatar(name: me?.name ?? account.me?.name ?? "Me", color: me?.color ?? account.me?.color, image: me?.avatar ?? account.me?.avatar, size: 34, scalesWithText: false)
        }
        .buttonStyle(.plain)
        .frame(minWidth: 44, minHeight: 44)
        .accessibilityLabel("Account and Settings")
        .accessibilityIdentifier("toolbar.account")
    }
}

/// Quick add's zoom sources: one per tab's root page and one per board, so no two live toolbar
/// items share an id.
enum QuickAddSource {
    static func root(_ section: AppSection) -> String { "quickAdd.\(section)" }
    static func board(_ id: String) -> String { "quickAdd.board.\(id)" }
}

extension ToolbarContent {
    /// The toolbar item a sheet zooms out of (`navigationTransition(.zoom)`), when there's a
    /// namespace to zoom in (the main window's).
    @ToolbarContentBuilder
    func zoomSource(_ id: String, in namespace: Namespace.ID?) -> some ToolbarContent {
        if let namespace {
            matchedTransitionSource(id: id, in: namespace)
        } else {
            self
        }
    }
}

/// A sheet zooms out of `source` when it has one; otherwise it presents as a plain sheet.
struct SheetZoom: ViewModifier {
    let source: String?
    let namespace: Namespace.ID
    func body(content: Content) -> some View {
        if let source {
            content.navigationTransition(.zoom(sourceID: source, in: namespace))
        } else {
            content
        }
    }
}
