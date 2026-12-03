import SwiftUI

struct HomeScreen: View {
    @Environment(Engine.self) private var engine

    var body: some View {
        Page {
            Text("Home").tkFont(.titleLg).foregroundStyle(TK.textPrimary)
        }
    }
}
