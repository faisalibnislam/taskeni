import Foundation
import TaskeniKit
import Testing
@testable import TaskeniApp

/// The app's own sign-up, device link and data engine against a real Convex backend on this Mac
/// (`TMPDIR=/tmp npx convex dev`, functions on 3212, site on 3213). Runs only when
/// TEST_RUNNER_TASKENI_LIVE=1 is set, and only ever talks to 127.0.0.1.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["TASKENI_LIVE"] == "1"))
@MainActor
struct LiveBackendTests {
    private let server = ServerConfig.localDev

    private func wait(_ what: Comment, seconds: Double = 15, _ until: () -> Bool) async throws {
        let end = Date().addingTimeInterval(seconds)
        while !until() {
            if Date() > end { Issue.record("Timed out: \(what)"); throw CancellationError() }
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    private func signUp(_ name: String) async throws -> (auth: NativeAuth, email: String, password: String) {
        let auth = NativeAuth(server: server)
        let email = "\(name.lowercased())-\(UUID().uuidString.prefix(8).lowercased())@taskeni.test"
        let password = "Local-" + UUID().uuidString.prefix(12) + "7a"
        let stage = try await auth.signUp(name: name + " Test", email: email, password: password)
        guard case .ready = stage else { Issue.record("Sign-up stopped at \(stage)"); throw CancellationError() }
        return (auth, email, password)
    }

    private func engine(_ token: String, storage: URL? = nil) -> Engine {
        let dir = storage ?? FileManager.default.temporaryDirectory.appendingPathComponent("live-" + UUID().uuidString)
        return Engine(http: KitClient(server: server, deviceToken: token), deploymentURL: KitClient.cloudURL(for: server.apiURL).absoluteString, storage: dir)
    }

    @Test func signsUpLinksTheDeviceAndSyncsBothWays() async throws {
        let (auth, email, password) = try await signUp("Dana")
        let ws = UID.make("ws")
        try await auth.createWorkspace(id: ws, name: "Live test", timezone: "Asia/Dhaka")
        let link = try await auth.link(workspace: ws, deviceId: AppModel.deviceId, deviceName: "Test iPhone", platform: "ios")
        #expect(link.token.hasPrefix("tk_"))
        #expect(link.workspaceName == "Live test")

        let a = engine(link.token)
        await a.start()
        try await wait("the first device's data") { a.phase == .ready && a.state.workspace != nil }
        #expect(a.state.workspace?.string("name") == "Live test")

        // An edit reaches the server…
        let board = UID.make("b"), list = UID.make("l"), task = UID.make("t")
        let me = a.state.userId
        a.edit { s in
            s.boards[board] = ["id": .string(board), "wsId": .string(ws), "name": "Launch", "description": "", "visibility": "workspace", "memberIds": .strings([me]),
                               "labels": .array([]), "listOrder": .strings([list]), "fields": .array([]), "savedFilters": .array([]), "templates": .array([]), "archived": false]
            s.lists[list] = ["id": .string(list), "wsId": .string(ws), "boardId": .string(board), "name": "To do"]
        }
        a.edit { s in
            s.tasks[task] = ["id": .string(task), "wsId": .string(ws), "boardId": .string(board), "listId": .string(list), "title": "Ship it", "done": false, "assigneeIds": .strings([me]),
                             "labelIds": .array([]), "checklists": .array([]), "attachments": .array([]), "followers": .array([]), "order": 0]
        }
        try await wait("the edits to be saved") { a.pendingCount == 0 }
        #expect(a.rejected == nil, "\(a.rejected ?? "")")

        // …and a second device, signed in with the password, sees it, and its change comes back live.
        let auth2 = NativeAuth(server: server)
        guard case .ready(let spaces, _, _, _) = try await auth2.signIn(email: email, password: password) else { Issue.record("Second sign-in"); return }
        #expect(spaces.contains { $0.id == ws })
        let link2 = try await auth2.link(workspace: ws, deviceId: "ios-" + UUID().uuidString.lowercased(), deviceName: "Test iPad", platform: "ios")
        let b = engine(link2.token)
        await b.start()
        try await wait("the task on the second device") { b.state.tasks[task]?.string("title") == "Ship it" }
        #expect(b.state.tasks[task]?.str("key")?.isEmpty == false)
        b.toggleDone(task)
        try await wait("the second device's change on the first") { a.state.tasks[task]?.bool("done") == true }

        // The REST token works for widgets, sharing and Shortcuts.
        let api = TaskeniAPI(baseURL: server.apiURL, token: link.token)
        #expect(try await api.boards().boards.contains { $0.name == "Launch" })
        _ = try await api.home()
        await a.stop()
        await b.stop()
    }

    @Test func keepsOfflineEditsAndSendsThemAfterARestart() async throws {
        let (auth, _, _) = try await signUp("Omar")
        let ws = UID.make("ws")
        try await auth.createWorkspace(id: ws, name: "Offline test", timezone: "UTC")
        let link = try await auth.link(workspace: ws, deviceId: "ios-" + UUID().uuidString.lowercased(), deviceName: "Test", platform: "ios")
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("live-" + UUID().uuidString)
        let first = engine(link.token, storage: dir)
        await first.start()
        try await wait("the data") { first.phase == .ready && first.settledParts != nil }
        first.saveNow()
        await first.stop()

        // Offline: a server that isn't there. The saved copy opens and the edit waits on disk.
        let nowhere = ServerConfig(mode: .custom, appURL: server.appURL, apiURL: URL(string: "http://127.0.0.1:9")!)
        let offline = Engine(http: KitClient(server: nowhere, deviceToken: link.token), deploymentURL: "http://127.0.0.1:8", storage: dir)
        await offline.start()
        #expect(offline.phase == .ready)
        #expect(offline.fromSavedCopy)
        offline.edit { $0.workspaces[ws]?["name"] = "Renamed offline" }
        try await Task.sleep(for: .milliseconds(400))
        #expect(offline.pendingCount > 0)
        #expect(offline.state.workspace?.string("name") == "Renamed offline")

        // Back online after a restart: it goes out.
        let again = engine(link.token, storage: dir)
        #expect(again.pendingCount > 0)
        await again.start()
        try await wait("the waiting edit to go out") { again.pendingCount == 0 }
        #expect(again.state.workspace?.string("name") == "Renamed offline")
        await again.stop()
    }

    @Test func aRefusedEditIsUndoneAndExplained() async throws {
        let (auth, _, _) = try await signUp("Lena")
        let ws = UID.make("ws")
        try await auth.createWorkspace(id: ws, name: "Refusal test", timezone: "UTC")
        let link = try await auth.link(workspace: ws, deviceId: "ios-" + UUID().uuidString.lowercased(), deviceName: "Test", platform: "ios")
        let e = engine(link.token)
        await e.start()
        try await wait("the data") { e.phase == .ready && e.state.workspace != nil }
        // A board in a workspace I'm not in.
        e.edit { $0.boards["b_forbidden"] = ["id": "b_forbidden", "wsId": "ws_not_mine", "name": "Nope", "visibility": "workspace", "memberIds": .array([]), "listOrder": .array([])] }
        try await wait("the refusal") { e.pendingCount == 0 }
        #expect(e.state.boards["b_forbidden"] == nil)
        #expect(e.rejected != nil)
        await e.stop()
    }
}

struct DeviceIdTests {
    /// convex/devices.ts takes /^[A-Za-z0-9-]{8,80}$/: an id it refuses means nobody can sign in.
    @Test @MainActor func theDeviceIdIsOneTheServerAccepts() {
        #expect(AppModel.isValidDeviceId(AppModel.deviceId))
        #expect(!AppModel.isValidDeviceId("ios_0b0c"))
        UserDefaults.standard.set("ios_" + UUID().uuidString, forKey: "taskeni.deviceId")
        #expect(AppModel.isValidDeviceId(AppModel.deviceId))
        #expect(AppModel.deviceId == AppModel.deviceId)
    }
}
