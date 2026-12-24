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
        Group {
            switch engine.phase {
            case .loading: LoadingShell(engine: engine)
            case .secondStep(let email): SecondStepView(engine: engine, model: model, email: email)
            case .ready, .signedOut:
                // Someone new finishes setting up their workspace first.
                if OnboardingFlow.isNeeded(engine) { OnboardingFlow(model: model, engine: engine) } else { shell }
            }
        }
        .background(TK.surfacePage.ignoresSafeArea())
        // Last, so the sheets (and every screen) see them.
        .environment(router)
        .environment(toasts)
        .environment(engine)
        .environment(model)
        .tint(TK.textPrimary)
        .preferredColorScheme(engine.state.prefs.str("theme") == "dark" ? .dark : engine.state.prefs.str("theme") == "light" ? .light : nil)
    }

    private var shell: some View {
        GeometryReader { geo in
            Group {
                if geo.size.width < TKSize.compactMax {
                    PhoneShell(engine: engine, router: router)
                } else {
                    SidebarShell(model: model, engine: engine, router: router, width: geo.size.width)
                }
            }
            .environment(\.pageWidth, geo.size.width)
            .onChange(of: geo.size.width >= TKSize.compactMax, initial: true) { _, wide in router.keniDocks = wide }
        }
        .overlay(alignment: .bottom) {
            VStack(spacing: 12) {
                ToastStack(toasts: toasts)
                ConnectionBanner(engine: engine)
            }
            .padding(.bottom, 96)
        }
        .overlay(alignment: .top) { AnnouncementBanner(engine: engine) }
        .sheet(isPresented: $router.quickAddOpen, onDismiss: { router.quickAddDraft = nil }) {
            QuickAddSheet(boardId: router.quickAddDraft?.boardId, listId: router.quickAddDraft?.listId, dueDate: router.quickAddDraft?.dueDate)
        }
        .sheet(isPresented: Binding(get: { router.keniOpen && !router.keniDocks }, set: { router.keniOpen = $0 })) { KeniChat().presentationDetents([.large]) }
        .sheet(isPresented: $router.moreOpen) { MoreSheet(engine: engine, router: router) }
        .sheet(isPresented: Binding(get: { model.confirmingSignOut }, set: { model.confirmingSignOut = $0 })) {
            TKDialog("Sign out with unsaved changes?", description: "Some of your changes haven’t reached Taskeni yet. If you sign out now, they’re lost.") { EmptyView() } footer: {
                TKButton("Stay signed in", fullWidth: true) { model.confirmingSignOut = false }
                TKButton("Sign out", variant: .destructive, fullWidth: true) { model.confirmingSignOut = false; Task { await model.signOut() } }
            }
        }
        .task { openStart() }
        .onChange(of: model.pending, initial: true) { _, pending in if let pending { open(pending) } }
        .onChange(of: model.notice, initial: true) { _, notice in
            guard let notice else { return }
            model.notice = nil
            toasts.push(Toast(tone: .success, title: notice))
        }
        .onChange(of: engine.rejected) { _, message in
            guard let message else { return }
            engine.rejected = nil
            toasts.push(Toast(tone: .error, title: "Couldn’t save your changes", description: message))
        }
        .onChange(of: AppModel.runningTimer(engine.state), initial: true) { _, timer in if !engine.isDemo { model.syncTimer(timer) } }
        .onChange(of: engine.unreadCount, initial: true) { _, n in if !engine.isDemo { Task { await AppModel.setBadge(n) } } }
        // Notifications are asked for once, when the person is in the app proper (not mid-onboarding).
        .task(id: engine.phase == .ready && engine.state.onboarding == .null && engine.state.workspace != nil) {
            guard !engine.isDemo, engine.phase == .ready, engine.state.onboarding == .null, engine.state.workspace != nil else { return }
            try? await Task.sleep(for: .seconds(1))
            if !Task.isCancelled { await model.askForNotificationsOnce() }
        }
        // Another workspace is open (or its edits have gone out): widgets, sharing and push follow.
        .task(id: "\(engine.state.currentWorkspaceId ?? "") \(engine.online) \(engine.pendingCount == 0)") { await model.followWorkspace() }
        // The widgets follow what's done in the app.
        .onChange(of: engine.pendingCount) { old, now in
            if old > 0 && now == 0 && !engine.isDemo { Task { await model.refreshWidgets() } }
        }
    }

    /// The page to open Taskeni on (Settings › Preferences), unless a link already chose one.
    private func openStart() {
        if let path = DemoData.openPath { router.open(path: path); return }
        guard model.pending == nil, router.stack.isEmpty, router.root == .home else { return }
        switch engine.state.prefs.str("startPage") {
        case "my": router.go(.my)
        case "inbox": router.go(.inbox)
        case "boards": router.go(.boards)
        default: break
        }
    }

    private func open(_ pending: AppModel.Pending) {
        model.pending = nil
        router.moreOpen = false
        router.keniOpen = false
        switch pending {
        case .path(let path):
            router.quickAddOpen = false
            router.open(path: path)
        case .task(let key):
            router.quickAddOpen = false
            if let t = engine.state.tasks[key] ?? engine.state.tasks.values.first(where: { $0.string("key").caseInsensitiveCompare(key) == .orderedSame }) {
                router.open(path: "/b/\(t.string("boardId"))/t/\(t.id)")
            } else {
                toasts.push(Toast(tone: .error, title: "Couldn’t open \(key)", description: "It may have been deleted, or it’s on a board you can’t open."))
            }
        case .newTask: router.quickAdd()
        case .share(let title, let description): router.quickAdd(QuickAddDraft(title: title, description: description))
        }
    }
}

/// While the first data arrives: the shell's shapes (the web's loading screen), or what went wrong.
struct LoadingShell: View {
    let engine: Engine

    var body: some View {
        if let why = engine.startFailed {
            TKErrorState(title: "Can’t reach Taskeni", description: why, page: true, action: ("Try again", { Task { await engine.connect() } }))
                .frame(maxHeight: .infinity)
        } else {
            VStack(alignment: .leading, spacing: 20) {
                HStack(spacing: 8) {
                    TKSkeleton(width: 28, height: 28); TKSkeleton(width: 120, height: 14); Spacer()
                    TKSkeleton(width: 36, height: 36); TKSkeleton(width: 36, height: 36)
                }
                .padding(8).frame(minHeight: 54).tkCard()
                TKSkeleton(height: 320, radius: 8)
                TKSkeleton(height: 220, radius: 8)
                Spacer()
            }
            .padding(.horizontal, 16).padding(.top, 12)
            .accessibilityElement().accessibilityLabel(Text("Loading your workspace…"))
        }
    }
}

/// The session asks for the authenticator code again (a new device session on an account with
/// two-step verification).
struct SecondStepView: View {
    let engine: Engine
    let model: AppModel
    let email: String
    @State private var code = ""
    @State private var error = ""
    @State private var busy = false

    var body: some View {
        AuthCard(title: "Two-step verification", subtitle: "Enter the 6-digit code from your authenticator app. Lost your phone? Use one of your backup codes instead.") {
            VStack(alignment: .leading, spacing: 14) {
                if !error.isEmpty { TKErrorState(title: error) }
                TKInput("Verification or backup code", placeholder: "123 456", text: $code, kind: .codeOrBackup, onSubmit: verify)
                TKButton(busy ? "Checking…" : "Verify", variant: .primary, size: .lg, fullWidth: true, action: verify).disabled(busy || code.isEmpty)
                TKButton("Sign out", variant: .subtle, fullWidth: true) { Task { await model.signOut() } }
            }
        }
    }

    private func verify() {
        busy = true; error = ""
        Task {
            do { try await engine.mutation("account:verifySecondStep", ["code": .string(code.trimmingCharacters(in: .whitespaces))]) } catch {
                self.error = AuthFlow.message(for: error, step: .twofa)
            }
            busy = false
        }
    }
}

/// The notice while the live connection is down or edits wait (src/app-view/ConnectionBanner.jsx).
struct ConnectionBanner: View {
    let engine: Engine
    @State private var shown: String?

    static func text(down: Bool, fromSaved: Bool, waiting: Int) -> String? {
        let changes = waiting == 1 ? "1 change" : "\(waiting) changes"
        if fromSaved {
            return waiting > 0 ? "You’re offline, showing what’s saved on this device. \(changes) will sync when you’re back online."
                : "You’re offline, showing what’s saved on this device. Changes you make sync when you’re back online."
        }
        if down {
            return waiting > 0 ? "Reconnecting… \(changes) waiting to sync." : "Reconnecting… Changes you make now sync when you’re back online."
        }
        return waiting > 0 ? "Syncing \(changes)…" : nil
    }

    var body: some View {
        let offline = engine.fromSavedCopy && !engine.online
        let text = engine.isDemo ? nil : Self.text(down: !engine.online, fromSaved: offline, waiting: engine.pendingCount)
        Group {
            if let shown {
                HStack(spacing: 8) {
                    if offline { TKIcon("cloud-off", size: 14) } else { ProgressView().controlSize(.mini).tint(TK.textInverse) }
                    Text(shown).fixedSize(horizontal: false, vertical: true)
                }
                .tkFont(.bodySm).foregroundStyle(TK.textInverse)
                .padding(.horizontal, 16).padding(.vertical, 8)
                .background(TK.surfaceInverse, in: .rect(cornerRadius: 8))
                .tkShadow(.popover)
                .padding(.horizontal, 16)
                .transition(.opacity)
                .accessibilityElement(children: .combine)
            }
        }
        .animation(TKMotion.normal, value: shown)
        // Waits a moment, so brief blips and quick saves don't flash.
        .task(id: text) {
            if text != nil && shown == nil { try? await Task.sleep(for: .seconds(1.5)) }
            if !Task.isCancelled { shown = text }
        }
    }
}

/// The phone layout: screens stack (native back swipe) under the floating top bar; the bottom bar
/// floats 18 pt above the home indicator. A task fills the screen without the bars, as on the web.
struct PhoneShell: View {
    let engine: Engine
    @Bindable var router: Router

    var body: some View {
        let bars = !router.current.isTask
        NavigationStack(path: $router.stack) {
            ScreenView(route: router.root)
                .navigationDestination(for: Route.self) { ScreenView(route: $0) }
        }
        .overlay(alignment: .top) {
            if bars {
                // The status bar area stays the page colour, fading out behind the floating bar.
                LinearGradient(colors: [TK.surfacePage, TK.surfacePage.opacity(0)], startPoint: .top, endPoint: .bottom)
                    .frame(height: 44)
                    .ignoresSafeArea(edges: .top)
                    .allowsHitTesting(false)
            }
        }
        .overlay(alignment: .top) {
            if bars {
                TopBar(engine: engine, router: router, compact: true, showBack: !router.stack.isEmpty && !router.current.hasOwnBack)
                    .padding(.horizontal, 16)
                    .padding(.top, 12)
                    .transition(.opacity)
            }
        }
        .overlay(alignment: .bottom) {
            if bars {
                MobileNav(router: router, unread: engine.unreadCount > 0)
                    .padding(.bottom, 18)
                    .transition(.opacity)
            }
        }
        // The keyboard covers the bottom bar instead of pushing it up over the page.
        .modifier(KeyboardOverBars())
        .animation(TKMotion.fast, value: bars)
    }
}

/// Keeps overlays at the bottom of the screen while pages still make room for the keyboard.
private struct KeyboardOverBars: ViewModifier {
    func body(content: Content) -> some View { content.ignoresSafeArea(.keyboard, edges: .bottom) }
}

/// Hiding the navigation bar turns UIKit's back swipe off; this keeps it on every pushed screen.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool { viewControllers.count > 1 }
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
        case .team(let sub): TeamScreen(sub: sub)
        case .person(let id): PersonScreen(userId: id)
        }
    }
}

/// The page frame every screen uses: the web's `.tkpage` padding (92 top under the bar on phones,
/// the gutter at the sides, 120 at the bottom for the floating bar), scrolling.
struct Page<Content: View>: View {
    @Environment(\.pageWidth) private var width
    @Environment(Engine.self) private var engine
    @ViewBuilder let content: Content

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 0) {
                VerifyEmailNotice(engine: engine)
                content
            }
                .padding(.horizontal, TKSpace.pagePadX(width: width))
                .padding(.top, 92)
                .padding(.bottom, 120)
                .frame(maxWidth: .infinity, alignment: .leading)
        }
        .scrollIndicators(.hidden)
        .scrollDismissesKeyboard(.interactively)
        .modifier(KeyboardSpace())
    }
}

/// Room at the end of a page for the keyboard (the shell's bars ignore it).
struct KeyboardSpace: ViewModifier {
    @State private var height: CGFloat = 0

    func body(content: Content) -> some View {
        content
            .safeAreaInset(edge: .bottom, spacing: 0) { Color.clear.frame(height: height) }
            .onReceive(NotificationCenter.default.publisher(for: UIResponder.keyboardWillChangeFrameNotification)) { note in
                guard let end = note.userInfo?[UIResponder.keyboardFrameEndUserInfoKey] as? CGRect else { return }
                let screen = (note.object as? UIScreen)?.bounds.height ?? end.maxY
                withAnimation(.easeOut(duration: 0.25)) { height = max(0, screen - end.minY - 34) }
            }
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
        TKDialog("More") {
            VStack(spacing: 8) {
                item("Members") { router.go(.members) }
                item("Settings") { router.go(.settings("menu")) }
                item("Reports") { router.go(.reports) }
                if role == "owner" || role == "admin" { item("Team monitoring") { router.go(.team(nil)) } }
                TKButton("Search", variant: .primary, size: .lg, fullWidth: true) { dismiss(); router.go(.search) }
            }
        }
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
                        Text(t.title).tkFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary).fixedSize(horizontal: false, vertical: true)
                        if let d = t.description { Text(d).tkFont(.meta).foregroundStyle(TK.textSecondary).fixedSize(horizontal: false, vertical: true) }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .accessibilityElement(children: .combine)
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
                // The words, Undo and Dismiss each on their own.
                .accessibilityElement(children: .contain)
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
