import SwiftUI
import UIKit
import TaskeniKit

// The web's frame on a phone: pages on the sage ground with their own title and back button (no
// system navigation bar), and the floating mobile nav (src/ds/navigation/MobileNav.jsx) at the bottom.

extension View {
    /// A custom page: the system navigation bar hidden, the sage page ground behind it.
    func tkPage() -> some View {
        self
            .toolbar(.hidden, for: .navigationBar)
            .background(TK.page.ignoresSafeArea())
            .scrollContentBackground(.hidden)
    }
}

/// The web's back button above a page title (DS.Button subtle with arrow-left).
struct TKBackButton: View {
    let title: String
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        TKButton(title, icon: "arrow-left", variant: .subtle, size: .sm) { dismiss() }
            .padding(.leading, -8)
            .accessibilityLabel("Back to \(title)")
    }
}

/// Swipe from the left edge to go back still works on pages that hide the navigation bar.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        viewControllers.count > 1
    }

    public func gestureRecognizer(_ g: UIGestureRecognizer, shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
        false
    }
}

/// One item of the floating nav.
struct TKNavItem: Identifiable {
    let id: AppSection
    let label: String
    let icon: String
    var badge = false
}

/// The phone's bottom bar: one white capsule holding the five tabs (the active one a dark circle),
/// then Keni AI and Add a task, so it reads as one piece. The page fades out above it (PhoneShell).
struct TKMobileNav: View {
    let items: [TKNavItem]
    let active: AppSection
    let select: (AppSection) -> Void
    /// Keni AI sits in the bar so it's a thumb away on every page.
    let keni: () -> Void
    let add: () -> Void
    @Namespace private var pill

    var body: some View { capsule }

    /// Tabs, Keni and New task in one capsule, one height, one shadow.
    private var capsule: some View {
        HStack(spacing: 2) {
            ForEach(items) { it in
                let on = it.id == active
                Button { select(it.id) } label: {
                    TKIcon(it.icon, size: 22)
                        .foregroundStyle(on ? TK.onAccent : TK.ink2)
                        .frame(width: 44, height: 44)
                        .background { if on { Circle().fill(TK.inverse).matchedGeometryEffect(id: "active", in: pill) } }
                        .overlay(alignment: .topTrailing) {
                            if it.badge { Circle().fill(on ? TK.onAccent : TK.highlight).frame(width: 7, height: 7).offset(x: -9, y: 9) }
                        }
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(it.label + (it.badge ? ", unread" : ""))
                .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
            }
            Rectangle().fill(TK.border).frame(width: 1, height: 28).padding(.horizontal, 4).accessibilityHidden(true)
            Button(action: keni) {
                TKIcon("keni-ai", size: 22).frame(width: 44, height: 44).background(TK.keniYellow, in: Circle())
            }
            .buttonStyle(TKPressStyle())
            .accessibilityLabel("Ask Keni AI")
            Button(action: add) {
                TKIcon("plus", size: 22, weight: 1.75).foregroundStyle(TK.onAccent).frame(width: 44, height: 44).background(TK.accent, in: Circle())
            }
            .buttonStyle(TKPressStyle())
            .accessibilityLabel("Add a task")
        }
        .padding(6)
        .overlay(Capsule().strokeBorder(TK.border))
        .tkShadow(.navFloat, fill: TK.surface, radius: 28)
        .animation(TK.Motion.normal, value: active)
    }
}

/// "More" on a phone: what the web's More dialog holds, as a sheet of rows.
struct TKMoreMenu: View {
    let open: (AppSection) -> Void
    @Environment(\.tkDismiss) private var dismiss

    var body: some View {
        let account = AccountStore.shared
        // Scrolls when the list is taller than the sheet (bigger text on smaller iPhones).
        ScrollView {
        VStack(alignment: .leading, spacing: 0) {
            VStack(spacing: 0) {
                if account.canManage {
                    TKMenuRow(icon: "users", title: "Team monitoring") { go(.team) }
                }
                TKMenuRow(icon: "message-square", title: "Activities") { go(.activity) }
                TKMenuRow(icon: "search", title: "Search") { go(.search) }
                TKMenuRow(icon: "keni-ai", title: "Ask Keni AI") {
                    dismiss()
                    AppState.shared.router.showAssistant = true
                }
                TKMenuRow(icon: "chart-column", title: "Reports") { go(.reports) }
                TKMenuRow(icon: "user", title: "Members") { go(.members) }
                TKMenuRow(icon: "settings", title: "Settings") {
                    dismiss()
                    AppState.shared.router.showSettings = true
                }
            }
            .padding(.horizontal, 8)
            .padding(.top, 8)
            .padding(.bottom, 20)
        }
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(maxHeight: 560)
        .fixedSize(horizontal: false, vertical: true)
    }

    private func go(_ s: AppSection) {
        dismiss()
        open(s)
    }
}

/// The web's top bar on a phone: a floating white card with the workspace on the left, then Ask
/// Keni AI and your account (the web's bell and Add a task live in the bottom nav here).
struct TKTopBar: View {
    @Environment(Router.self) private var router
    @State private var picking = false

    var body: some View {
        let state = AppState.shared
        let ws = state.home?.workspace.name ?? state.linkInfo?.workspaceName ?? "Taskeni"
        let me = state.home?.me
        HStack(spacing: 6) {
            // The web's workspace switcher: tap to move to another workspace.
            Button { picking = true } label: {
                HStack(spacing: 8) {
                    // The workspace picture when there is one, else its first letter (as the web's switcher).
                    WorkspaceTile(name: ws, avatar: state.home?.workspace.avatar ?? AccountStore.shared.workspace?.avatar, size: 28)
                    // The whole name; only a long one may shorten. (Inside this button SwiftUI offers the
                    // text less width than the bar has, so a one-line limit alone cut short names too.)
                    Group {
                        if ws.count <= 24 { Text(ws).fixedSize() } else { Text(ws).lineLimit(1) }
                    }
                    .font(TK.Font.secondaryMedium).foregroundStyle(TK.ink)
                    TKIcon("chevron-down", size: 13).foregroundStyle(TK.ink3)
                }
                .padding(.leading, 2)
                .padding(.trailing, 6)
                .frame(minHeight: 44)
                .contentShape(Rectangle())
                // Measured again when the name arrives: the bar can draw before Home has loaded it.
                .id(ws)
            }
            .buttonStyle(TKPressStyle())
            // The name gets all the room beside the avatar; it only shortens when it really doesn't fit.
            .frame(maxWidth: .infinity, alignment: .leading)
            .accessibilityLabel("Workspace: \(ws)")
            .accessibilityHint("Switch workspace")
            Button { router.showSettings = true } label: {
                // A rounded square, as in the web's top bar.
                Avatar(name: me?.name ?? state.linkInfo?.userName ?? "You", color: me?.color ?? "peach", image: me?.avatar, size: 36, square: true)
                    .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).strokeBorder(TK.borderSubtle))
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(TKPressStyle())
            .accessibilityLabel("Account and settings")
        }
        .padding(.horizontal, 8)
        .frame(minHeight: 52)
        .overlay(RoundedRectangle(cornerRadius: TK.R.card, style: .continuous).strokeBorder(TK.borderSubtle))
        .tkShadow(.card, fill: TK.surface, radius: TK.R.card)
        .workspacePicker(isPresented: $picking)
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
                row(name: name, avatar: AppState.shared.home?.workspace.avatar, people: nil, current: true, busy: false)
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
                    row(name: ws.name, avatar: ws.avatar, people: ws.memberIds?.count ?? 0, current: current, busy: working == ws.id)
                }
                .buttonStyle(TKRowPressStyle())
                .accessibilityAddTraits(current ? [.isButton, .isSelected] : .isButton)
            }
            if let failed {
                Text(failed).font(TK.Font.bodySm).foregroundStyle(TK.danger).padding(.horizontal, 12).padding(.top, 6)
            }
            Rectangle().fill(TK.borderSubtle).frame(height: 1).padding(.vertical, 6).padding(.horizontal, 12)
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
    /// Pins the web's top bar over a page on a phone; the page scrolls under it, fading out at the top.
    func tkTopBar() -> some View {
        safeAreaInset(edge: .top, spacing: 0) {
            TKTopBar()
                .padding(.horizontal, TK.pagePad)
                .padding(.top, 4)
                .padding(.bottom, 10)
                .background(LinearGradient(colors: [TK.page, TK.page, TK.page.opacity(0)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        }
    }
}

extension View {
    /// The top bar only where it applies (phones; iPad has its own sidebar shell).
    @ViewBuilder func tkTopBar(if on: Bool) -> some View {
        if on { tkTopBar() } else { self }
    }
}
