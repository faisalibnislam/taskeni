import SwiftUI
import TaskeniKit

/// Settings › General: the workspace's picture, name, time zone and default visibility; leaving and deleting it.
struct GeneralPage: View {
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(Router.self) private var router
    @Environment(\.settingsGo) private var go
    @State private var savedAt: Date?
    @State private var editing: PictureSubject?
    @State private var ask: SettingsAsk?

    var body: some View {
        let s = engine.state
        let ws = s.workspace ?? [:]
        let role = T.roleOf(s, s.userId)
        let manages = Engine.canManageWorkspace(s)
        let owner = s.users[ws.string("ownerId")]?.str("name") ?? "—"
        let picture = ws.str("avatar").flatMap { $0.isEmpty ? nil : $0 }
        let owns = ws.str("ownerId") == s.userId
        if !manages {
            HStack(alignment: .top, spacing: 16) {
                TKIcon("lock", size: 19, strokeWidth: 1.25).foregroundStyle(TK.textTertiary).frame(width: 44, height: 44)
                    .background(TK.surfaceMuted, in: .rect(cornerRadius: 7))
                VStack(alignment: .leading, spacing: 4) {
                    Text("You can see these settings but not change them").tkFont(.h4).foregroundStyle(TK.textPrimary)
                    Text("Ask an owner or admin to change workspace settings. Workspace owner: \(owner).").tkFont(.bodySm).foregroundStyle(TK.textSecondary)
                }
                .fixedSize(horizontal: false, vertical: true)
            }
            .padding(20).frame(maxWidth: .infinity, alignment: .leading).tkCard(shadow: .xs)
        }
        SettingsSection("Workspace details", anchor: "set-ws") {
            WrapPair(basis: 48 + 16 + 160, gap: 16, lineGap: 16) {
                HStack(spacing: 16) {
                    WorkspaceTile(workspace: ws, state: s, size: 48)
                    VStack(alignment: .leading, spacing: 3) {
                        Text(ws.string("name")).tkFont(TKType.body.with(weight: .medium), line: 1.3).foregroundStyle(TK.textPrimary)
                        SettingsMeta(picture == nil ? "Without a picture, Taskeni shows the owner’s photo, or the first letter of the name."
                            : "Shown in the sidebar and the workspace switcher.")
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
                if manages {
                    FlowRow(spacing: 8) {
                        TKButton(picture == nil ? "Upload a picture" : "Change picture", icon: "upload", size: .sm) { editing = .workspace(ws.id) }
                        if picture != nil {
                            TKButton("Remove", variant: .subtle, size: .sm) {
                                engine.setPicture(.workspace(ws.id), nil)
                                toasts.push(Toast(title: "Picture removed"))
                            }
                        }
                    }
                }
            }
            .padding(.bottom, 8)
            Group {
                SettingControlRow("Workspace name") {
                    SettingsAutoText(label: "Workspace name", value: ws.string("name")) { saved(engine.saveWorkspace(name: $0, toasts: toasts)) }
                }
                SettingControlRow("Time zone", help: "For due dates, repeats and reports.") {
                    TimeZoneSelect(value: ws.str("timezone")) { _ = saved(engine.saveWorkspace(timezone: $0, toasts: toasts)) }
                }
                SettingControlRow("New boards are visible to") {
                    SettingsSelect(label: "New boards are visible to", options: [("workspace", "Everyone in the workspace"), ("private", "Only members I add")],
                                   value: ws.str("defaultVisibility")) { _ = saved(engine.saveWorkspace(visibility: $0, toasts: toasts)) }
                }
            }
            .disabled(!manages)
        } actions: { SettingsSavedTick(at: $savedAt) }
        SettingsSection("Danger zone", description: role == "owner" ? "Only you can delete this workspace."
            : role == "admin" ? "Only the owner can delete the workspace." : "Owners and admins manage the workspace.", danger: true, anchor: "set-danger") {
            if !owns {
                SettingControlRow("Leave this workspace", help: "You lose access to its boards.", first: true) {
                    TKButton("Leave workspace", variant: .destructiveSubtle, size: .sm) { leave(ws) }
                }
            }
            SettingControlRow("Delete this workspace", help: "Deleted for everyone, for good.", first: owns) {
                TKButton("Delete workspace", icon: "trash", variant: .destructiveSubtle, size: .sm) { delete(ws) }
                    .disabled(role != "owner" || Engine.myWorkspaces(s).count < 2)
            }
        }
        .settingsAsk($ask)
        .sheet(item: $editing) { PictureDialog(subject: $0) }
    }

    private func saved(_ ok: Bool) -> Bool {
        if ok { savedAt = Date() }
        return ok
    }

    private func leave(_ ws: Doc) {
        ask = SettingsAsk(title: "Leave \(ws.string("name"))?", message: "You lose access to its boards.", action: "Leave workspace") {
            let next = engine.leaveWorkspace(ws.id)
            if next == nil { go("my-account", nil) } else { router.go(.home) }
            toasts.push(Toast(title: "You left " + ws.string("name")))
            return nil
        }
    }

    private func delete(_ ws: Doc) {
        ask = SettingsAsk(title: "Delete \(ws.string("name"))?", message: "Everything in it is deleted for everyone, for good.", action: "Delete workspace") {
            guard engine.deleteWorkspace(ws.id) != nil else { return "This is your only workspace." }
            router.go(.home)
            toasts.push(Toast(title: "Workspace deleted"))
            return nil
        }
    }
}

/// Settings › Members: how many, and who owns the workspace.
struct MembersSettingsPage: View {
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(Router.self) private var router
    @State private var to: String?
    @State private var ask: SettingsAsk?

    var body: some View {
        let s = engine.state
        let ws = s.workspace ?? [:]
        let boards = s.boards.values.filter { $0.str("wsId") == ws.id && !$0.bool("stub") }
        let owner = s.users[ws.string("ownerId")]?.str("name") ?? "—"
        SettingsSection("People", anchor: "set-team") {
            SettingsStats(items: [
                (ws.strings("memberIds").count, "Members"),
                (Engine.workspaceInvitations(s).count { $0.str("status") == "pending" }, "Pending invitations"),
                (boards.count { !$0.bool("archived") }, "Boards"),
                (boards.count { $0.str("visibility") == "private" }, "Restricted boards"),
            ])
        } actions: { TKButton("Manage members", iconRight: "arrow-right", variant: .primary, size: .sm) { router.go(.members) } }
        SettingsSection("Ownership", description: "Owned by \(owner).", anchor: "set-owner") {
            if ws.str("ownerId") == s.userId {
                SettingControlRow("Transfer ownership", help: "You stay on as an admin.", first: true) {
                    SettingsSelect(label: "New owner", options: ws.strings("memberIds").filter { $0 != s.userId }.compactMap { id in s.users[id].map { (id, $0.string("name")) } },
                                   value: to, placeholder: "Choose a member") { to = $0 }
                        .frame(maxWidth: 200)
                    TKButton("Transfer", size: .sm) { if let to { transfer(to) } }.disabled(to == nil)
                }
            } else { SettingsMeta("Ask \(owner) if the workspace needs a new owner.") }
        }
        .settingsAsk($ask)
    }

    private func transfer(_ id: String) {
        let name = engine.state.users[id]?.string("name") ?? ""
        ask = SettingsAsk(title: "Transfer ownership to \(name)?", message: "You stay on as an admin.", action: "Transfer ownership") {
            engine.transferOwnership(to: id)
            to = nil
            toasts.push(Toast(tone: .success, title: "Ownership transferred to " + name))
            return nil
        }
    }
}

/// Settings › Plan & billing, read only: purchases happen on the web, and the App Store doesn't allow
/// prices or a way to buy here.
struct BillingPage: View {
    @Environment(Engine.self) private var engine
    @State private var status = ServerValue()

    var body: some View {
        Group {
            switch status.phase {
            case .loading: SettingsSection("Plan & billing") { SettingsLoading() }
            case .ready(let v) where !v.isNull: plan(BillingSummary(v))
            case .ready: SettingsLoadError(title: "Plan & billing") { status.retry() }
            case .failed(let why): SettingsLoadError(title: "Plan & billing", reason: why) { status.retry() }
            }
        }
        .loads(status, engine, "billing:status", engine.state.currentWorkspaceId.map { ["wsId": .string($0)] })
    }

    @ViewBuilder private func plan(_ b: BillingSummary) -> some View {
        SettingsSection("Plan & billing") {
            FlowRow(spacing: 12) {
                Text(b.planName).tkFont(TKType.h3.with(weight: .semibold)).foregroundStyle(TK.textPrimary)
                if let l = b.line { TKTag(text: l.tag, tone: l.tone) }
                if b.complimentary { TKTag(text: "Complimentary", tone: "lavender") }
            }
            SettingsMeta(b.members).padding(.top, 8)
            if let l = b.line, !l.text.isEmpty { SettingsMeta(l.text).padding(.top, 4) }
            if let p = b.pending { SettingsMeta(p).padding(.top, 4) }
        }
        if b.topup > 0 {
            SettingsSection("Keni AI credits", description: "Used after the monthly allowance. They don’t expire.") {
                SettingsMeta("\(Int(b.topup.rounded()).formatted()) top-up credits left.")
            }
        }
    }
}

/// `billing:status` in words, without prices.
struct BillingSummary: Equatable {
    struct Line: Equatable { let tone: String, tag: String, text: String }
    let planName: String, members: String
    let line: Line?
    let pending: String?
    let complimentary: Bool
    let topup: Double

    init(_ v: JSONValue) {
        let day = { (x: JSONValue) -> String? in
            x.double.map { Date(timeIntervalSince1970: $0 / 1000).formatted(.dateTime.month(.wide).day().year()) }
        }
        let s = v["subscription"]
        let end = day(s["currentPeriodEnd"])
        let cancels = s["cancelAtPeriodEnd"].bool == true
        planName = v["planName"].string ?? "Free"
        complimentary = v["complimentary"].bool == true
        topup = v["topupCredits"].double ?? 0
        let n = v["members"].int ?? 0
        var m = "\(n) member" + (n == 1 ? "" : "s")
        if let i = s["interval"].string { m += ", billed \(i == "year" ? "yearly" : "monthly") for \(s["seats"].int ?? n)" }
        if s.isNull && v["plan"].string == "free" { m += " · up to 10 members on Free" }
        members = m
        if s.isNull { line = nil }
        else if s["status"].string == "trialing", let t = day(s["trialEnd"]) {
            line = Line(tone: "blue", tag: "Trial", text: cancels ? "Trial ends \(t); the plan stops then." : "Free until \(t), then billed automatically.")
        } else if s["status"].string == "past_due" {
            line = Line(tone: "amber", tag: "Payment failed", text: "The last payment didn’t go through.")
        } else if cancels, let end {
            line = Line(tone: "amber", tag: "Cancelled", text: "Ends \(end). The workspace moves to Free then.")
        } else {
            line = Line(tone: "green", tag: "Active", text: end.map { "Renews \($0)." } ?? "")
        }
        pending = s["pendingPlan"].string.map { p in
            let every = s["pendingInterval"].string.map { $0 == "year" ? " (yearly)" : " (monthly)" } ?? ""
            return "Switches to \(Engine.planNames[p] ?? p)\(every) on \(end ?? "the next renewal")."
        }
    }
}

/// Settings › Keni AI: the workspace's switch and this month's credits.
struct KeniSettingsPage: View {
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @State private var status = ServerValue()
    @State private var pending: Bool?

    private static let about = "Catch-ups, summaries, suggested steps, Keni AI search and the Keni AI panel (⌘J). You review every suggestion before anything changes. While it’s off, nothing from this workspace is sent anywhere."

    var body: some View {
        Group {
            switch status.phase {
            case .loading: SettingsSection("Keni AI", description: Self.about) { SettingsLoading() }
            case .failed(let why): SettingsLoadError(title: "Keni AI", reason: why) { status.retry() }
            case .ready(let v):
                SettingsSection("Keni AI", description: Self.about) {
                    if v["configured"].bool == true { controls(v) } else { TKNote("Keni AI isn’t set up on this server yet.") }
                }
            }
        }
        .loads(status, engine, "ai:status", engine.state.currentWorkspaceId.map { ["wsId": .string($0), "now": .number((Clock.nowMs / 60e3).rounded(.down) * 60e3)] })
    }

    private func controls(_ v: JSONValue) -> some View {
        let manages = v["canManage"].bool == true
        return VStack(alignment: .leading, spacing: 16) {
            TKSwitch(label: "Turn on Keni AI for this workspace", isOn: Binding(get: { pending ?? v["enabled"].bool ?? false }, set: set))
                .disabled(!manages || pending != nil)
            if manages, let allowance = v["allowance"].double, let used = v["used"].double {
                let n = { (x: Double) in Int(x.rounded()).formatted() }
                VStack(alignment: .leading, spacing: 0) {
                    TKProgressBar(value: min(used, allowance), max: max(1, allowance), color: used >= allowance ? TK.stateWarning : TK.accent, height: 4, label: "Keni AI credits used")
                    SettingsMeta("\(n(used)) of \(n(allowance)) Keni AI credits used this month on the \(v["planName"].string ?? "Free") plan"
                        + ((v["topup"].double ?? 0) > 0 ? " · \(n(v["topup"].double ?? 0)) top-up credits left" : "")).padding(.top, 8)
                    SettingsMeta("Credits follow what each request costs; a quick helper uses a fraction of one, a long recap several. The allowance renews on the 1st.").padding(.top, 4)
                }
                .frame(maxWidth: 420, alignment: .leading)
            }
            if !manages { TKNote("Ask an owner or admin to change Keni AI settings.") }
            if v["exhausted"].bool == true { TKNote("This month’s Keni AI credits are used up. Keni AI comes back on the 1st.") }
        }
    }

    private func set(_ on: Bool) {
        guard let ws = engine.state.currentWorkspaceId else { return }
        pending = on
        Task {
            if await toasts.run(ok: on ? "Keni AI on" : "Keni AI off", fail: "Couldn’t save Keni AI settings", {
                try await engine.settingsCall(.mutation, "ai:setEnabled", ["wsId": .string(ws), "enabled": .bool(on)])
            }) != nil { status.attempt += 1; try? await Task.sleep(for: .milliseconds(600)) }
            pending = nil
        }
    }
}
