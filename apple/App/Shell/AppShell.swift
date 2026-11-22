import SwiftUI
import TaskeniKit

/// The app's one shell on iPhone and iPad (iOS 26): a system `TabView` with a navigation stack per
/// tab, so the tab bar and navigation bars are the system's and draw in Liquid Glass.
///
/// A bottom tab bar on both devices: Home, My tasks, Boards, Inbox and Search. Boards open inside
/// Boards; workspace pages (Settings, Team, Activity, Reports, Members) are pushed inside the current
/// tab from the account menu. Keni AI is an inspector beside the page on iPad, a sheet on iPhone.
///
/// iPadOS draws a regular-width tab bar at the top and has no bottom placement, so the TabView is
/// given the compact width class (its iPhone layout, at the bottom) and each tab's pages get the
/// real one back, keeping their iPad layouts.
struct AppShell: View {
    @Bindable var state: AppState
    @Environment(\.horizontalSizeClass) private var hSize
    /// Tasks grow out of the card or row that opened them.
    @Namespace private var zoom
    /// Quick add and Keni AI grow out of their toolbar buttons (set by MainShell, which presents Quick add).
    @Environment(\.tkSheetZoom) private var sheetZoom

    private var regular: Bool { hSize == .regular }

    private var selection: Binding<AppSection> {
        Binding(get: { state.router.section }, set: { new in
            guard new != state.router.section else { return }
            TKSwipeState.shared.closeAll()
            state.router.go(new)
            // A tab stays alive once opened, so the Inbox refreshes when it's opened again.
            if new == .inbox { Task { await state.refreshInbox() } }
        })
    }

    var body: some View {
        @Bindable var router = state.router
        TabView(selection: selection) {
            Tab("Home", systemImage: "house", value: AppSection.home) {
                stack($router.homePath, tab: "home") { WebHomeView(state: state) }
            }
            .accessibilityIdentifier("tab.home")
            Tab("My tasks", systemImage: "checkmark.circle", value: AppSection.myTasks) {
                stack($router.myTasksPath, tab: "myTasks") { MyTasksView(state: state) }
            }
            .accessibilityIdentifier("tab.myTasks")
            Tab("Boards", systemImage: "rectangle.split.3x1", value: AppSection.boards) {
                stack($router.boardsPath, tab: "boards") { BoardsView(state: state) }
            }
            .accessibilityIdentifier("tab.boards")
            Tab("Inbox", systemImage: "tray", value: AppSection.inbox) {
                stack($router.inboxPath, tab: "inbox") { InboxView(state: state) }
            }
            .badge(state.unread)
            .accessibilityIdentifier("tab.inbox")
            // Search goes last: iOS sets a search-role tab apart (and turns it into the search field)
            // only when it's the TabView's last tab.
            Tab(value: AppSection.search, role: .search) {
                stack($router.searchPath, tab: "search") { SearchView(state: state) }
            }
        }
        .tabViewStyle(.tabBarOnly)
        .tabBarMinimizeBehavior(.onScrollDown)
        // The bottom tab bar on iPad too (see above). Applied to the TabView only: the inspector and
        // sheets below still see the real width class.
        .environment(\.horizontalSizeClass, .compact)
        // Keni AI: an inspector beside the page on iPad, a sheet on iPhone. Only the app opens the
        // inspector: iPadOS has presented it by itself at launch and written `true` back. (Inside
        // each tab's NavigationStack it crashed every push on iPhone.)
        .inspector(isPresented: Binding(get: { regular && router.showAssistant }, set: { if !$0 { router.showAssistant = false } })) {
            keni.inspectorColumnWidth(min: 340, ideal: 400, max: 480)
        }
        .sheet(isPresented: Binding(get: { !regular && router.showAssistant }, set: { router.showAssistant = $0 }),
               onDismiss: { if router.sheetSource?.hasPrefix("keni.") == true { router.sheetSource = nil } }) {
            keni.presentationCornerRadius(TK.R.dialog)
                .tkSheetZoomDestination(router.sheetSource?.hasPrefix("keni.") == true ? router.sheetSource : nil, in: sheetZoom)
        }
        .onChange(of: router.showAssistant) { _, on in
            if !on { router.assistantQuestion = nil }
            // The inspector on iPad doesn't zoom; forget the source once it closes.
            if !on, regular, router.sheetSource?.hasPrefix("keni.") == true { router.sheetSource = nil }
        }
        // Settings and Search used to be sheets; asking for them now opens the page or the tab.
        .onChange(of: router.showSettings, initial: true) { _, on in if on { router.go(.settings) } }
        .onChange(of: router.showSearch, initial: true) { _, on in if on { router.go(.search) } }
        // A swiped-open row closes when a page opens or closes.
        .onChange(of: router.currentPath.count) { TKSwipeState.shared.closeAll() }
    }

    private func stack<V: View>(_ path: Binding<[Route]>?, tab: String, @ViewBuilder root: () -> V) -> some View {
        Group {
            if let path {
                NavigationStack(path: path) { destinations(root()) }
            } else {
                NavigationStack { destinations(root()) }
            }
        }
        .environment(\.tkZoom, zoom)
        .environment(\.tkTab, tab)
        // The pages keep the real width class (the TabView itself is told it's compact).
        .environment(\.horizontalSizeClass, hSize)
    }

    private func destinations<V: View>(_ root: V) -> some View {
        root.navigationDestination(for: Route.self) { route in RouteView(route: route, state: state) }
    }

    private var keni: some View {
        NavigationStack {
            AssistantView(isSheet: true, close: { state.router.showAssistant = false }, question: state.router.assistantQuestion)
        }
    }
}
