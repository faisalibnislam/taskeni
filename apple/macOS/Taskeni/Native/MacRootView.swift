import SwiftUI
import TaskeniKit

/// What a Mac window shows: the welcome and sign-in screens, or the sidebar layout with its
/// sheets (quick add, Keni AI) and the toast.
struct MacRootView: View {
    @Bindable var state: AppState
    @Environment(Router.self) private var router

    var body: some View {
        @Bindable var router = router
        Group {
            if state.isLinked {
                SplitShell(state: state)
                    .sheet(isPresented: $router.showQuickAdd) {
                        QuickAddView(state: state).frame(minWidth: 480, minHeight: 360)
                    }
                    .sheet(isPresented: $router.showAssistant) {
                        NavigationStack { AssistantView(isSheet: true) }.frame(minWidth: 640, minHeight: 620)
                    }
                    .overlay(alignment: .top) { ToastHost(state: state) }
            } else {
                WelcomeView(state: state)
                    .frame(minWidth: 640, minHeight: 560)
            }
        }
        .background(Theme.background)
        .animation(.easeInOut(duration: 0.3), value: state.isLinked)
        .tint(Theme.ink)
        .onAppear { AccountStore.shared.applyAppearance() }
    }
}
