import SwiftUI

/// The signed-in app: the web's compact layout on iPhone (bottom navigation), its sidebar layout on
/// iPad. (Step 3 of docs/IOS_NATIVE_PLAN.md; for now a status view while the engine is checked.)
struct AppShell: View {
    let model: AppModel
    let engine: Engine

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(engine.state.workspace?.string("name") ?? "Loading…").tkFont(.titleLg).foregroundStyle(TK.textPrimary)
            Text("\(engine.state.boards.count) boards · \(engine.state.tasks.count) tasks · \(engine.state.notifications.count) notifications")
                .tkFont(.body).foregroundStyle(TK.textSecondary)
            Text(engine.online ? "Online" : "Offline").tkFont(.meta).foregroundStyle(TK.textTertiary)
            if let e = engine.lastSyncError { Text(e).tkFont(.meta).foregroundStyle(TK.textDanger) }
            TKButton("Sign out", variant: .secondary) { Task { await model.signOut() } }
            Spacer()
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(TK.surfacePage.ignoresSafeArea())
    }
}
