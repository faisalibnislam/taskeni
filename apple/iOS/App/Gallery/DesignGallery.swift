import SwiftUI

/// Every design-system component at the web's sizes, light and dark, for side-by-side checks
/// against the web app (docs/IOS_NATIVE_PLAN.md, step 1).
struct DesignGallery: View {
    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                Text("Buttons").tkFont(.eyebrow).foregroundStyle(TK.textTertiary)
                HStack(spacing: 8) {
                    TKButton("Add a task", icon: "plus", variant: .primary) {}
                    TKButton("Ask Keni AI", icon: "keni-ai", variant: .keni) {}
                    TKButton("Invite", icon: "user-plus") {}
                }
                HStack(spacing: 8) {
                    TKButton("Small", size: .sm) {}
                    TKButton("Large", variant: .primary, size: .lg) {}
                    TKButton("Delete", variant: .destructiveSubtle) {}
                    TKButton("Subtle", variant: .subtle) {}
                }
                HStack(spacing: 8) {
                    TKIconButton("search", label: "Search") {}
                    TKIconButton("bell", label: "Inbox", variant: .secondary, badge: 3) {}
                    TKIconButton("keni-ai", label: "Ask Keni AI", variant: .keni, size: .lg) {}
                    TKIconButton("plus", label: "Add a task", variant: .primary, size: .lg) {}
                }
                Text("My tasks").tkFont(.titleLg).foregroundStyle(TK.textPrimary)
                Text("Body text in Geist 14/1.55, the web's default reading size.").tkFont(.body).foregroundStyle(TK.textSecondary)
            }
            .padding(16)
        }
        .background(TK.surfacePage)
    }
}

#Preview { DesignGallery() }
