import Foundation
import Testing
@testable import TaskeniShell

/// The native frame's plumbing (docs/IOS_HYBRID_PLAN.md): the bundled app's files, the engine's
/// messages (the JSON src/app-view/features/nativeEngine.js sends) and where links go.
@Suite("Bundled web app")
struct AppSchemeTests {
    private func bundle() throws -> URL {
        let root = FileManager.default.temporaryDirectory.appendingPathComponent("WebApp-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: root.appendingPathComponent("assets"), withIntermediateDirectories: true)
        try Data("<html>".utf8).write(to: root.appendingPathComponent("index.html"))
        try Data("404".utf8).write(to: root.appendingPathComponent("offline.html"))
        try Data("js".utf8).write(to: root.appendingPathComponent("assets/index-abc.js"))
        return root.standardizedFileURL
    }

    @Test func appRoutesGetTheApp() throws {
        let root = try bundle()
        for path in ["/", "/home", "/b/b_1/t/t_2", "/signin", "/settings/profile"] {
            let (file, status) = AppScheme.file(for: URL(string: "taskeni-app://app\(path)")!, in: root)
            #expect(file.lastPathComponent == "index.html", "\(path)")
            #expect(status == 200)
        }
    }

    @Test func filesAreServedAndMissingAssetsAre404() throws {
        let root = try bundle()
        let (js, ok) = AppScheme.file(for: URL(string: "taskeni-app://app/assets/index-abc.js")!, in: root)
        #expect(js.lastPathComponent == "index-abc.js")
        #expect(ok == 200)
        let (missing, status) = AppScheme.file(for: URL(string: "taskeni-app://app/assets/index-old.js")!, in: root)
        #expect(missing.lastPathComponent == "offline.html")
        #expect(status == 404)
    }

    @Test func nothingOutsideTheBundle() throws {
        let root = try bundle()
        let (file, _) = AppScheme.file(for: URL(string: "taskeni-app://app/..%2F..%2Fetc%2Fpasswd")!, in: root)
        #expect(file.path.hasPrefix(root.path))
    }
}

@MainActor
@Suite("Engine messages")
struct EngineTests {
    private func send(_ engine: Engine, _ json: String) { engine.receive(Data(json.utf8)) }

    @Test func readyAndOnboarding() {
        let engine = Engine()
        send(engine, ###"{"type":"ready","version":1,"onboarding":true,"me":{"id":"u","name":"Dana Fisk","initials":"DF","avatar":null},"workspace":{"id":"ws","name":"Airly"}}"###)
        #expect(!engine.isReady)
        #expect(engine.onboarding)
        send(engine, ###"{"type":"ready","version":1,"onboarding":false,"me":{"id":"u","name":"Dana Fisk","initials":"DF","avatar":null},"workspace":{"id":"ws","name":"Airly"}}"###)
        #expect(engine.isReady)
        #expect(engine.me?.name == "Dana Fisk")
        #expect(engine.workspace?.name == "Airly")
        send(engine, ###"{"type":"gone"}"###)
        #expect(!engine.isReady)
    }

    @Test func decodesTheLists() {
        let engine = Engine()
        let row = ###"{"id":"t_1","key":"TSK-1","title":"Fix the redirect","boardId":"b_1","boardName":"Launch","boardColor":"#A8EABD","listName":"To do","due":"2026-12-01","dueLabel":"2 days late","dueStatus":"overdue","done":false,"priority":null,"assignees":[{"id":"u","name":"Dana Fisk","initials":"DF","avatar":null}],"path":"/b/b_1/t/t_1"}"###
        send(engine, ###"{"type":"update","name":"home","data":{"greeting":"Good morning, Dana","date":"2026-12-03","counts":{"open":4,"overdue":1,"today":1,"unread":2},"overdue":[\###(row)],"dueToday":[],"upcoming":[],"boards":[{"id":"b_1","name":"Launch","color":"#A8EABD","icon":"rocket","open":3}]}}"###)
        #expect(engine.home?.counts.unread == 2)
        #expect(engine.home?.overdue.first?.dueStatus == "overdue")
        #expect(engine.home?.boards.first?.open == 3)
        send(engine, ###"{"type":"update","name":"my","data":{"count":1,"sections":[{"id":"overdue","title":"Overdue","rows":[\###(row)]}]}}"###)
        #expect(engine.myTasks?.sections.first?.rows.first?.path == "/b/b_1/t/t_1")
        send(engine, ###"{"type":"update","name":"inbox","data":{"tab":"activity","unread":1,"cards":[{"key":"t_1","taskId":"t_1","title":"Fix the redirect","board":{"id":"b_1","name":"Launch","color":"#A8EABD","icon":"rocket"},"kind":"mention","verb":"mentioned you","text":null,"actor":{"id":"p","name":"Priya Nair","initials":"PN","avatar":"https://example.com/p.png"},"at":1764700000000,"count":2,"unread":true,"archived":false,"done":false,"path":"/b/b_1/t/t_1","ids":["n_1","n_2"]}]}}"###)
        #expect(engine.inbox?.cards.first?.ids == ["n_1", "n_2"])
        send(engine, ###"{"type":"update","name":"boards","data":{"workspace":"Airly","sections":[{"id":"starred","title":"Starred","boards":[{"id":"b_2","name":"Design","color":"#B9E7AE","icon":"pen","open":0,"starred":true,"private":true}]}]}}"###)
        #expect(engine.boards?.sections.first?.boards.first?.isPrivate == true)
        send(engine, ###"{"type":"update","name":"keni","data":{"available":true,"enabled":true,"exhausted":false,"canManage":true,"threadId":null,"loading":false,"messages":[{"id":"m","role":"assistant","text":"Done.","at":1764700000000,"changes":[{"index":0,"line":"Move TSK-1 to Monday","state":"proposed","note":null,"warn":null}]}]}}"###)
        #expect(engine.keni?.messages.first?.proposed.count == 1)
        // An update the app can't read empties that list (it shows loading) instead of crashing.
        send(engine, ###"{"type":"update","name":"home","data":{"nope":1}}"###)
        #expect(engine.home == nil)
    }

    /// The last lists are saved, shown at the next launch before the page is up, and gone on sign-out.
    @Test func launchSnapshot() {
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent("EngineSnapshot-\(UUID().uuidString)", isDirectory: true)
        let first = Engine()
        first.snapshotDirectory = dir
        send(first, ###"{"type":"ready","onboarding":false,"me":{"id":"u","name":"Dana Fisk","initials":"DF","avatar":null},"workspace":{"id":"ws","name":"Airly"}}"###)
        send(first, ###"{"type":"update","name":"home","data":{"greeting":"Good morning, Dana","date":"2026-12-03","counts":{"open":1,"overdue":0,"today":1,"unread":0},"overdue":[],"dueToday":[],"upcoming":[],"boards":[]}}"###)
        send(first, ###"{"type":"update","name":"inbox","data":{"tab":"mentions","unread":0,"cards":[]}}"###)
        #expect(first.isLive)

        let next = Engine()
        next.snapshotDirectory = dir
        #expect(next.restoreSnapshot())
        #expect(next.isReady)
        #expect(!next.isLive, "shown from the snapshot until the page says ready")
        #expect(next.home?.counts.today == 1)
        #expect(next.me?.name == "Dana Fisk")
        #expect(next.inbox == nil, "only the Activity tab is kept")

        // The page asks to sign in: the saved lists go.
        next.pageIsSignedOut()
        #expect(!next.isReady)
        let after = Engine()
        after.snapshotDirectory = dir
        #expect(!after.restoreSnapshot())
    }

    @Test func homeFeedsTheWidgets() {
        let engine = Engine()
        var got: HomeFeed?
        engine.onHome = { got = $0 }
        send(engine, ###"{"type":"update","name":"home","data":{"greeting":"Hi","date":"2026-12-03","counts":{"open":0,"overdue":0,"today":0,"unread":0},"overdue":[],"dueToday":[],"upcoming":[],"boards":[]}}"###)
        #expect(got?.date == "2026-12-03")
    }

    @Test func pageAndNavigate() {
        let engine = Engine()
        var asked: String?
        engine.onNavigate = { asked = $0 }
        send(engine, ###"{"type":"page","path":"/b/b_1","title":"Launch","route":"board"}"###)
        #expect(engine.page == PageInfo(path: "/b/b_1", title: "Launch", route: "board"))
        send(engine, ###"{"type":"navigate","path":"/inbox"}"###)
        #expect(asked == "/inbox")
    }
}

@MainActor
@Suite("Navigation")
struct NavigatorTests {
    @Test func nativeRoutes() {
        #expect(AppTab(nativePath: "/home") == .home)
        #expect(AppTab(nativePath: "/") == .home)
        #expect(AppTab(nativePath: "/my") == .my)
        #expect(AppTab(nativePath: "/inbox?x=1") == .inbox)
        #expect(AppTab(nativePath: "/boards") == .boards)
        #expect(AppTab(nativePath: "/search") == .search)
        #expect(AppTab(nativePath: "/b/b_1") == nil)
        #expect(AppTab(nativePath: "/settings/profile") == nil)
    }

    @Test func openPushesWebPagesAndSwitchesTabs() {
        let nav = Navigator()
        nav.open("/b/b_1/t/t_1")
        #expect(nav.tab == .home)
        #expect(nav.paths[.home] == ["/b/b_1/t/t_1"])
        nav.open("/b/b_1/t/t_1")
        #expect(nav.paths[.home] == ["/b/b_1/t/t_1"], "the same page twice stays one screen")
        nav.open("/inbox")
        #expect(nav.tab == .inbox)
        #expect(nav.paths[.inbox] == [])
        nav.tab = .board("b_1")
        nav.open("/b/b_1")
        #expect(nav.paths[.board("b_1")] == [], "a board's sidebar tab shows it at its root")
    }
}
