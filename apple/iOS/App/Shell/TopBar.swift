import SwiftUI

/// The web's floating top bar (generated/ShowApp.jsx `data-tk-topbar`): a white card 54 tall,
/// 12 from the top and the page gutter from the sides, padding 8, radius 8, border-subtle,
/// shadow-card. Phone: workspace tile and name, Keni AI and Add a task as 36 pt icon buttons. iPad:
/// the search field, Ask Keni AI and Add a task with labels (icons only below 600 pt), the avatar.
struct TopBar: View {
    let engine: Engine
    @Bindable var router: Router
    var compact: Bool
    /// iPad, with the bar narrower than 600 pt (Keni docked beside the page).
    var narrow = false
    var showBack = false

    var body: some View {
        HStack(spacing: 8) {
            if compact {
                if showBack {
                    TKIconButton("chevron-left", label: "Back", size: .md) { router.back() }
                }
                workspace
                Spacer(minLength: 0)
                TKIconButton("keni-ai", label: "Ask Keni AI", variant: .keni, size: .lg) { router.keniOpen = true }
                TKIconButton("plus", label: "Add a task", variant: .primary, size: .lg) { router.quickAdd() }
            } else {
                search
                Spacer(minLength: 0)
                SyncStatusLabel(engine: engine).opacity(narrow ? 0 : 1).frame(width: narrow ? 0 : nil)
                TKButton("Ask Keni AI", icon: "keni-ai", variant: .keni, iconOnly: narrow) { router.keniOpen = true }
                TKButton("Add a task", icon: "plus", variant: .primary, iconOnly: narrow) { router.quickAdd() }
            }
        }
        .padding(8)
        .frame(minHeight: 54)
        .tkCard()
    }

    private var workspace: some View {
        let ws = engine.state.workspace
        let name = ws?.string("name") ?? ""
        return HStack(spacing: 8) {
            if let photo = ws?.str("avatar"), !photo.isEmpty {
                TKRemoteImage(src: photo) { TK.surfaceMuted }.frame(width: 28, height: 28).clipShape(.rect(cornerRadius: 4))
            } else { Text(String((ws?.str("icon") ?? String(name.prefix(1))).prefix(1)).uppercased())
                .font(.custom("Geist-Medium", size: 15, relativeTo: .body))
                .foregroundStyle(TK.textInverse)
                .frame(width: 28, height: 28)
                .background(TK.accent, in: .rect(cornerRadius: 4))
            }
            Text(name)
                .tkFont(TKType.control(13))
                .foregroundStyle(TK.textPrimary)
                .lineLimit(1)
        }
        .padding(.leading, 2)
        .accessibilityElement(children: .combine)
    }

    private var search: some View {
        Button { router.go(.search) } label: {
            HStack(spacing: 8) {
                TKIcon("search", size: 16).foregroundStyle(TK.textTertiary)
                Text("Search").tkFont(.control(14, .regular)).foregroundStyle(TK.textPlaceholder)
                Spacer(minLength: 0)
                Text("⌘K")
                    .tkFont(.control(11))
                    .foregroundStyle(TK.textTertiary)
                    .padding(.vertical, 2).padding(.horizontal, 8)
                    .background(TK.surfaceMuted, in: .rect(cornerRadius: 4))
            }
            .padding(.horizontal, 12)
            .frame(height: 36)
            .frame(minWidth: 120, maxWidth: 300)
            .background(TK.surfaceDefault, in: .rect(cornerRadius: 5))
            .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderDefault, lineWidth: 1))
            .tkShadow(.xs)
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text("Search boards, people, tasks and commands"))
        .keyboardShortcut("k", modifiers: .command)
    }
}

/// "Saving…" / "Saved" / "Offline — changes will sync" (features/SyncStatus.jsx).
struct SyncStatusLabel: View {
    let engine: Engine

    var body: some View {
        let offline = !engine.online && !engine.isDemo
        let saving = engine.pendingCount > 0
        let label = offline ? "Offline. Changes sync when you reconnect." : saving ? "Saving…" : "Saved"
        HStack(spacing: 8) {
            if saving && !offline { ProgressView().controlSize(.mini) } else { TKIcon(offline ? "cloud-off" : "check", size: 13) }
            Text(label)
        }
        .tkFont(.meta)
        .foregroundStyle(offline ? TK.textWarning : TK.textTertiary)
        .padding(.trailing, 4)
        .lineLimit(1)
        .accessibilityElement(children: .combine)
    }
}

/// The phone's floating bottom bar (src/ds/navigation/MobileNav.jsx): 46 × 40 buttons, gap 2,
/// padding 4, radius 8, shadow nav-float; the active one is ink with white icon.
struct MobileNav: View {
    @Bindable var router: Router
    var unread: Bool

    private let items: [(Route?, String, String)] = [
        (.home, "Home", "house"), (.my, "My tasks", "circle-check"), (.boards, "Boards", "columns-3"),
        (.inbox, "Inbox", "inbox"), (nil, "More", "ellipsis"),
    ]

    var body: some View {
        HStack(spacing: 2) {
            ForEach(items, id: \.1) { route, label, icon in
                let on = route != nil && route == router.current.tab
                Button {
                    if let route { router.go(route) } else { router.moreOpen = true }
                } label: {
                    TKIcon(icon, size: 19)
                        .frame(width: 46, height: 40)
                        .foregroundStyle(on ? TK.textInverse : TK.textSecondary)
                        .background(on ? TK.surfaceInverse : .clear, in: .rect(cornerRadius: 4))
                        .overlay(alignment: .topTrailing) {
                            if route == .inbox && unread {
                                Circle().fill(TK.accent).frame(width: 7, height: 7).offset(x: -9, y: 6)
                            }
                        }
                        .contentShape(.rect)
                }
                .buttonStyle(.plain)
                .frame(height: 44)
                .accessibilityLabel(Text(label))
                .accessibilityAddTraits(on ? [.isSelected] : [])
            }
        }
        .padding(4)
        .background(TK.surfaceDefault, in: .rect(cornerRadius: 8))
        .overlay(RoundedRectangle(cornerRadius: 8).strokeBorder(TK.surfaceDefault.opacity(0.6), lineWidth: 1))
        .tkShadow(.navFloat)
    }
}
