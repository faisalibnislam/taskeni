import SwiftUI
import TaskeniKit

/// The announcement set by Taskeni's admins (features/AnnouncementBanner.jsx, `pricing:announcement`):
/// a slim bar at the top of the app. Dismissing it hides that announcement on this device; a new one
/// shows again.
struct AnnouncementBanner: View {
    let engine: Engine
    @State private var notice: JSONValue?
    @AppStorage("taskeni.announcement.dismissed") private var dismissed = ""
    @Environment(\.openURL) private var openURL
    @Environment(\.scenePhase) private var phase

    var body: some View {
        Group {
            if let text = notice?["text"].string, !text.isEmpty, text != dismissed {
                let warn = notice?["tone"].string == "warning"
                HStack(spacing: 12) {
                    TKIcon(warn ? "triangle-alert" : "info", size: 16).foregroundStyle(warn ? TK.textWarning : TK.textInfo)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(text).tkFont(.bodySm).foregroundStyle(TK.textPrimary).fixedSize(horizontal: false, vertical: true)
                        if let link = notice?["link"].string, let url = URL(string: link) {
                            Button { openURL(url) } label: { Text("Learn more").tkFont(TKType.bodySm.with(weight: .medium)).underline().foregroundStyle(TK.textPrimary) }
                                .buttonStyle(.plain).tkHitSlop()
                        }
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    TKIconButton("x", label: "Dismiss announcement", size: .sm) { dismissed = text }
                }
                .padding(.leading, 12).padding([.vertical, .trailing], 4)
                .background(warn ? TK.surfaceWarningSubtle : TK.surfaceInfoSubtle, in: .rect(cornerRadius: 5))
                .overlay(RoundedRectangle(cornerRadius: 5).strokeBorder(TK.borderSubtle, lineWidth: 1))
                .tkShadow(.popover)
                .frame(maxWidth: 720)
                .padding(.horizontal, 16).padding(.top, 8)
                .transition(.move(edge: .top).combined(with: .opacity))
                .accessibilityElement(children: .contain)
            }
        }
        .animation(TKMotion.normal, value: dismissed)
        // Asked again each time the app comes to the front: announcements start and end at a time.
        .task(id: "\(phase == .active) \(engine.online)") {
            guard phase == .active, engine.online, !engine.isDemo else { return }
            let minute = (Clock.nowMs / 60_000).rounded(.down) * 60_000
            if let n = try? await engine.query("pricing:announcement", ["now": .number(minute)]) { notice = n }
        }
    }
}

/// "Confirm your email address" (ShowApp.jsx `needsVerify`), above the page until it's done.
struct VerifyEmailNotice: View {
    let engine: Engine
    @State private var sent = false
    @State private var busy = false
    @Environment(Toasts.self) private var toasts

    static func isNeeded(_ s: AppState) -> Bool { s.account["verified"]?.bool == false }

    var body: some View {
        if Self.isNeeded(engine.state) && !sent {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .top, spacing: 12) {
                    TKIcon("info", size: 16).foregroundStyle(TK.textWarning).padding(.top, 2)
                    Text("Confirm your email address. We sent a link to **\(engine.state.account.string("email"))**.")
                        .tkFont(.bodySm).foregroundStyle(TK.textPrimary).fixedSize(horizontal: false, vertical: true)
                }
                TKButton("Resend link", size: .sm, loading: busy, action: resend).disabled(busy)
            }
            .padding(.horizontal, 16).padding(.vertical, 12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(TK.surfaceWarningSubtle, in: .rect(cornerRadius: 6))
            .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(TK.borderSubtle, lineWidth: 1))
            .padding(.bottom, 16)
        }
    }

    private func resend() {
        busy = true
        Task {
            do {
                let r = try await engine.mutation("emails:requestVerification")
                sent = true
                toasts.push(Toast(tone: .success, title: r["already"].bool == true ? "Your email is already confirmed" : "Confirmation link sent"))
            } catch {
                toasts.push(Toast(tone: .error, title: "Couldn’t send the link", description: error.localizedDescription))
            }
            busy = false
        }
    }
}
