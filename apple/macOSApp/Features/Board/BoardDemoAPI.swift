import Foundation
import TaskeniKit

/// Copied from the iOS app (apple/iOSApp/Features/Board). `--demo-data` (Debug): a stand-in API for the board, so moving, completing and adding tasks
/// on the sample board succeed without a server. Nil (the real API) everywhere else.
enum BoardDemoAPI {
    @MainActor static func make() -> TaskeniAPI? {
        #if DEBUG
        guard AppState.shared.isDemo else { return nil }
        let summary = TaskSummary(id: "demo", key: "TSK-99", title: "Demo", board: "Marketing", boardId: "b_marketing", assignees: [], priority: "none", labels: [], dueDate: nil)
        let task = (try? JSONEncoder().encode(summary)) ?? Data("{}".utf8)
        let list = Data(#"{"id":"l_demo","name":"New list"}"#.utf8)
        return TaskeniAPI(baseURL: URL(string: "https://demo.taskeni.invalid")!, token: "tk_demo") { request in
            try await Task.sleep(for: .milliseconds(250))
            let body = request.url?.path.contains("/lists") == true ? list : task
            let response = HTTPURLResponse(url: request.url!, statusCode: 200, httpVersion: nil, headerFields: ["Content-Type": "application/json"])!
            return (body, response)
        }
        #else
        return nil
        #endif
    }
}
