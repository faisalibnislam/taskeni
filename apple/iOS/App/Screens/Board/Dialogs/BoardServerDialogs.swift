import SwiftUI
import TaskeniKit

/// What a live server query has said so far, for the dialogs that need the server: loading, an answer,
/// or why there isn't one. The sample workspace has no server.
struct BoardServerQuery<Content: View>: View {
    let name: String
    let args: [String: JSONValue]
    /// What the sample workspace shows instead, or nil to say it isn't part of the sample.
    var demo: JSONValue?
    @ViewBuilder let content: (JSONValue) -> Content
    @Environment(Engine.self) private var engine
    @State private var value: JSONValue?
    @State private var failed: String?
    @State private var attempt = 0

    var body: some View {
        Group {
            if let value { content(value) }
            else if engine.isDemo { TKNote("This is a sample workspace. Sign in to use this in your own workspace.") }
            else if let failed { TKErrorState(title: "Couldn’t load this", description: failed, action: ("Try again", { self.failed = nil; attempt += 1 })) }
            else { ProgressView().frame(maxWidth: .infinity, minHeight: 60).accessibilityLabel(Text("Loading")) }
        }
        .task(id: attempt) { await load() }
    }

    private func load() async {
        if engine.isDemo { value = demo; return }
        // One plain call answers (or fails) at once; the live query then keeps it current.
        do { value = try await engine.query(name, args) } catch {
            if !Task.isCancelled { failed = boardErrorText(error) }
            return
        }
        for await v in engine.watch(name, args) { value = v }
    }
}

/// Runs a server change with its toasts.
@MainActor
func boardServer(_ toasts: Toasts, failed: String, _ work: () async throws -> Void) async -> Bool {
    do { try await work(); return true } catch {
        toasts.push(Toast(tone: .error, title: failed, description: boardErrorText(error)))
        return false
    }
}

/// Share with clients (ShareDialog.jsx): read-only links. The server keeps only a fingerprint of each
/// link, so this device remembers the ones it made to copy them again.
struct BoardShareDialog: View {
    let board: Doc
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @State private var expiry = "30"
    @State private var showPeople = false
    @State private var showGuide = false
    @State private var fresh: String?
    @State private var busy = false
    @State private var tokens = Self.remembered

    static let store = "tk-share-links"
    static var remembered: [String: String] { UserDefaults.standard.dictionary(forKey: store) as? [String: String] ?? [:] }
    static func url(_ token: String) -> String { ServerConfig.production.appURL(path: "/s/" + token).absoluteString }

    var body: some View {
        TKDialog("Share with clients · " + board.string("name"), description: "Read-only, no sign-in. Never shows comments, files or descriptions.", large: true) {
            BoardServerQuery(name: "share:list", args: ["boardId": .string(board.id)]) { info in
                if info["allowed"].bool != true {
                    TKNote("Client share links are part of the Pro and Business plans. This workspace is on \(info["planName"].string ?? "Free"). Guests are another way to let a client follow along: invite them from Board members.")
                } else { links(info) }
            }
        }
    }

    private func links(_ info: JSONValue) -> some View {
        let rows = info["links"].array.map(\.object)
        return VStack(alignment: .leading, spacing: 16) {
            if info["privateBoard"].bool == true {
                TKNote("This board is private, so it can’t be shared with a link, and existing links don’t work while it stays private. Make it visible to the workspace to share it.", warning: true)
            } else {
                VStack(alignment: .leading, spacing: 12) {
                    BoardField("Link expires after") {
                        TKSegmented(options: [("7", "7 days", nil), ("30", "30 days", nil), ("90", "90 days", nil), ("never", "Never", nil)], selection: $expiry)
                    }
                    BoardCheckRow(label: "Show assignee names", description: "First names only.", isOn: $showPeople)
                    BoardCheckRow(label: "Show the board guide", description: info["hasGuide"].bool == true ? "Visitors can read it, with the list and label legend."
                                  : "This board has no guide yet. Write one in the Guide view.", isOn: $showGuide)
                    TKButton("Create link", icon: "link", variant: .primary, loading: busy, action: make)
                    if let fresh { TKSecretBox(label: "New link", value: fresh) { toasts.push(Toast(title: "Link copied")) } }
                }
            }
            VStack(alignment: .leading, spacing: 0) {
                Text("Active links").tkFont(.label).foregroundStyle(TK.textSecondary)
                if rows.isEmpty { Text("No active links. Links you create show here with their view count.").tkFont(.bodySm).foregroundStyle(TK.textTertiary).padding(.top, 8) }
                ForEach(rows, id: \.id) { l in
                    TKSettingRow("…/s/" + l.string("prefix") + "…", meta: meta(l), first: l.id == rows.first?.id) {
                        if let t = tokens[l.id] {
                            TKButton("Copy", icon: "copy", size: .sm) { UIPasteboard.general.string = Self.url(t); toasts.push(Toast(title: "Link copied")) }
                        }
                        TKButton("Revoke", variant: .subtle, size: .sm) { revoke(l.id) }
                    }
                }
                if rows.contains(where: { tokens[$0.id] == nil }) {
                    Text("Links created on another device can’t be copied here: only a fingerprint of each link is stored. Create a new one if you need it again.")
                        .tkFont(.meta).foregroundStyle(TK.textTertiary).padding(.top, 8)
                }
            }
        }
    }

    private func meta(_ l: Doc) -> String {
        let day = { (ms: Double) in T.fmtLong(T.toISO(Date(timeIntervalSince1970: ms / 1000))) }
        let views = l.int("views") ?? 0
        return ["Created " + day(l.num("createdAt") ?? 0), l.num("expiresAt").map { "expires " + day($0) } ?? "never expires", boardPlural(views, "view"),
                l.bool("showPeople") ? "shows names" : nil, l.bool("showGuide") ? "shows the guide" : nil].compactMap { $0 }.joined(separator: " · ")
    }

    private func make() {
        busy = true
        Task {
            await _ = boardServer(toasts, failed: "Couldn't create the link") {
                let r = try await engine.mutation("share:create", ["boardId": .string(board.id), "expiresInDays": Double(expiry).map(JSONValue.number) ?? .null,
                                                                   "showPeople": .bool(showPeople), "showGuide": .bool(showGuide)])
                guard let id = r["id"].string, let token = r["token"].string else { return }
                var all = Self.remembered
                all[id] = token
                UserDefaults.standard.set(all, forKey: Self.store)
                tokens = all
                fresh = Self.url(token)
                toasts.push(Toast(tone: .success, title: "Link created"))
            }
            busy = false
        }
    }

    private func revoke(_ id: String) {
        Task { if await boardServer(toasts, failed: "Couldn't revoke the link", { try await engine.mutation("share:revoke", ["id": .string(id)]) }) { toasts.push(Toast(title: "Link revoked")) } }
    }
}

/// Request form (FormAndInbox.jsx `FormDialog`): a public page whose requests become tasks.
struct BoardFormDialog: View {
    let board: Doc

    var body: some View {
        TKDialog("Request form · " + board.string("name"), description: "Anyone with the link can send a request; each becomes a task.", large: true) {
            BoardServerQuery(name: "forms:forBoard", args: ["boardId": .string(board.id)], demo: .null) { BoardFormEditor(board: board, form: $0) }
        }
    }
}

private struct BoardFormEditor: View {
    let board: Doc
    /// The saved form, or null when there isn't one yet.
    let form: JSONValue
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @Environment(\.openURL) private var openURL
    @State private var draft: Draft?
    @State private var busy = false

    struct Draft: Equatable { var enabled = true, title = "", intro = "", list = "", fields: [String] = [] }

    private var current: Draft {
        if let draft { return draft }
        if form.isNull { return Draft(title: "Request for " + board.string("name"), list: lists.first?.id ?? "") }
        return Draft(enabled: form["enabled"].bool ?? false, title: form["title"].string ?? "", intro: form["intro"].string ?? "", list: form["listId"].string ?? "",
                     fields: form["fieldIds"].array.compactMap(\.string))
    }

    private var lists: [Doc] { board.strings("listOrder").compactMap { engine.state.lists[$0] }.filter { !$0.bool("archived") } }

    private func bind<V>(_ k: WritableKeyPath<Draft, V>) -> Binding<V> {
        Binding(get: { current[keyPath: k] }, set: { var d = current; d[keyPath: k] = $0; draft = d })
    }

    var body: some View {
        let fields = board.docs("fields").filter { $0.str("name") != "Requester email" }
        let url = form["token"].string.map { ServerConfig.production.appURL(path: "/f/" + $0) }
        VStack(alignment: .leading, spacing: 16) {
            TKSwitch(label: "Accept requests", isOn: bind(\.enabled), description: "Turning it off closes the link immediately.")
            TKInput("Form title", placeholder: "Request for " + board.string("name"), text: bind(\.title), size: .md)
            TKTextArea("Intro", placeholder: "Tell us what you need and when. We reply within two working days.", text: bind(\.intro), rows: 3, maxRows: 8)
            BoardField("New requests go to", width: 260) { TKSelect(options: lists.map { ($0.id, $0.string("name")) }, selection: bind(\.list), placeholder: "Select") }
            if fields.isEmpty { TKNote("Custom fields on this board can be added to the form. Add them from the board menu → Custom fields.") } else {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Also ask for").tkFont(.label).foregroundStyle(TK.textSecondary)
                    ForEach(fields, id: \.id) { f in
                        BoardCheckRow(label: f.string("name"), isOn: Binding(get: { current.fields.contains(f.id) }, set: { on in
                            var d = current
                            if on { d.fields.append(f.id) } else { d.fields.removeAll { $0 == f.id } }
                            draft = d
                        }))
                    }
                }
            }
            visitorVotes
            if let url { TKSecretBox(label: "Public link", value: url.absoluteString) { toasts.push(Toast(title: "Link copied")) } }
            HStack(spacing: 8) {
                Spacer(minLength: 0)
                if let url {
                    TKButton("New link", variant: .subtle, action: rotate).fixedSize()
                    TKButton("Preview", icon: "arrow-up-right") { openURL(url) }.fixedSize()
                }
                TKButton(form.isNull ? "Create form" : "Save", variant: .primary, loading: busy, action: save).fixedSize()
            }
        }
    }

    /// `VisitorVotes`: visitors vote on open requests (Pro, boards with votes on, never private ones).
    private var visitorVotes: some View {
        let pro = BoardPlan(engine.state.workspaces[board.string("wsId")]).isPaid, priv = board.str("visibility") == "private", votes = board.bool("votes")
        let on = board.bool("publicVotes") && pro && votes && !priv
        return TKSwitch(label: "Let visitors vote on the request page", isOn: Binding(get: { on }, set: { v in
            engine.patchBoard(board.id, ["publicVotes": .bool(v)])
            toasts.push(Toast(tone: .success, title: v ? "Visitors can vote on the request page" : "Visitors can no longer vote"))
        }), description: !pro ? "Part of the Pro plan. Visitors see open requests and vote with their email."
            : priv ? "Not on private boards: visitors would see the titles of open requests."
            : !votes ? "Turn on votes for this board first (board menu → Turn on votes)."
            : "Visitors see the open requests in this list, titles and vote counts only, and vote with their email. Each voter gets one email when the request is done.")
            .disabled(!pro || !votes || priv)
    }

    private func save() {
        let d = current
        if engine.isDemo { toasts.push(Toast(title: "This is a sample workspace", description: "Sign in to publish a request form.")); return }
        busy = true
        Task {
            let ok = await boardServer(toasts, failed: "Couldn't save the form") {
                try await engine.mutation("forms:save", ["boardId": .string(board.id), "enabled": .bool(d.enabled), "title": .string(d.title), "intro": .string(d.intro),
                                                         "listId": .string(d.list), "fieldIds": .strings(d.fields)])
            }
            busy = false
            if ok { draft = nil; toasts.push(Toast(tone: .success, title: d.enabled ? "Form saved" : "Form turned off")) }
        }
    }

    private func rotate() {
        Task {
            if await boardServer(toasts, failed: "Couldn't change the link", { try await engine.mutation("forms:rotate", ["boardId": .string(board.id)]) }) {
                toasts.push(Toast(title: "New link created", description: "The old link stopped working."))
            }
        }
    }
}

/// Email to this board (`InboxDialog`): a private address that turns emails into tasks.
struct BoardEmailDialog: View {
    let board: Doc
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @State private var busy = false

    var body: some View {
        TKDialog("Email to " + board.string("name"), description: "Emails sent here become tasks in the first list.", large: true) {
            BoardServerQuery(name: "inbound:address", args: ["boardId": .string(board.id)]) { info in
                if info["available"].bool != true { TKNote("Email to task isn’t set up on this server yet (it needs the inbound email domain).") } else {
                    let address = info["address"].string
                    VStack(alignment: .leading, spacing: 16) {
                        if let address { TKSecretBox(label: "This board’s address", value: address) { toasts.push(Toast(title: "Address copied")) } } else { TKNote("This board has no address yet.") }
                        TKNote("Only emails from people in this workspace who can see the board are accepted, and the sender’s domain has to pass email authentication, so forged senders can’t add tasks. Keep the address private.")
                        HStack(spacing: 8) {
                            Spacer(minLength: 0)
                            if address != nil { TKButton("Turn off", variant: .subtle) { set(false) } }
                            TKButton(address == nil ? "Create address" : "New address", variant: .primary, loading: busy) { set(true) }
                        }
                    }
                }
            }
        }
    }

    private func set(_ on: Bool) {
        busy = true
        Task {
            let ok = await boardServer(toasts, failed: on ? "Couldn’t set up the address" : "Couldn’t turn off the address") {
                try await engine.mutation("inbound:setAddress", ["boardId": .string(board.id), "enabled": .bool(on)])
            }
            busy = false
            if ok { toasts.push(Toast(tone: .success, title: on ? "Address ready" : "Address turned off")) }
        }
    }
}
