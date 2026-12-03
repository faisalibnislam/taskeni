import Foundation
import Testing
@testable import TaskeniKit

@Suite("Web bridge")
struct BridgeTests {
    @Test func parsesLink() {
        let m = BridgeMessage(body: [
            "type": "link", "token": "tk_abc123", "apiBase": "https://intent-heron-742.convex.site/",
            "workspaceId": "ws_1", "workspaceName": "Airly", "userName": "Priya",
        ] as [String: Any])
        guard case .link(let l) = m else { Issue.record("not a link"); return }
        #expect(l.token == "tk_abc123")
        #expect(l.apiBase.absoluteString == "https://intent-heron-742.convex.site")
        #expect(l.workspaceId == "ws_1")
        #expect(l.workspaceName == "Airly")
    }

    @Test func rejectsBadLinks() {
        #expect(BridgeMessage(body: ["type": "link", "token": "nope", "apiBase": "https://x.site", "workspaceId": "w"]) == nil)
        #expect(BridgeMessage(body: ["type": "link", "token": "tk_a", "apiBase": "http://evil.example", "workspaceId": "w"]) == nil)
        #expect(BridgeMessage(body: ["type": "link", "token": "tk_a", "apiBase": "https://x.site"]) == nil)
        #expect(BridgeMessage(body: ["type": "link", "token": "tk_a", "apiBase": "http://127.0.0.1:3213", "workspaceId": "w"]) != nil)
        #expect(BridgeMessage(body: ["type": "mystery"]) == nil)
        #expect(BridgeMessage(body: 42) == nil)
    }

    @Test func parsesTimerBadgeUnlinked() {
        let started = BridgeMessage(body: ["type": "timer", "state": "started", "taskKey": "TSK-12", "taskTitle": "Write brief",
                                           "boardName": "Design", "startedAt": NSNumber(value: 1_760_000_000_000.0)] as [String: Any])
        #expect(started == .timerStarted(TimerInfo(taskKey: "TSK-12", taskTitle: "Write brief", boardName: "Design",
                                                   startedAt: Date(timeIntervalSince1970: 1_760_000_000))))
        #expect(BridgeMessage(body: ["type": "timer", "state": "stopped", "taskKey": "TSK-12"]) == .timerStopped(taskKey: "TSK-12"))
        #expect(BridgeMessage(body: ["type": "badge", "count": NSNumber(value: 3)] as [String: Any]) == .badge(3))
        #expect(BridgeMessage(body: ["type": "badge", "count": NSNumber(value: -2)] as [String: Any]) == .badge(0))
        #expect(BridgeMessage(body: #"{"type":"unlinked"}"#) == .unlinked)
    }

    @Test func scripts() {
        let s = NativeBridge.bootstrapScript(platform: .ios, deviceId: "D-1", deviceName: "Priya's \"iPhone\"", linkedWorkspaceId: nil)
        #expect(s.hasPrefix("window.TaskeniNative = Object.freeze({"))
        #expect(s.contains(#""platform":"ios""#))
        #expect(s.contains(#""linkedWorkspaceId":null"#))
        #expect(s.contains(#"Priya's \"iPhone\""#))
        #expect(NativeBridge.userAgentSuffix(.macos) == " TaskeniApp/1.0 (macOS)")
        #expect(NativeBridge.userAgentSuffix(.ios) == " TaskeniApp/1.0 (iOS)")
        #expect(NativeBridge.eventScript(.stopTimer(taskKey: "TSK-1")) ==
                #"window.dispatchEvent(new CustomEvent("taskeni-native", { detail: {"taskKey":"TSK-1","type":"stopTimer"} }));"#)
        #expect(NativeBridge.eventScript(.requestLink).contains(#"{"type":"requestLink"}"#))
    }

    @Test func parsesMacShellMessages() {
        let boards = BridgeMessage(body: ["type": "boards", "workspaceId": "ws_1", "boards": [
            ["id": "b_1", "name": " Design "], ["id": "", "name": "No id"], ["id": "b_2"], ["id": "b_3", "name": "Launch"],
        ]] as [String: Any])
        #expect(boards == .boards(workspaceId: "ws_1", [BoardRef(id: "b_1", name: "Design"), BoardRef(id: "b_3", name: "Launch")]))
        #expect(BridgeMessage(body: ["type": "boards"]) == nil)
        let colored = BridgeMessage(body: ["type": "boards", "boards": [
            ["id": "b_1", "name": "Design", "color": "#fec8c7"], ["id": "b_2", "name": "Ops", "color": "red"],
        ]] as [String: Any])
        #expect(colored == .boards(workspaceId: nil, [BoardRef(id: "b_1", name: "Design", colorHex: "#FEC8C7"), BoardRef(id: "b_2", name: "Ops")]))
        let sectioned = BridgeMessage(body: ["type": "boards", "boards": [
            ["id": "b_1", "name": "Design", "section": "Starred"], ["id": "b_2", "name": "Ops", "section": " Marketing "],
            ["id": "b_1", "name": "Design", "section": "Marketing"], ["id": "b_3", "name": "Launch", "section": "Boards"],
        ]] as [String: Any])
        guard case .boards(_, let list)? = sectioned else { Issue.record("no boards"); return }
        #expect(list.map(\.section) == ["Starred", "Marketing", "Marketing", "Boards"])
        #expect(BoardRef.grouped(list).map(\.title) == ["Starred", "Marketing", "Boards"])
        #expect(BoardRef.grouped(list)[1].boards.map(\.id) == ["b_2", "b_1"])
        // One section (or none) needs no headers.
        #expect(BoardRef.grouped([BoardRef(id: "a", name: "A", section: "Boards"), BoardRef(id: "b", name: "B", section: "Boards")]).map(\.title) == [nil])
        #expect(BoardRef.grouped([BoardRef(id: "a", name: "A")]).count == 1)
        #expect(BoardRef.grouped([]).isEmpty)
        #expect(BridgeMessage(body: ["type": "shell", "version": NSNumber(value: 1)] as [String: Any]) == .shell(version: 1))
        #expect(BridgeMessage(body: ["type": "shell"]) == .shell(version: 1))
        #expect(BridgeMessage(body: #"{"type":"windowDrag"}"#) == .windowDrag)
        #expect(BridgeMessage(body: ["type": "titlebarDoubleClick"]) == .titlebarDoubleClick)
    }

    /// The iOS web-view shell sends its own version and feature list (docs/CROSS_PLATFORM.md).
    @Test func shellVersionAndFeatures() {
        let s = NativeBridge.bootstrapScript(platform: .ios, deviceId: "d", deviceName: "Phone", linkedWorkspaceId: nil,
                                             shellVersion: "1.3.07", features: ["oauth", "oauthRedirect", "appleNative"])
        #expect(s.contains(#""version":"1.3.07""#))
        #expect(s.contains(#""features":["oauth","oauthRedirect","appleNative"]"#))
        #expect(NativeBridge.bootstrapScript(platform: .macos, deviceId: "d", deviceName: "Mac", linkedWorkspaceId: nil)
            .contains(#""version":"\#(NativeBridge.version)""#))
    }

    /// The iPhone/iPad native frame (docs/IOS_HYBRID_PLAN.md): the page hides its own navigation
    /// and starts the engine for the native screens.
    @Test func nativeFrame() {
        let s = NativeBridge.bootstrapScript(platform: .ios, deviceId: "d", deviceName: "Phone", linkedWorkspaceId: nil, frame: true)
        #expect(s.contains(#""frame":true"#))
        #expect(s.contains(#"setAttribute("data-native-frame", "")"#))
        #expect(s.contains(#"setAttribute("data-native-embed", "")"#))
        let plain = NativeBridge.bootstrapScript(platform: .ios, deviceId: "d", deviceName: "Phone", linkedWorkspaceId: nil)
        #expect(!plain.contains("frame"))
    }

    @Test func macScripts() {
        let mac = NativeBridge.bootstrapScript(platform: .macos, deviceId: "d", deviceName: "Mac", linkedWorkspaceId: "ws_1")
        #expect(mac.contains(#"setAttribute("data-shell", "mac")"#))
        #expect(mac.contains(#""features":["oauth"]"#))
        #expect(NativeBridge.bootstrapScript(platform: .ios, deviceId: "d", deviceName: "Phone", linkedWorkspaceId: nil).contains(#""features":["oauth","appleNative"]"#))
        let nonce = String(repeating: "ab", count: 32)
        #expect(BridgeMessage(body: ["type": "appleSignIn", "nonce": nonce]) == .appleSignIn(nonce: nonce))
        #expect(BridgeMessage(body: ["type": "appleSignIn", "nonce": "short"]) == nil)
        #expect(NativeBridge.eventScript(.appleCredential(identityToken: "t", name: "Ann Lee")).contains(#"{"identityToken":"t","name":"Ann Lee","type":"appleCredential"}"#))
        #expect(!NativeBridge.bootstrapScript(platform: .ios, deviceId: "d", deviceName: "Phone", linkedWorkspaceId: nil).contains("data-shell"))
        #expect(NativeBridge.eventScript(.navigate(path: "/b/b_1?view=list")).contains(#"{"path":"\/b\/b_1?view=list","type":"navigate"}"#))
        #expect(NativeBridge.eventScript(.fullscreen(true)).contains(#"{"on":true,"type":"fullscreen"}"#))
        #expect(NativeBridge.eventScript(.titlebar(inset: false)).contains(#"{"inset":false,"type":"titlebar"}"#))
        #expect(NativeBridge.eventScript(.titlebar(inset: true, buttonsRight: 84)).contains(#"{"buttonsRight":84,"inset":true,"type":"titlebar"}"#))
        let handled = NativeBridge.handledEventScript(.newTask)
        #expect(handled.contains(#"var d={"type":"newTask"}"#))
        #expect(handled.hasSuffix("return d.handled===true;})()"))
    }

    @Test func oauthHandoff() {
        let app = URL(string: "https://app.taskeni.app")!
        let backend = URL(string: "https://x.convex.site/api/auth/signin/google?code=v1&redirectTo=%2Foauth%2Fdone")!
        #expect(OAuthHandoff.isStart(backend))
        #expect(!OAuthHandoff.isStart(URL(string: "https://x.convex.site/api/v1/home")!))
        let start = OAuthHandoff.startURL(for: backend, appURL: app).absoluteString
        #expect(start.hasPrefix("https://app.taskeni.app/oauth/start?u=https%3A%2F%2Fx%2Econvex%2Esite%2Fapi%2Fauth%2Fsignin%2Fgoogle%3Fcode%3Dv1%26"))
        let back = OAuthHandoff.returnURL(from: URL(string: "taskeni://auth-callback?path=%2Fsignin%3Fnext%3D%252Fb%252Fx&code=abc")!, appURL: app)
        #expect(back?.absoluteString == "https://app.taskeni.app/signin?next=/b/x&code=abc")
        // Another origin, a protocol-relative path or no code never leave the app's origin / do nothing.
        #expect(OAuthHandoff.returnURL(from: URL(string: "taskeni://auth-callback?path=%2F%2Fevil.com&code=abc")!, appURL: app)?.absoluteString == "https://app.taskeni.app/signin?code=abc")
        #expect(OAuthHandoff.returnURL(from: URL(string: "taskeni://auth-callback?path=https%3A%2F%2Fevil.com&code=abc")!, appURL: app)?.host == "app.taskeni.app")
        #expect(OAuthHandoff.returnURL(from: URL(string: "taskeni://auth-callback?path=%2Fsignin")!, appURL: app) == nil)
        #expect(OAuthHandoff.returnURL(from: URL(string: "taskeni://open?path=%2Fsignin&code=abc")!, appURL: app) == nil)
    }

    @Test func boardStyle() {
        // The same fallback colours as src/shared/boardColors.ts (values from fallbackBoardColor).
        #expect(BoardStyle.hex(nil, id: "b_1") == "#CBD5FF")
        #expect(BoardStyle.hex(nil, id: "board_abc") == "#C1D9FF")
        #expect(BoardStyle.hex(nil, id: "b_ünï") == "#CBD5FF")
        #expect(BoardStyle.hex(nil, id: "k57x9q2") == "#A6E1FE")
        // The server's colour wins; then the stored key; junk falls through.
        #expect(BoardStyle.hex("#b9e7ae", key: "sky", id: "b_1") == "#B9E7AE")
        #expect(BoardStyle.hex(nil, key: "sky", id: "b_1") == "#8EE7FC")
        #expect(BoardStyle.hex("red", key: "nope", id: "b_1") == "#CBD5FF")
        #expect(BoardStyle.symbol("megaphone") == "megaphone")
        #expect(BoardStyle.symbol(nil) == BoardStyle.symbol("columns-3"))
        #expect(BoardStyle.symbol("unknown-icon") == BoardStyle.symbol("columns-3"))
        let decoded = try? JSONDecoder.taskeniTest.decode(HomeData.BoardGlance.self, from: Data(##"{"id":"b","name":"B","icon":"rocket","private":false,"starred":true,"open":1,"done":0,"overdue":0,"color":"mint","color_hex":"#A8EABD"}"##.utf8))
        #expect(decoded?.colorHex == "#A8EABD")
    }

    @Test func pushPayload() {
        let info: [AnyHashable: Any] = ["aps": ["category": "TASK"], "path": "/b/b_1/t/t_1", "taskKey": "TSK-12"]
        #expect(PushPayload.path(from: info) == "/b/b_1/t/t_1")
        #expect(PushPayload.taskKey(from: info) == "TSK-12")
        #expect(PushPayload.path(from: ["path": "//evil.example"]) == nil)
        #expect(PushPayload.path(from: ["path": "https://evil.example"]) == nil)
    }
}

@Suite("Server config and links")
struct ServerConfigTests {
    @Test func internalHostsAndRoutes() {
        let p = ServerConfig.production
        #expect(p.isInternal(URL(string: "https://app.taskeni.app/b/x")!))
        #expect(p.isInternal(URL(string: "https://intent-heron-742.convex.site/f/abc")!))
        #expect(!p.isInternal(URL(string: "https://github.com/x")!))
        #expect(p.isInternal(URL(string: "blob:https://app.taskeni.app/123")!))
        #expect(p.taskURL(boardId: "b_1", taskId: "t_1").absoluteString == "https://app.taskeni.app/b/b_1/t/t_1")
        #expect(ServerConfig.localDev.isInternal(URL(string: "http://127.0.0.1:3100/")!))
        #expect(p.isAppOrigin(URL(string: "https://app.taskeni.app:443/settings")!))
        #expect(!p.isAppOrigin(URL(string: "https://evil.example/")!))
        #expect(ServerConfig.parseBaseURL("app.example.com/")?.absoluteString == "https://app.example.com")
        #expect(ServerConfig.parseBaseURL("ftp://x") == nil)
    }

    @Test func linkStoresAPIBaseForOrigin() throws {
        let defaults = UserDefaults(suiteName: "taskeni-tests-\(UUID().uuidString)")!
        let prefs = Preferences(defaults: defaults)
        let info = LinkInfo(apiBase: URL(string: "https://other.convex.site")!, workspaceId: "ws_1", workspaceName: "Airly", userName: "Priya")
        prefs.setLink(info, for: ServerConfig.production.appURL)
        #expect(prefs.server.apiURL.absoluteString == "https://other.convex.site")
        #expect(prefs.linkInfo(for: ServerConfig.production.appURL)?.workspaceName == "Airly")
        prefs.serverMode = .local
        #expect(prefs.server.apiURL == ServerConfig.localDev.apiURL)
    }

    @Test func deepLinksRoundTrip() {
        for link in [DeepLink.addTask(title: "Read this & that", description: "https://x.com/?a=1"), .openTask("TSK-4"), .openPath("/b/1/t/2"), .quickAdd] {
            #expect(DeepLink(url: link.url) == link)
        }
        #expect(DeepLink(url: URL(string: "taskeni://open?path=//evil")!) == nil)
        #expect(DeepLink(url: URL(string: "https://x.com")!) == nil)
    }

    @Test func sharedContentDrafts() {
        let a = SharedContent.draft(title: "Great article", text: nil, url: URL(string: "https://x.com/a"))
        #expect(a.title == "Great article")
        #expect(a.description == "https://x.com/a")
        let b = SharedContent.draft(title: nil, text: "\nFirst line\nmore detail", url: nil)
        #expect(b.title == "First line")
        #expect(b.description == "more detail")
        let c = SharedContent.draft(title: nil, text: nil, url: URL(string: "https://example.com/x"))
        #expect(c.title == "Read example.com")
    }
}

@Suite("Offline queue")
struct OfflineQueueTests {
    private let owner = QueueOwner(apiBase: URL(string: "https://x.convex.site")!, userID: "u1", workspaceID: "ws1")
    private func tempURL() -> URL {
        FileManager.default.temporaryDirectory.appendingPathComponent("taskeni-queue-\(UUID().uuidString).json")
    }

    private let task = """
    {"id":"t_1","key":"TSK-7","title":"Ship","board":"B","board_id":"b_1","list":"","list_id":"l","assignees":[],"priority":"none","labels":[],"due_date":null,"due_time":null,"done":false}
    """

    @Test func accountWorkspaceAndServerQueuesStaySeparate() async throws {
        let url = tempURL()
        let q = OfflineQueue(fileURL: url)
        let otherUser = QueueOwner(apiBase: owner.apiBase, userID: "u2", workspaceID: owner.workspaceID)
        let otherWorkspace = QueueOwner(apiBase: owner.apiBase, userID: owner.userID, workspaceID: "ws2")
        let otherServer = QueueOwner(apiBase: URL(string: "https://other.convex.site")!, userID: owner.userID, workspaceID: owner.workspaceID)
        for account in [owner, otherUser, otherWorkspace, otherServer] {
            try await q.enqueue("Private draft", boardID: "b_1", boardName: nil, owner: account)
        }
        let reopened = OfflineQueue(fileURL: url)
        #expect(await reopened.all(for: otherUser).count == 1)
        let mock = MockTransport()
        mock.responses = [(201, task, [:])]
        let api = TaskeniAPI(baseURL: owner.apiBase, token: "tk_renewed") { try await mock($0) }
        let result = await reopened.flush(using: api, owner: owner)
        #expect(result.created.count == 1)
        #expect(mock.requests.count == 1)
        #expect(await reopened.all().count == 3)
        #expect(await reopened.all(for: otherUser).count == 1)
        let wrongServer = await reopened.flush(using: api, owner: otherServer)
        #expect(wrongServer.stoppedBy == .invalidURL)
        #expect(mock.requests.count == 1)
    }

    @Test func legacyDraftsSurviveUpgradeButRequireExplicitRecovery() async throws {
        let url = tempURL()
        let legacy = PendingTask(line: "Ship", boardID: "b_1", boardName: nil, parsedOn: "2026-11-15")
        // Optional owner is omitted, exactly as in the previous app version's JSON.
        try JSONEncoder().encode([legacy]).write(to: url)
        let q = OfflineQueue(fileURL: url)
        let mock = MockTransport()
        mock.responses = [(201, task, [:])]
        let api = TaskeniAPI(baseURL: owner.apiBase, token: "tk_abc") { try await mock($0) }
        _ = await q.flush(using: api, owner: owner)
        #expect(mock.requests.isEmpty)
        #expect(await q.all(for: owner).isEmpty)
        #expect(await q.all(for: owner, includeLegacy: true).first?.line == "Ship")
        await q.recoverLegacy(legacy.id, for: owner)
        #expect(await OfflineQueue(fileURL: url).all(for: owner).count == 1)
        _ = await q.flush(using: api, owner: owner)
        #expect(mock.requests.count == 1)
        #expect(await q.all().isEmpty)
    }

    @Test func failedDiskWriteNeverClaimsTheDraftWasSaved() async throws {
        let parent = tempURL()
        try Data("not a directory".utf8).write(to: parent)
        let q = OfflineQueue(fileURL: parent.appendingPathComponent("queue.json"))
        do {
            try await q.enqueue("Keep in editor", boardID: "b_1", boardName: nil, owner: owner)
            Issue.record("An unwritable queue must report the failure")
        } catch {
            #expect(await q.all().isEmpty)
        }
    }

    @Test func queuedTaskKeepsTheKeyOfTheCreateThatTimedOut() async throws {
        let q = OfflineQueue(fileURL: tempURL())
        let key = UUID()
        try await q.enqueue("Ship", boardID: "b_1", boardName: nil, owner: owner, id: key)
        // Queuing the same create twice keeps one item.
        try await q.enqueue("Ship", boardID: "b_1", boardName: nil, owner: owner, id: key)
        #expect(await q.all().count == 1)
        let mock = MockTransport()
        mock.responses = [(201, task, [:])]
        let api = TaskeniAPI(baseURL: URL(string: "https://x.convex.site")!, token: "tk_abc") { try await mock($0) }
        _ = await q.flush(using: api, owner: owner)
        let body = try JSONSerialization.jsonObject(with: mock.requests[0].httpBody!) as? [String: Any]
        #expect(body?["client_key"] as? String == key.uuidString)
    }

    @Test func persistsAndFlushes() async throws {
        let url = tempURL()
        let q = OfflineQueue(fileURL: url)
        try await q.enqueue("Ship tomorrow", boardID: "b_1", boardName: "B", owner: owner, today: "2026-10-14")
        try await q.enqueue("Call vendor", boardID: "b_1", boardName: "B", owner: owner, today: "2026-10-14")
        // A second instance reads the same file.
        let reopened = OfflineQueue(fileURL: url)
        #expect(await reopened.all().count == 2)
        #expect(await reopened.all().first?.title == "Ship")

        let mock = MockTransport()
        mock.responses = [(201, task, [:]), (201, task, [:])]
        let api = TaskeniAPI(baseURL: URL(string: "https://x.convex.site")!, token: "tk_abc") { try await mock($0) }
        let result = await reopened.flush(using: api, owner: owner)
        #expect(result.created.count == 2)
        #expect(result.remaining == 0)
        // "tomorrow" is relative to the day it was typed.
        let body = try JSONSerialization.jsonObject(with: mock.requests[0].httpBody!) as? [String: Any]
        #expect(body?["due_date"] as? String == "2026-10-15")
    }

    @Test func stopsWhenOfflineAndMarksRefusals() async throws {
        let q = OfflineQueue(fileURL: tempURL())
        try await q.enqueue("A", boardID: "b_1", boardName: nil, owner: owner)
        try await q.enqueue("B", boardID: "gone", boardName: nil, owner: owner)

        let offline = MockTransport()
        offline.error = URLError(.notConnectedToInternet)
        let api1 = TaskeniAPI(baseURL: URL(string: "https://x.convex.site")!, token: "tk_abc") { try await offline($0) }
        let r1 = await q.flush(using: api1, owner: owner)
        #expect(r1.stoppedBy == .offline)
        #expect(r1.remaining == 2)
        #expect(offline.requests.count == 1)

        let mock = MockTransport()
        mock.responses = [(201, task, [:]), (404, #"{"error":{"message":"No board gone."}}"#, [:])]
        let api2 = TaskeniAPI(baseURL: URL(string: "https://x.convex.site")!, token: "tk_abc") { try await mock($0) }
        let r2 = await q.flush(using: api2, owner: owner)
        #expect(r2.created.count == 1)
        #expect(r2.failed == 1)
        let left = await q.all()
        #expect(left.count == 1)
        #expect(left.first?.failure == "No board gone.")
    }

    @Test func overlappingFlushesSendEachTaskOnce() async throws {
        // Coming back online and becoming active both flush; the second must not resend.
        let q = OfflineQueue(fileURL: tempURL())
        try await q.enqueue("Ship", boardID: "b_1", boardName: nil, owner: owner)
        let mock = MockTransport()
        mock.responses = [(201, task, [:]), (201, task, [:])]
        let api = TaskeniAPI(baseURL: URL(string: "https://x.convex.site")!, token: "tk_abc") { r in
            try await Task.sleep(for: .milliseconds(300))
            return try await mock(r)
        }
        let first = Task { await q.flush(using: api, owner: owner) }
        try await Task.sleep(for: .milliseconds(50))
        let second = await q.flush(using: api, owner: owner)
        let firstResult = await first.value
        #expect(firstResult.created.count + second.created.count == 1)
        #expect(mock.requests.count == 1)
        #expect(await q.all().isEmpty)
    }

    @Test func flushPicksUpItemsAddedWhileSending() async throws {
        let q = OfflineQueue(fileURL: tempURL())
        try await q.enqueue("Ship", boardID: "b_1", boardName: nil, owner: owner)
        let mock = MockTransport()
        mock.responses = [(201, task, [:]), (201, task, [:])]
        let api = TaskeniAPI(baseURL: URL(string: "https://x.convex.site")!, token: "tk_abc") { r in
            try await Task.sleep(for: .milliseconds(200))
            return try await mock(r)
        }
        let flushing = Task { await q.flush(using: api, owner: owner) }
        try await Task.sleep(for: .milliseconds(50))
        try await q.enqueue("Call vendor", boardID: "b_1", boardName: nil, owner: owner)
        let result = await flushing.value
        #expect(result.created.count == 2)
        #expect(mock.requests.count == 2)
        #expect(await q.all().isEmpty)
    }
}

extension JSONDecoder {
    static var taskeniTest: JSONDecoder {
        let d = JSONDecoder()
        d.keyDecodingStrategy = .convertFromSnakeCase
        return d
    }
}

#if canImport(AppKit)
import AppKit
@Test func boardSymbolsExist() {
    for name in ["columns-3", "layout-grid", "list", "table-2", "calendar", "calendar-days", "clock", "repeat", "star", "flag", "folder", "inbox", "tag", "users", "user", "house", "settings", "sliders-horizontal", "message-square", "paperclip", "link", "lock", "eye", "bell", "search", "pencil", "copy", "upload", "download", "circle-check", "palette", "calculator", "megaphone", "briefcase", "code", "rocket", "shopping-cart", "headphones", "graduation-cap", "chart-column"] {
        #expect(NSImage(systemSymbolName: BoardStyle.symbol(name), accessibilityDescription: nil) != nil, "\(name) → \(BoardStyle.symbol(name))")
    }
}
#endif
