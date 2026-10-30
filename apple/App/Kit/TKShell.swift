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

/// DS.MobileNav: a white floating pill; the active item is a dark rounded square. A separate
/// ink "Add a task" button sits beside it (the app's quick add, which the web keeps in its top bar).
struct TKMobileNav: View {
    let items: [TKNavItem]
    let active: AppSection
    let select: (AppSection) -> Void
    /// Keni AI sits in the bar so it's a thumb away on every page.
    let keni: () -> Void
    let add: () -> Void
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 2) {
                ForEach(items) { it in
                    let on = it.id == active
                    Button { select(it.id) } label: {
                        TKIcon(it.icon, size: 22)
                            .foregroundStyle(on ? TK.onAccent : TK.ink2)
                            .frame(width: 44, height: 42)
                            .background {
                                if on {
                                    RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous).fill(TK.inverse)
                                        .matchedGeometryEffect(id: "active", in: pill)
                                }
                            }
                            .overlay(alignment: .topTrailing) {
                                if it.badge {
                                    Circle().fill(on ? TK.onAccent : TK.highlight).frame(width: 7, height: 7).offset(x: -8, y: 7)
                                }
                            }
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(it.label + (it.badge ? ", unread" : ""))
                    .accessibilityAddTraits(on ? [.isSelected, .isButton] : .isButton)
                }
            }
            .padding(6)
            // Solid white like the web's MobileNav now: no blur anywhere.
            .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: TK.R.card, style: .continuous).strokeBorder(TK.surface.opacity(0.6)))
            .tkShadow(.navFloat)
            Button(action: keni) {
                TKIcon("keni-ai", size: 25)
                    .frame(width: 50, height: 54)
                    .background(TK.keniYellow, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
                    .overlay(RoundedRectangle(cornerRadius: TK.R.card, style: .continuous).strokeBorder(TK.inkFixed.opacity(0.12)))
                    .tkShadow(.navFloat)
            }
            .buttonStyle(TKPressStyle())
            .accessibilityLabel("Ask Keni AI")
            Button(action: add) {
                TKIcon("plus", size: 23, weight: 1.75)
                    .foregroundStyle(TK.onAccent)
                    .frame(width: 50, height: 54)
                    .background(TK.accent, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
                    .tkShadow(.navFloat)
            }
            .buttonStyle(TKPressStyle())
            .accessibilityLabel("Add a task")
        }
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

    var body: some View {
        let state = AppState.shared
        let ws = state.home?.workspace.name ?? state.linkInfo?.workspaceName ?? "Taskeni"
        let me = state.home?.me
        HStack(spacing: 6) {
            HStack(spacing: 8) {
                // The workspace picture when there is one, else its first letter (as the web's switcher).
                WorkspaceTile(name: ws, avatar: state.home?.workspace.avatar ?? AccountStore.shared.workspace?.avatar, size: 28)
                    .accessibilityHidden(true)
                Text(ws).font(TK.Font.of(13, .medium, .footnote)).foregroundStyle(TK.ink).lineLimit(1)
            }
            .padding(.leading, 2)
            .accessibilityElement(children: .combine)
            .accessibilityLabel("Workspace: \(ws)")
            Spacer(minLength: 6)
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
        .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
        .overlay(RoundedRectangle(cornerRadius: TK.R.card, style: .continuous).strokeBorder(TK.borderSubtle))
        .tkShadow(.card)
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
