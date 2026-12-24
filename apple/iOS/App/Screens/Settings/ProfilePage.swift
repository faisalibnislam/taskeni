import SwiftUI
import TaskeniKit

/// Settings › Profile.
struct ProfilePage: View {
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @State private var savedAt: Date?
    @State private var editing: PictureSubject?

    var body: some View {
        let s = engine.state
        let me = s.me
        let photo = me.str("avatar").flatMap { $0.isEmpty ? nil : $0 }
        SettingsSection("Your profile", anchor: "set-profile") {
            WrapPair(basis: 48 + 16 + 160, gap: 16, lineGap: 16) {
                HStack(spacing: 16) {
                    TKAvatar(name: me.string("name"), src: photo, color: me.str("color"), size: .xl, square: true)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(me.string("name")).tkFont(TKType.body.with(weight: .medium), line: 1.3).foregroundStyle(TK.textPrimary)
                        SettingsMeta(roleLine(s))
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                FlowRow(spacing: 8) {
                    TKButton(photo == nil ? "Upload a picture" : "Change picture", icon: "upload", size: .sm) { editing = .user(s.userId) }
                    if photo != nil { TKButton("Remove", variant: .subtle, size: .sm) { removePicture(.user(s.userId)) } }
                }
            }
            .padding(.bottom, 8)
            SettingControlRow("Full name") {
                SettingsAutoText(label: "Full name", value: me.string("name")) { v in
                    saved(engine.saveProfile(name: v, toasts: toasts))
                }
                .textContentType(.name)
            }
            SettingControlRow("Job title", help: "Optional.") {
                SettingsAutoText(label: "Job title", value: me.string("title"), placeholder: "Design lead") { v in
                    saved(engine.saveProfile(title: v, toasts: toasts))
                }
            }
            SettingControlRow("Email", help: "Contact support to change it.") {
                SettingsAutoText(label: "Email", value: me.str("email") ?? s.account.string("email")) { _ in false }.disabled(true)
            }
            SettingControlRow("Time zone", help: "For due dates and reminders.") {
                TimeZoneSelect(value: me.str("timezone") ?? TimeZone.current.identifier) { z in
                    _ = saved(engine.saveProfile(timezone: z, toasts: toasts))
                }
            }
        } actions: { SettingsSavedTick(at: $savedAt) }
        .sheet(item: $editing) { PictureDialog(subject: $0) }
    }

    private func roleLine(_ s: AppState) -> String {
        let title = s.me.string("title")
        return Engine.roleLabel(T.roleOf(s, s.userId)) + (title.isEmpty ? "" : " · " + title)
    }

    private func saved(_ ok: Bool) -> Bool {
        if ok { savedAt = Date() }
        return ok
    }

    private func removePicture(_ subject: PictureSubject) {
        engine.setPicture(subject, nil)
        toasts.push(Toast(title: "Picture removed"))
    }
}
