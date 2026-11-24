import TaskeniKit

#if !DEBUG
/// Sample data (`--demo-data`) is Debug-only, so the shared AppState declares these only in Debug.
/// Release is never showing sample data; the Mac code that asks gets "no".
extension AppState {
    var isDemo: Bool { false }
    func demoBoardTasks(_ boardId: String) -> [BoardTask] { [] }
}
#endif
