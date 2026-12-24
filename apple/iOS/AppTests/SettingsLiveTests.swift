import CryptoKit
import Foundation
import TaskeniKit
import Testing
@testable import TaskeniApp

/// The settings, member and onboarding calls against the Convex backend on this Mac (see
/// LiveBackendTests). Only with TEST_RUNNER_TASKENI_LIVE=1, only 127.0.0.1, only throwaway accounts.
@Suite(.serialized, .enabled(if: ProcessInfo.processInfo.environment["TASKENI_LIVE"] == "1"))
@MainActor
struct SettingsLiveTests {
    private struct Person { let auth: NativeAuth, email: String, password: String, engine: Engine, workspace: String }
    private let server = ServerConfig.localDev

    private func wait(_ what: Comment, seconds: Double = 15, _ until: () -> Bool) async throws {
        let end = Date().addingTimeInterval(seconds)
        while !until() {
            if Date() > end { Issue.record("Timed out: \(what)"); throw CancellationError() }
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    private func engine(_ token: String) -> Engine {
        Engine(http: KitClient(server: server, deviceToken: token), deploymentURL: KitClient.cloudURL(for: server.apiURL).absoluteString,
               storage: FileManager.default.temporaryDirectory.appendingPathComponent("live-" + UUID().uuidString))
    }

    /// Signs up, goes through onboarding's own steps, links the device and opens the app's engine.
    private func newPerson(_ name: String, finishSetup: Bool = true) async throws -> Person {
        let auth = NativeAuth(server: server)
        let email = "\(name.lowercased())-\(UUID().uuidString.prefix(8).lowercased())@taskeni.test", password = "Local-\(UUID().uuidString.prefix(12))7a"
        guard case .ready(let spaces, _, let onboarding, _) = try await auth.signUp(name: name, email: email, password: password) else { throw CancellationError() }
        #expect(spaces.isEmpty && onboarding)
        let ws = UID.make("ws")
        let me = try await auth.run("query", "app:bootstrap")["userId"].string ?? ""
        try await auth.run("mutation", "sync:apply", ["ops": .array(OnboardingFlow.newWorkspaceOps(me: me, name: name + " Test", title: "Tester", workspace: ws, called: name + "'s team").map(\.json))])
        let link = try await auth.link(workspace: ws, deviceId: "ios-" + UUID().uuidString.lowercased(), deviceName: "Test", platform: "ios")
        let e = engine(link.token)
        await e.start()
        try await wait("\(name)'s data") { e.phase == .ready && e.settledParts != nil && e.state.workspace != nil }
        #expect(OnboardingFlow.currentStep(e.state) == 3)
        #expect(e.state.me.string("name") == name + " Test" && e.state.me.string("title") == "Tester")
        if finishSetup {
            e.edit { $0.onboarding = .null }
            try await settle(e)
        }
        return Person(auth: auth, email: email, password: password, engine: e, workspace: ws)
    }

    private func settle(_ e: Engine) async throws {
        try await wait("edits to be saved") { e.pendingCount == 0 }
        #expect(e.rejected == nil, "\(e.rejected ?? "")")
    }

    private func refused(_ work: () async throws -> JSONValue) async -> String {
        do { _ = try await work(); return "" } catch { return Engine.errorText(error) }
    }

    /// The authenticator app's side: RFC 6238 with SHA-1, 30 seconds, 6 digits.
    private func totp(_ secret: String, step: Int = 0) -> String {
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ234567")
        var bits = 0, value = 0, key = Data()
        for c in secret {
            guard let v = alphabet.firstIndex(of: c) else { continue }
            value = (value << 5 | v) & 0xFFFF
            bits += 5
            if bits >= 8 { key.append(UInt8(value >> (bits - 8) & 255)); bits -= 8 }
        }
        var counter = UInt64(Date().timeIntervalSince1970 / 30 + Double(step)).bigEndian
        let h = Array(HMAC<Insecure.SHA1>.authenticationCode(for: Data(bytes: &counter, count: 8), using: SymmetricKey(data: key)))
        let o = Int(h[19] & 15)
        let n = (Int(h[o] & 127) << 24 | Int(h[o + 1]) << 16 | Int(h[o + 2]) << 8 | Int(h[o + 3])) % 1_000_000
        return String(repeating: "0", count: 6 - String(n).count) + String(n)
    }

    @Test func profileWorkspaceAndPreferencesAreSaved() async throws {
        let p = try await newPerson("Dana"), e = p.engine, toasts = Toasts()
        #expect(e.saveProfile(name: "Dana Fisk", title: "Lead", timezone: "Asia/Dhaka", toasts: toasts))
        #expect(!e.saveProfile(name: "  ", toasts: toasts))
        #expect(e.saveWorkspace(name: "northlight", timezone: "UTC", visibility: "private", toasts: toasts))
        e.setNotifyPref("comments", false)
        e.setPref("email", "off")
        e.setPicture(.user(e.state.userId), "data:image/jpeg;base64,AAAA")
        try await settle(e)
        let boot = try await e.query("app:bootstrap")
        let me = boot["users"][e.state.userId]
        #expect(me["name"].string == "Dana Fisk" && me["timezone"].string == "Asia/Dhaka" && me["avatar"].string?.hasPrefix("data:") == true)
        #expect(boot["workspaces"][p.workspace]["name"].string == "northlight" && boot["workspaces"][p.workspace]["defaultVisibility"].string == "private")
        e.setPicture(.user(e.state.userId), nil)
        try await settle(e)
        #expect(try await e.query("app:bootstrap")["users"][e.state.userId]["avatar"].string == nil)
        #expect(try await e.query("app:myPrefs")["notify"]["comments"].bool == false)
        await e.stop()
    }

    @Test func passwordTwoStepAndDeletingTheAccount() async throws {
        let p = try await newPerson("Omar"), e = p.engine
        // Password.
        let next = "Newer-" + UUID().uuidString.prefix(8) + "9z"
        #expect(await refused { try await e.settingsCall(.action, "account:changePassword", ["current": "wrong", "next": .string(next)]) } == "Your current password isn't right.")
        try await e.settingsCall(.action, "account:changePassword", ["current": .string(p.password), "next": .string(next)])
        // Two-step verification.
        let setup = try #require(TwoStepSetup(try await e.settingsCall(.mutation, "account:startTotpSetup")))
        #expect(await refused { try await e.settingsCall(.mutation, "account:confirmTotpSetup", ["code": "000000"]) }.contains("didn't work"))
        let codes = try await e.settingsCall(.mutation, "account:confirmTotpSetup", ["code": .string(totp(setup.secret))])["codes"].array.compactMap(\.string)
        #expect(codes.count == 10)
        try await wait("two-step to show as on") { e.state.account.doc("tfa").bool("enabled") }
        #expect(e.state.account.doc("tfa").int("backupLeft") == 10)
        // Signing in now asks for the code; a backup code works once.
        let again = NativeAuth(server: server)
        guard case .secondStep = try await again.signIn(email: p.email, password: next) else { Issue.record("No second step"); return }
        guard case .ready = try await again.verifySecondStep(codes[0]) else { Issue.record("Backup code refused"); return }
        try await wait("the used backup code") { e.state.account.doc("tfa").int("backupLeft") == 9 }
        let fresh = try await e.settingsCall(.mutation, "account:regenerateBackupCodes")["codes"].array.compactMap(\.string)
        #expect(fresh.count == 10 && Set(fresh).isDisjoint(with: codes))
        try await e.settingsCall(.mutation, "account:disableTotp", ["code": .string(totp(setup.secret))])
        try await wait("two-step to show as off") { !e.state.account.doc("tfa").bool("enabled") }
        try await e.settingsCall(.action, "account:signOutOtherSessions")
        // Deleting.
        #expect(await refused { try await e.settingsCall(.mutation, "account:deleteAccount", ["confirmEmail": "someone@else.test"]) }.contains("doesn't match"))
        try await e.settingsCall(.mutation, "account:deleteAccount", ["confirmEmail": .string(p.email)])
        await #expect(throws: (any Error).self) { _ = try await NativeAuth(server: server).signIn(email: p.email, password: next) }
        await e.stop()
    }

    @Test func invitationsRolesOwnershipAndLeaving() async throws {
        let owner = try await newPerson("Lena"), a = owner.engine, toasts = Toasts()
        let guest = try await newPerson("Sam"), b = guest.engine
        a.invite([guest.email, "nobody@taskeni.test"], role: "member")
        try await settle(a)
        try await wait("the invitation's link") { Engine.workspaceInvitations(a.state).allSatisfy { !$0.string("token").isEmpty } && Engine.workspaceInvitations(a.state).count == 2 }
        // Revoke, then send again: a fresh link.
        let other = try #require(Engine.workspaceInvitations(a.state).first { $0.str("email") == "nobody@taskeni.test" })
        a.revokeInvitation(other.id)
        try await settle(a)
        try await wait("the revoked invitation") { a.state.invitations.first { $0.id == other.id }?.str("status") == "revoked" }
        a.resendInvitation(other.id)
        try await settle(a)
        try await wait("a new link") { let t = a.state.invitations.first { $0.id == other.id }; return t?.str("status") == "pending" && t?.str("token") != other.str("token") }
        // The link's page, without signing in.
        let token = try #require(a.state.invitations.first { $0.id == other.id }?.str("token"))
        let preview = try #require(InvitePreview(try await NativeAuth(server: server).run("query", "account:invitationPreview", ["token": .string(token)])))
        #expect(preview.status == "pending" && preview.workspace == "Lena's team" && preview.inviter == "Lena Test")
        // Email isn't set up here: the app says the mail didn't go, or that it's still trying.
        #expect(["queued", "failed", "sent"].contains(a.state.invitations.first { $0.id == other.id }?.str("emailStatus") ?? ""))
        // Joining from Settings opens the workspace.
        try await wait("the invitation in the other account") { !Engine.myInvitations(b.state).isEmpty }
        let joined = try await b.joinWorkspace(invitationId: Engine.myInvitations(b.state)[0].id)
        #expect(joined == owner.workspace)
        try await wait("the joined workspace") { b.state.workspace?.id == owner.workspace && b.settledParts != nil }
        let sam = b.state.userId
        try await wait("the new member") { a.state.workspace?.strings("memberIds").contains(sam) == true && a.state.users[sam] != nil }
        // The link itself works for whoever holds it, once; then it's used up.
        #expect(try await b.joinWorkspace(token: token) == owner.workspace)
        #expect(InvitePreview(try await NativeAuth(server: server).run("query", "account:invitationPreview", ["token": .string(token)]))?.status == "accepted")
        // Roles.
        a.setRole(sam, "admin", toasts: toasts)
        a.setJobTitle(sam, "Editor")
        try await settle(a)
        try await wait("the role on the other device") { T.roleOf(b.state, sam) == "admin" && b.state.me.string("title") == "Editor" }
        // Ownership there and back out.
        a.transferOwnership(to: sam)
        try await settle(a)
        try await wait("the new owner") { b.state.workspace?.str("ownerId") == sam && T.roleOf(a.state, a.state.userId) == "admin" }
        a.edit { $0.onboarding = .null }
        a.leaveWorkspace(owner.workspace)
        try await settle(a)
        try await wait("the member gone") { b.state.workspace?.strings("memberIds") == [sam] }
        await a.stop()
        await b.stop()
    }

    @Test func tokensAgentsWebhooksCalendarAndGitHub() async throws {
        let p = try await newPerson("Iris"), e = p.engine, ws: [String: JSONValue] = ["wsId": .string(p.workspace)]
        // REST tokens; the device's own is listed too.
        let token = try #require(try await e.settingsCall(.mutation, "rest:createToken", ["wsId": .string(p.workspace), "name": "Script", "scope": "read"])["token"].string)
        #expect(try await TaskeniAPI(baseURL: server.apiURL, token: token).boards().boards.isEmpty)
        let tokens = try await e.settingsCall(.query, "rest:listTokens").array.map(\.object)
        #expect(tokens.count == 2 && tokens.contains { $0.bool("device") })
        let mine = try #require(tokens.first { $0.str("name") == "Script" })
        #expect(token.hasPrefix(mine.string("prefix")))
        try await e.settingsCall(.mutation, "rest:revokeToken", ["id": .string(mine.id)])
        #expect(try await e.settingsCall(.query, "rest:listTokens").array.count == 1)
        // Agent keys.
        let key = try await e.settingsCall(.action, "mcp:createApiKey", ["name": "Laptop", "scopes": ["tasks:read", "tasks:write"]])
        #expect(key["apiKey"].string?.isEmpty == false && key["url"].string?.hasSuffix("/mcp") == true)
        let agents = try await e.settingsCall(.query, "mcp:listConnections").array.map(\.object)
        let agent = try #require(agents.first)
        #expect(agent.str("kind") == "apiKey" && agent.strings("scopes").count == 2)
        try await e.settingsCall(.mutation, "mcp:revokeConnection", ["id": .string(agent.id)])
        #expect(try await e.settingsCall(.query, "mcp:listConnections").array.isEmpty)
        // Webhooks. The address is a reserved name that never resolves, so nothing leaves this Mac.
        #expect(await refused { try await e.settingsCall(.mutation, "webhooks:create", ["wsId": .string(p.workspace), "url": "http://x.invalid", "events": ["task.created"]]) } == "Use an https:// URL.")
        let events = try await e.settingsCall(.query, "webhooks:list", ws)["events"].array
        #expect(!events.isEmpty)
        let made = try await e.settingsCall(.mutation, "webhooks:create", ["wsId": .string(p.workspace), "url": "https://taskeni.invalid/hook", "events": .array(events)])
        #expect(made["secret"].string?.hasPrefix("whsec_") == true)
        let hook = made["id"]
        try await e.settingsCall(.mutation, "webhooks:test", ["id": hook])
        try await e.settingsCall(.mutation, "webhooks:update", ["id": hook, "active": false])
        let listed = try await e.settingsCall(.query, "webhooks:list", ws)["hooks"][0].object
        let deliveries = listed.docs("deliveries").map { $0.string("event") }
        #expect(!listed.bool("active") && deliveries == ["ping"])
        try await e.settingsCall(.mutation, "webhooks:remove", ["id": hook])
        // Calendar feed.
        #expect(try await e.settingsCall(.query, "platform:icalStatus")["enabled"].bool == false)
        #expect(try await e.settingsCall(.mutation, "platform:createIcalFeed")["url"].string?.hasSuffix(".ics") == true)
        #expect(try await e.settingsCall(.query, "platform:icalStatus")["enabled"].bool == true)
        try await e.settingsCall(.mutation, "platform:revokeIcalFeed")
        // GitHub connects without keys; Slack says it isn't set up.
        let gh = try await e.settingsCall(.mutation, "github:connect", ws)
        #expect(gh["secret"].string?.isEmpty == false && gh["webhookUrl"].string?.contains("/github/webhook?ws=") == true)
        try await e.settingsCall(.mutation, "github:configure", ws.merging(["autoComplete": false]) { a, _ in a })
        let status = try await e.settingsCall(.query, "slack:status", ws)
        #expect(status["github"]["autoComplete"].bool == false && status["slack"].isNull && status["siteUrl"].string != nil)
        if status["slackAvailable"].bool != true {
            #expect(await refused { try await e.settingsCall(.mutation, "slack:startInstall", ws.merging(["app": true]) { a, _ in a }) }.contains("isn't configured"))
        }
        try await e.settingsCall(.mutation, "github:disconnect", ws)
        await e.stop()
    }

    @Test func planKeniAuditExportAndTrash() async throws {
        let p = try await newPerson("Noor"), e = p.engine, ws: [String: JSONValue] = ["wsId": .string(p.workspace)]
        let plan = BillingSummary(try await e.settingsCall(.query, "billing:status", ws))
        #expect(plan.planName == "Free" && plan.line == nil && plan.members == "1 member · up to 10 members on Free")
        let ai = try await e.settingsCall(.query, "ai:status", ws.merging(["now": .number(Clock.nowMs)]) { a, _ in a })
        #expect(ai["canManage"].bool == true && ai["allowance"].double == 100)
        try await e.settingsCall(.mutation, "ai:setEnabled", ws.merging(["enabled": false]) { a, _ in a })
        // The audit log and backups are Business features: refused, and explained.
        let page: [String: JSONValue] = ws.merging(["paginationOpts": ["numItems": 50, "cursor": .null]]) { a, _ in a }
        #expect(!(await refused { try await e.settingsCall(.query, "audit:list", page) }).isEmpty)
        #expect(try await e.settingsCall(.query, "dataExport:backups", ws)["business"].bool == false)
        // A board, a comment, an export, and the same file read back in.
        let board = e.buildBoard(name: "Launch", template: BoardTemplate.all[0], icon: "star", color: "mint", visibility: "workspace")
        let list = try #require(e.state.boards[board]?.strings("listOrder").first)
        let task = e.addTask(board: board, list: list, title: "Ship it")
        e.addComment(task, "Soon")
        try await settle(e)
        let file = ExportedFile(try await e.settingsCall(.action, "dataExport:exportWorkspace", ws))
        let json = try #require(BoardImport.json(try await file.data()))
        #expect(file.name.hasSuffix(".json") && json["counts"]["tasks"].int == 1)
        let x = try BoardImport.taskeni(json, try #require(e.importOptions(json)))
        e.add(x)
        try await settle(e)
        try await wait("the imported board from the server") { e.state.boards[x.boards[0].id]?.str("name") == "Launch" && e.state.tasks[x.tasks[0].id]?.string("key").isEmpty == false }
        let comment = try #require(e.state.comments[x.tasks[0].id]?.first)
        #expect(comment.string("body").hasPrefix("**Noor Test**"))
        // Trash: delete, restore, delete for good.
        e.edit { $0.tasks[task] = nil }
        try await settle(e)
        var trash = try await e.settingsCall(.query, "platform:trash", ws).array.map(\.object)
        let gone = try #require(trash.first)
        #expect(gone.id == task && gone.str("deletedBy") == "Noor Test")
        try await e.settingsCall(.mutation, "platform:restore", ["taskId": .string(task)])
        try await wait("the restored task") { e.state.tasks[task] != nil }
        e.edit { $0.tasks[task] = nil }
        try await settle(e)
        try await e.settingsCall(.mutation, "platform:deleteForever", ["taskId": .string(task)])
        trash = try await e.settingsCall(.query, "platform:trash", ws).array.map(\.object)
        #expect(trash.isEmpty)
        await e.stop()
    }

    /// The shared "New workspace" dialog's command: the new workspace has to end up open.
    @Test func aSecondWorkspaceOpensAndCanBeDeleted() async throws {
        let p = try await newPerson("Kai"), e = p.engine
        e.createWorkspace(named: "Second", timezone: "UTC")
        try await settle(e)
        try await wait("the second workspace, open") { e.state.workspace?.str("name") == "Second" && e.settledParts != nil }
        try await Task.sleep(for: .seconds(1))
        #expect(e.state.workspace?.str("name") == "Second")
        let second = try #require(e.state.currentWorkspaceId)
        #expect(e.deleteWorkspace(second) == p.workspace)
        try await settle(e)
        try await wait("the first workspace, open") { e.state.currentWorkspaceId == p.workspace && e.settledParts != nil && e.state.workspaces[second] == nil }
        await e.stop()
    }
}
