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
    @State private var asking = false
    private var unsaved: TKUnsavedGuard { TKUnsavedGuard.shared }

    var body: some View {
        TKButton(title, icon: "arrow-left", variant: .subtle, size: .sm) {
            if unsaved.dirty { asking = true } else { dismiss() }
        }
        .padding(.leading, -8)
        .accessibilityIdentifier("nav.back")
        .accessibilityLabel("Back to \(title)")
        // Leaving with edits that aren't saved asks first.
        .confirmationDialog("Save your changes?", isPresented: $asking, titleVisibility: .visible) {
            Button("Save") { unsaved.save?(); unsaved.clear(); dismiss() }
            Button("Discard changes", role: .destructive) { unsaved.clear(); dismiss() }
            Button("Keep editing", role: .cancel) {}
        }
    }
}

/// The page on screen with edits that aren't saved yet: Back asks before leaving, and the swipe
/// back is held off so the edits can't be lost by accident.
@MainActor @Observable final class TKUnsavedGuard {
    static let shared = TKUnsavedGuard()
    private(set) var dirty = false
    private(set) var save: (() -> Void)?
    func set(_ dirty: Bool, save: (() -> Void)?) { self.dirty = dirty; self.save = dirty ? save : nil }
    func clear() { dirty = false; save = nil }
}

extension View {
    /// Marks this page as having unsaved edits while `dirty`; `save` is what Back's "Save" runs.
    func tkUnsavedChanges(_ dirty: Bool, save: @escaping () -> Void) -> some View {
        self
            .onChange(of: dirty, initial: true) { _, d in TKUnsavedGuard.shared.set(d, save: save) }
            .onDisappear { TKUnsavedGuard.shared.clear() }
    }
}

/// Swipe from the left edge to go back still works on pages that hide the navigation bar.
extension UINavigationController: @retroactive UIGestureRecognizerDelegate {
    override open func viewDidLoad() {
        super.viewDidLoad()
        interactivePopGestureRecognizer?.delegate = self
    }

    public func gestureRecognizerShouldBegin(_ gestureRecognizer: UIGestureRecognizer) -> Bool {
        // Unsaved edits on the page: back goes through the Back button, which asks first.
        viewControllers.count > 1 && !MainActor.assumeIsolated { TKUnsavedGuard.shared.dirty }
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
    /// Keni AI sits beside the bar so it's a thumb away on every page.
    let keni: () -> Void
    @Namespace private var pill
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var compact: TKBarCompact { TKBarCompact.shared }

    var body: some View { capsule }

    /// The tabs in one white pill, Keni AI in its own yellow circle beside it, the same height.
    /// (Tasks are added from boards on iPhone.)
    private var capsule: some View {
        HStack(spacing: 12) {
            // A 4pt inset on every side: the first and last tabs sit as close to the pill's ends as
            // to its top and bottom; the rest share the space between evenly.
            HStack(spacing: 0) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, it in
                    if index > 0 { Spacer(minLength: 0) }
                    let on = it.id == active
                    Button { select(it.id) } label: {
                        TKIcon(it.icon, size: 22)
                            .foregroundStyle(on ? TK.onAccent : TK.ink2)
                            // The icon gives a little pop as its tab becomes the active one.
                            .keyframeAnimator(initialValue: CGFloat(1), trigger: on) { icon, scale in
                                icon.scaleEffect(scale)
                            } keyframes: { _ in
                                if on && !reduceMotion {
                                    SpringKeyframe(1.18, duration: 0.14, spring: .snappy)
                                    SpringKeyframe(1, duration: 0.3, spring: .bouncy)
                                } else {
                                    LinearKeyframe(1, duration: 0.01)
                                }
                            }
                            .frame(width: 48, height: 48)
                            .background { if on { Circle().fill(TK.inverse).matchedGeometryEffect(id: "active", in: pill) } }
                            .overlay(alignment: .topTrailing) {
                                if it.badge {
                                    Circle().fill(on ? TK.onAccent : TK.highlight).frame(width: 8, height: 8).offset(x: -10, y: 10)
                                        .transition(.scale(scale: 0.2).combined(with: .opacity))
                                }
                            }
                            .contentShape(Circle())
                    }
                    .buttonStyle(TabPressStyle())
                    .accessibilityIdentifier("tab.\(it.id)")
                    .accessibilityLabel(it.label + (it.badge ? ", unread" : ""))
                    .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
                }
            }
            .padding(4)
            .frame(maxWidth: 440)
            .overlay(Capsule().strokeBorder(TK.border))
            .tkShadow(.navFloat, fill: TK.surface, radius: 28)
            Button(action: keni) {
                TKIcon("keni-ai", size: 24)
                    .frame(width: 56, height: 56)
                    .overlay(Circle().strokeBorder(TK.inkFixed.opacity(0.1)))
                    .tkShadow(.navFloat, fill: TK.keniYellow, radius: 28)
            }
            .buttonStyle(TKPressStyle())
            .accessibilityIdentifier("shell.keni")
            .accessibilityLabel("Ask Keni AI")
        }
        // While scrolling down the bar eases a size smaller, and back when scrolling up or at the top.
        .scaleEffect(compact.on ? 0.88 : 1, anchor: .bottom)
        .opacity(compact.on ? 0.96 : 1)
        .animation(reduceMotion ? nil : TK.Motion.spring, value: compact.on)
        .animation(reduceMotion ? nil : .spring(response: 0.38, dampingFraction: 0.78), value: active)
        .animation(TK.Motion.normal, value: items.map(\.badge))
    }
}

/// Tabs press in at once and spring back out on release.
private struct TabPressStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.86 : 1)
            .animation(TK.Motion.press(configuration.isPressed), value: configuration.isPressed)
    }
}

/// Whether the page is being scrolled down (the bar eases smaller). Pages report it with `tkBarScroll()`.
@MainActor @Observable final class TKBarCompact {
    static let shared = TKBarCompact()
    var on = false
}

extension View {
    /// Lets the floating bar ease smaller while this scroll view moves down, and back on the way up.
    func tkBarScroll() -> some View {
        onScrollGeometryChange(for: CGFloat.self) { $0.contentOffset.y + $0.contentInsets.top } action: { old, new in
            let bar = TKBarCompact.shared
            if new < 40 { if bar.on { bar.on = false } }
            else if new - old > 4 { if !bar.on { bar.on = true } }
            else if old - new > 4 { if bar.on { bar.on = false } }
        }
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
        HStack(spacing: 8) {
            // The web's workspace switcher: tap to move to another workspace.
            Button { picking = true } label: {
                HStack(spacing: 8) {
                    // The workspace picture when there is one, else its first letter (as the web's switcher).
                    WorkspaceTile(name: ws, avatar: state.home?.workspace.avatar ?? AccountStore.shared.workspace?.avatar, size: 36)
                    // The whole name; only a long one may shorten. (Inside this button SwiftUI offers the
                    // text less width than the bar has, so a one-line limit alone cut short names too.)
                    Group {
                        if ws.count <= 24 { Text(ws).fixedSize() } else { Text(ws).lineLimit(1) }
                    }
                    .font(TK.Font.secondaryMedium).foregroundStyle(TK.ink)
                    TKIcon("chevron-down", size: 13).foregroundStyle(TK.ink3)
                }
                .padding(.trailing, 4)
                .frame(minHeight: 36)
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
                    .tkHitArea(4)
            }
            .buttonStyle(TKPressStyle())
            .accessibilityLabel("Account and settings")
        }
        // 8pt on every side: the workspace tile and the avatar sit as far from the ends as from the
        // top and bottom.
        .padding(8)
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
    /// Pins the web's top bar over a page on a phone; the page scrolls under it, fading out at the top.
    func tkTopBar() -> some View {
        safeAreaInset(edge: .top, spacing: 0) {
            TKTopBar()
                .padding(.horizontal, TK.pagePad)
                .padding(.top, 4)
                .padding(.bottom, 12)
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
