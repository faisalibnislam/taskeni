import SwiftUI
import UIKit
import TaskeniKit

// Page chrome on iPhone and iPad (iOS 26): pages sit on the sage ground under the system's
// navigation bar and toolbars, which draw in Liquid Glass. Each tab's first page gets the root
// toolbar (workspace, Add a task, Keni AI, account).

extension View {
    /// A page on the sage ground. The system navigation bar stays: its title, back button and back
    /// swipes are the system's.
    func tkPage() -> some View {
        self
            .background { TK.page.ignoresSafeArea() }
            .scrollContentBackground(.hidden)
    }
}

extension View {
    /// Closes a swiped-open row when this scroll view moves, as in iOS lists.
    func tkBarScroll() -> some View {
        onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { old, new in
            if abs(new - old) > 2 { TKSwipeState.shared.closeAll() }
        }
    }
}

/// The toolbar on a tab's first page: the workspace on the leading side; Add a task, Keni AI and
/// the account menu on the trailing side. Pushed pages keep only the back button and their own items.
private struct TKRootToolbar: ViewModifier {
    @Environment(Router.self) private var router
    @Environment(\.isPresented) private var pushed
    @Environment(\.tkSheetZoom) private var sheetZoom
    @Environment(\.tkTab) private var tab
    /// Only used if no shell set `tkSheetZoom` (previews): the sources then match nothing.
    @Namespace private var spareZoom
    @State private var picking = false

    func body(content: Content) -> some View {
        if pushed {
            content
        } else {
            // The workspace and account items read Home and the account themselves, so a Home refresh
            // redraws those two, not the whole toolbar and its zoom sources.
            content
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        RootWorkspaceButton { picking = true }
                    }
                    .sharedBackgroundVisibility(.hidden)
                    // Two items sharing one glass capsule (no spacer between them), each the source its
                    // sheet grows out of and shrinks back into.
                    let quickAdd = TKSheetZoom.id("quickAdd", tab: tab), keni = TKSheetZoom.id("keni", tab: tab)
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { router.sheetSource = quickAdd; router.showQuickAdd = true } label: { Image(systemName: "plus") }
                            .accessibilityLabel("Add a task")
                            .accessibilityIdentifier("topbar.addTask")
                    }
                    .matchedTransitionSource(id: quickAdd, in: sheetZoom ?? spareZoom)
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { router.sheetSource = keni; router.showAssistant = true } label: { KeniMark(size: 20) }
                            .accessibilityLabel("Ask Keni AI")
                            .accessibilityIdentifier("topbar.keni")
                    }
                    .matchedTransitionSource(id: keni, in: sheetZoom ?? spareZoom)
                    ToolbarSpacer(.fixed, placement: .topBarTrailing)
                    ToolbarItem(placement: .topBarTrailing) {
                        RootAccountMenu()
                    }
                    .sharedBackgroundVisibility(.hidden)
                }
                .workspacePicker(isPresented: $picking)
        }
    }
}

/// The root toolbar's workspace tile: opens the workspace picker.
private struct RootWorkspaceButton: View {
    let pick: () -> Void

    var body: some View {
        let state = AppState.shared
        let ws = state.home?.workspace.name ?? state.linkInfo?.workspaceName ?? "Taskeni"
        Button(action: pick) {
            WorkspaceTile(name: ws, avatar: state.home?.workspace.avatar ?? AccountStore.shared.workspacePicture, size: 30)
        }
        .accessibilityLabel("Workspace: \(ws)")
        .accessibilityHint("Switch workspace")
        .accessibilityIdentifier("topbar.workspace")
    }
}

/// The root toolbar's account avatar and its menu (Settings and the workspace pages).
private struct RootAccountMenu: View {
    @Environment(Router.self) private var router

    var body: some View {
        let state = AppState.shared
        let me = state.home?.me
        Menu {
            Button("Settings", systemImage: "gearshape") { router.go(.settings) }
            if AccountStore.shared.canManage {
                Button("Team monitoring", systemImage: "person.2") { router.go(.team) }
            }
            Button("Activities", systemImage: "bubble.left.and.bubble.right") { router.go(.activity) }
            Button("Reports", systemImage: "chart.bar") { router.go(.reports) }
            Button("Members", systemImage: "person.3") { router.go(.members) }
        } label: {
            Avatar(name: me?.name ?? state.linkInfo?.userName ?? "You", color: me?.color ?? "peach", image: me?.avatar, size: 32, square: true)
        }
        .accessibilityLabel("Account and settings")
        .accessibilityIdentifier("topbar.account")
    }
}

/// Your workspaces, the current one ticked; tapping another moves the app there.
struct WorkspacePicker: View {
    let done: () -> Void
    @Environment(Router.self) private var router
    @State private var working: String?
    @State private var failed: String?
    private var account: AccountStore { AccountStore.shared }

    var body: some View {
        let list = account.memberWorkspaces
        VStack(alignment: .leading, spacing: 0) {
            if list.isEmpty {
                TKSpinner().foregroundStyle(TK.ink3).frame(maxWidth: .infinity, minHeight: 80)
            } else if !list.contains(where: { $0.id == account.wsId }) {
                // The one you're in is always listed, even when the list hasn't caught up with it.
                let name = AppState.shared.home?.workspace.name ?? AppState.shared.linkInfo?.workspaceName ?? "This workspace"
                row(name: name, avatar: AppState.shared.home?.workspace.avatar ?? account.workspacePicture, people: nil, current: true, busy: false)
                    .accessibilityElement(children: .combine)
                    .accessibilityAddTraits(.isSelected)
            }
            ForEach(list) { ws in
                let current = ws.id == account.wsId
                Button {
                    guard !current, working == nil else { return }
                    working = ws.id
                    failed = nil
                    Task {
                        do {
                            try await account.switchWorkspace(to: ws.id, name: ws.name)
                            working = nil
                            done()
                            AppState.shared.toast = ToastMessage(text: "Now in \(ws.name)", icon: "arrow.left.arrow.right")
                        } catch {
                            working = nil
                            failed = "Couldn't switch. Try again."
                        }
                    }
                } label: {
                    row(name: ws.name, avatar: account.picture(of: ws), people: ws.memberIds?.count ?? 0, current: current, busy: working == ws.id)
                }
                .buttonStyle(TKRowPressStyle())
                .accessibilityAddTraits(current ? [.isButton, .isSelected] : .isButton)
            }
            if let failed {
                Text(failed).font(TK.Font.bodySm).foregroundStyle(TK.danger).padding(.horizontal, 12).padding(.top, 8)
            }
            Rectangle().fill(TK.borderSubtle).frame(height: 1).padding(.vertical, 8).padding(.horizontal, 12)
            TKMenuRow(icon: "settings", title: "Manage workspaces") {
                done()
                router.showSettings = true
            }
        }
        .padding(.horizontal, 8)
        .padding(.bottom, 16)
        .task { if account.memberWorkspaces.isEmpty { await account.load() } }
    }

    private func row(name: String, avatar: String?, people: Int?, current: Bool, busy: Bool) -> some View {
        HStack(spacing: 12) {
            WorkspaceTile(name: name, avatar: avatar, size: 32)
            VStack(alignment: .leading, spacing: 2) {
                Text(name).font(TK.Font.bodyMedium).foregroundStyle(TK.ink).lineLimit(1)
                if let people { Text("\(people) \(people == 1 ? "person" : "people")").font(TK.Font.meta).foregroundStyle(TK.ink3) }
            }
            Spacer(minLength: 8)
            if busy { TKSpinner().foregroundStyle(TK.ink3) } else if current { TKIcon("check", size: 16).foregroundStyle(TK.ink) }
        }
        .padding(.horizontal, 12)
        .frame(minHeight: 56)
        .contentShape(Rectangle())
    }
}

extension View {
    func workspacePicker(isPresented: Binding<Bool>) -> some View {
        tkSheet(isPresented: isPresented, title: "Workspaces") {
            WorkspacePicker { isPresented.wrappedValue = false }
        }
    }
}

extension View {
    /// A page's own bar (a board's view switcher, search and filter) pinned under the navigation
    /// bar. The content scrolls under it and fades out at its edge (iOS 26 scroll edge effect).
    func tkHeaderBar<Bar: View>(@ViewBuilder _ bar: () -> Bar) -> some View {
        safeAreaBar(edge: .top, spacing: 0, content: bar)
            .scrollEdgeEffectStyle(.hard, for: .top)
    }

    /// The root toolbar (workspace, Add a task, Keni AI, account) on a tab's first page.
    func tkRootToolbar() -> some View { modifier(TKRootToolbar()) }
}
