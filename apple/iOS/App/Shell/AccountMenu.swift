import SwiftUI
import TaskeniKit

/// The avatar at the end of the iPad's top bar and its menu (controller.jsx `profileItems`).
struct AccountMenu: View {
    let engine: Engine
    let router: Router
    @Environment(AppModel.self) private var model
    @State private var open = false

    var body: some View {
        let s = engine.state
        let me = s.me
        Button { open = true } label: {
            TKAvatar(name: me.string("name"), src: me.str("avatar"), color: me.str("color"), size: .md, square: true)
                .frame(width: 36, height: 36)
                .background(TK.surfaceDefault, in: .rect(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderDefault, lineWidth: 1))
                .tkShadow(.xs)
        }
        .buttonStyle(.plain).tkHitSlop()
        .accessibilityLabel(Text("Account menu for \(me.string("name"))"))
        .tkPopover(isPresented: $open, width: 250, align: .trailing, padding: 8) {
            VStack(alignment: .leading, spacing: 1) {
                heading(me.string("name"))
                row("Account settings", "user") { settings("profile") }
                row("Notification preferences", "bell") { settings("notifications") }
                row("My tasks", "circle-check") { router.go(.my) }
                line
                heading(s.workspace?.string("name") ?? "Workspace")
                row("Workspace settings", "settings", disabled: T.roleOf(s, s.userId) == "member") { settings("general") }
                line
                heading("Appearance")
                TKSegmented(options: [("light", "Light", "sun"), ("dark", "Dark", "moon"), ("system", "System", "monitor")],
                            selection: Binding(get: { s.prefs.str("theme") ?? "system" }, set: { v in engine.edit { $0.prefs["theme"] = .string(v) } }),
                            size: .sm, fullWidth: true)
                    .padding(.horizontal, 8).padding(.top, 4).padding(.bottom, 8)
                line
                row("Sign out", "arrow-right", danger: true) {
                    // Edits that haven't reached the server would be lost: ask first.
                    if engine.pendingCount > 0 { model.confirmingSignOut = true } else { Task { await model.signOut() } }
                }
            }
        }
    }

    private func settings(_ page: String) { router.open(path: "/settings/" + page) }

    private func heading(_ text: String) -> some View {
        Text(text.uppercased()).tkFont(.eyebrow).foregroundStyle(TK.textTertiary).padding(.horizontal, 8).padding(.top, 8).padding(.bottom, 3)
    }

    private var line: some View { Rectangle().fill(TK.borderSubtle).frame(height: 1).padding(.horizontal, 8).padding(.vertical, 4) }

    private func row(_ label: String, _ icon: String, disabled: Bool = false, danger: Bool = false, _ run: @escaping () -> Void) -> some View {
        Button { open = false; run() } label: {
            HStack(spacing: 8) {
                TKIcon(icon, size: 15).foregroundStyle(danger ? TK.textDanger : TK.textTertiary)
                Text(label).tkFont(.bodySm).foregroundStyle(danger ? TK.textDanger : TK.textPrimary)
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 8).frame(minHeight: 44).contentShape(.rect)
        }
        .buttonStyle(.plain).disabled(disabled).opacity(disabled ? 0.5 : 1)
    }
}
