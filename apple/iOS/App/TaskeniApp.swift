import SwiftUI
import TaskeniKit

@main
struct TaskeniApp: App {
    @UIApplicationDelegateAdaptor(AppDelegate.self) private var delegate
    @Environment(\.scenePhase) private var scenePhase
    private let model: AppModel

    init() {
        // Crash reporting first, so a crash during launch is caught (only when the build has a DSN).
        CrashReporter.start()
        model = AppModel.shared
        CrashReporter.setWorkspace(model.session.linkInfo?.workspaceId)
    }

    var body: some Scene {
        WindowGroup {
            RootView(model: model)
                .onOpenURL { model.open($0) }
                // Universal links (app.taskeni.app pages opened from Mail, Messages, Safari).
                .onContinueUserActivity(NSUserActivityTypeBrowsingWeb) { activity in
                    if let url = activity.webpageURL { model.open(url) }
                }
                .onReceive(NotificationCenter.default.publisher(for: .taskeniOpenURL)) { note in
                    if let url = note.object as? URL { model.open(url) }
                }
                .onReceive(NotificationCenter.default.publisher(for: .taskeniShowQuickAdd)) { _ in model.pending = .newTask }
                .onAppear {
                    if let item = SceneDelegate.launchShortcut {
                        SceneDelegate.launchShortcut = nil
                        QuickAction.perform(item)
                    }
                }
        }
        .onChange(of: scenePhase) { _, phase in
            switch phase {
            case .active: Task { await model.becameActive() }
            case .background: model.engine?.saveNow()
            default: break
            }
        }
    }
}
