import SwiftUI

/// The web's sidebar layout (600 pt and wider): sidebar, floating top bar over the page, Keni AI
/// docked on the right when there is room. (Filled in with the iPad pass.)
struct SidebarShell: View {
    let model: AppModel
    let engine: Engine
    @Bindable var router: Router
    let width: CGFloat

    var body: some View {
        NavigationStack(path: $router.stack) {
            ScreenView(route: router.root)
                .navigationDestination(for: Route.self) { ScreenView(route: $0) }
        }
        .overlay(alignment: .top) {
            TopBar(engine: engine, router: router, compact: false)
                .padding(.horizontal, TKSpace.pagePadX(width: width))
                .padding(.top, 12)
        }
    }
}
