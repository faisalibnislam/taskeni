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

/// DS.MobileNav: a translucent floating pill; the active item is a dark rounded square. A separate
/// ink "Add a task" button sits beside it (the app's quick add, which the web keeps in its top bar).
struct TKMobileNav: View {
    let items: [TKNavItem]
    let active: AppSection
    let select: (AppSection) -> Void
    let add: () -> Void
    @Namespace private var pill

    var body: some View {
        HStack(spacing: 8) {
            HStack(spacing: 2) {
                ForEach(items) { it in
                    let on = it.id == active
                    Button { select(it.id) } label: {
                        TKIcon(it.icon, size: 19)
                            .foregroundStyle(on ? TK.onAccent : TK.ink2)
                            .frame(width: 50, height: 42)
                            .background {
                                if on {
                                    RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous).fill(TK.inverse)
                                        .matchedGeometryEffect(id: "active", in: pill)
                                }
                            }
                            .overlay(alignment: .topTrailing) {
                                if it.badge {
                                    Circle().fill(on ? TK.onAccent : TK.highlight).frame(width: 7, height: 7).offset(x: -11, y: 7)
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
            .background(TK.translucent, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: TK.R.card, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: TK.R.card, style: .continuous).strokeBorder(TK.surface.opacity(0.6)))
            .tkShadow(.navFloat)
            Button(action: add) {
                TKIcon("plus", size: 20, weight: 1.75)
                    .foregroundStyle(TK.onAccent)
                    .frame(width: 54, height: 54)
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
        VStack(alignment: .leading, spacing: 0) {
            Text("Members, reports, settings, and search live here on small screens.")
                .font(TK.Font.meta).foregroundStyle(TK.ink3)
                .padding(.horizontal, 20).padding(.bottom, 8)
            VStack(spacing: 0) {
                if account.canManage {
                    TKMenuRow(icon: "users", title: "Team", detail: "How each person and board is doing") { go(.team) }
                }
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
            .padding(.bottom, 16)
        }
    }

    private func go(_ s: AppSection) {
        dismiss()
        open(s)
    }
}
