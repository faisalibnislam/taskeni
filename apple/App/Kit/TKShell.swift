import SwiftUI
import TaskeniKit

extension View {
    /// A page that draws its own header (Keni AI's panel): no navigation bar, the sage page behind it.
    /// Pushed pages use the native bar (`tkRootPage`, `settingsPage`, a navigation title).
    func tkPage() -> some View {
        self
            .toolbar(.hidden, for: .navigationBar)
            .background(TK.page.ignoresSafeArea())
            .scrollContentBackground(.hidden)
    }
}

