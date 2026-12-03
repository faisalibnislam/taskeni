import SwiftUI

/// The signed-in app. Under 600 pt wide (iPhone, narrow iPad windows): the web's compact layout,
/// a floating top bar and bottom bar around one stack of screens. Wider: the web's sidebar layout
/// (SidebarShell). The same size classes as src/shared/layout.ts.
struct AppShell: View {
    let model: AppModel
    let engine: Engine
    @State private var router = Router()
    @State private var toasts = Toasts()

    var body: some View {
        GeometryReader { geo in
            Group {
                let _ = DispatchQueue.main.async { router.keniDocks = geo.size.width >= 1100 }
                if geo.size.width < TKSize.compactMax {
                    PhoneShell(engine: engine, router: router)
                } else {
                    SidebarShell(model: model, engine: engine, router: router, width: geo.size.width)
                }
            }
            .environment(\.pageWidth, geo.size.width)
        }
        .background(TK.surfacePage.ignoresSafeArea())
        .overlay(alignment: .bottom) { ToastStack(toasts: toasts).padding(.bottom, 90) }
        .sheet(isPresented: $router.quickAddOpen) { QuickAddSheet() }
        .sheet(isPresented: Binding(get: { router.keniOpen && !router.keniDocks }, set: { router.keniOpen = $0 })) { KeniChat().presentationDetents([.large]) }
        .sheet(isPresented: $router.moreOpen) { MoreSheet(engine: engine, router: router).presentationDetents([.medium]) }
        // Last, so the sheets above (and every screen) see them.
        .environment(router)
        .environment(toasts)
        .environment(engine)
        .environment(model)
        .tint(TK.textPrimary)
        .preferredColorScheme(engine.state.prefs.str("theme") == "dark" ? .dark : engine.state.prefs.str("theme") == "light" ? .light : nil)
    }
}

/// The phone layout: screens stack (native back swipe) under the floating top bar; the bottom bar
/// floats 18 pt above the home indicator.
struct PhoneShell: View {
    let engine: Engine
    @Bindable var router: Router

    var body: some View {
        NavigationStack(path: $router.stack) {
            ScreenView(route: router.root)
                .navigationDestination(for: Route.self) { ScreenView(route: $0) }
        }
        .overlay(alignment: .top) {
            // The status bar area stays the page colour, fading out behind the floating bar.
            LinearGradient(colors: [TK.surfacePage, TK.surfacePage.opacity(0)], startPoint: .top, endPoint: .bottom)
                .frame(height: 44)
                .ignoresSafeArea(edges: .top)
                .allowsHitTesting(false)
        }
        .overlay(alignment: .top) {
            TopBar(engine: engine, router: router, compact: true, showBack: !router.stack.isEmpty)
                .padding(.horizontal, 16)
                .padding(.top, 12)
        }
        .overlay(alignment: .bottom) {
            MobileNav(router: router, unread: engine.state.notifications.contains { !$0.bool("read") && !$0.bool("archived") })
                .padding(.bottom, 18)
        }
    }
}

extension EnvironmentValues {
    /// The window's width: screens pick the web's layout for it (16/24/32 pt gutters and so on).
    @Entry var pageWidth: CGFloat = 390
}

/// A screen of the app for a route.
struct ScreenView: View {
    let route: Route

    var body: some View {
        content
            .toolbar(.hidden, for: .navigationBar)
            .background(TK.surfacePage.ignoresSafeArea())
    }

    @ViewBuilder private var content: some View {
        switch route {
        case .home: HomeScreen()
        case .my: MyTasksScreen()
        case .inbox: InboxScreen()
        case .boards: BoardsScreen()
        case .board(let id, let view): BoardScreen(boardId: id, initialView: view)
        case .task(let id): TaskScreen(taskId: id)
        case .search: SearchScreen()
        case .members: MembersScreen()
        case .activity: ActivitiesScreen()
        case .settings(let tab): SettingsScreen(tab: tab)
        case .reports: ReportsScreen()
        case .team, .person: TeamScreen()
        }
    }
}

/// The page frame every screen uses: the web's `.tkpage` padding (92 top under the bar on phones,
/// the gutter at the sides, 120 at the bottom for the floating bar), scrolling.
struct Page<Content: View>: View {
    @Environment(\.pageWidth) private var width
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) { content }
                .padding(.horizontal, TKSpace.pagePadX(width: width))
                .padding(.top, 92)
                .padding(.bottom, 120)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
    }
}

struct PlaceholderScreen: View {
    let title: String
    var body: some View {
        Page { Text(title).tkFont(.titleLg).foregroundStyle(TK.textPrimary) }
    }
}

/// The phone's More menu (controller.jsx onMobileNav 'more').
struct MoreSheet: View {
    let engine: Engine
    let router: Router
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let role = T.roleOf(engine.state, engine.state.userId)
        VStack(alignment: .leading, spacing: 16) {
            Text("More").tkFont(.h4).foregroundStyle(TK.textPrimary)
            VStack(spacing: 8) {
                item("Members") { router.go(.members) }
                item("Settings") { router.go(.settings("menu")) }
                item("Reports") { router.go(.reports) }
                if role == "owner" || role == "admin" { item("Team monitoring") { router.go(.team(nil)) } }
                TKButton("Search", variant: .primary, size: .lg, fullWidth: true) { dismiss(); router.go(.search) }
            }
        }
        .padding(24)
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .background(TK.surfaceDefault)
    }

    private func item(_ label: String, _ go: @escaping () -> Void) -> some View {
        TKButton(label, variant: .secondary, size: .lg, fullWidth: true) { dismiss(); go() }
    }
}

/// The toast stack (src/ds/overlays/Toast.jsx): 340 wide cards, 12 apart.
struct ToastStack: View {
    let toasts: Toasts

    var body: some View {
        VStack(spacing: 12) {
            ForEach(toasts.items) { t in
                HStack(alignment: .top, spacing: 12) {
                    TKIcon(icon(t.tone), size: 17).foregroundStyle(color(t.tone))
                    VStack(alignment: .leading, spacing: 2) {
                        Text(t.title).font(.custom("Geist-Medium", size: 13, relativeTo: .subheadline)).foregroundStyle(TK.textPrimary)
                        if let d = t.description { Text(d).tkFont(.meta).foregroundStyle(TK.textSecondary) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    if let label = t.actionLabel, let action = t.action {
                        TKButton(label, variant: .subtle, size: .sm) { action(); toasts.dismiss(t.id) }
                    }
                    TKIconButton("x", label: "Dismiss", size: .sm) { toasts.dismiss(t.id) }
                }
                .padding(.vertical, 12).padding(.leading, 16).padding(.trailing, 12)
                .frame(maxWidth: 340)
                .background(TK.surfaceDefault, in: .rect(cornerRadius: 6))
                .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(TK.borderSubtle, lineWidth: 1))
                .tkShadow(.popover)
                .transition(.move(edge: .bottom).combined(with: .opacity))
                .accessibilityElement(children: .combine)
            }
        }
        .padding(.horizontal, 16)
        .animation(TKMotion.normal, value: toasts.items)
    }

    private func icon(_ tone: Toast.Tone) -> String {
        switch tone { case .success: "circle-check"; case .warning, .error: "triangle-alert"; case .info: "info" }
    }

    private func color(_ tone: Toast.Tone) -> Color {
        switch tone { case .success: TK.textSuccess; case .warning: TK.textWarning; case .error: TK.textDanger; case .info: TK.textInfo }
    }
}
