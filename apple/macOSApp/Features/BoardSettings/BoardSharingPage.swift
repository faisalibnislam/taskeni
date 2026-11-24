import AppKit
import SwiftUI
import TaskeniKit

// Client links: read-only links (`/s/<token>`, convex/share.ts). Request form: the public form
// (`/f/<token>`, convex/forms.ts) with its field picker and visitor votes.

// MARK: - Share with clients

/// The server keeps only a fingerprint of each link, so this Mac remembers the links it made in
/// order to copy them again (as the web app does in its browser).
struct BoardShareLinksSections: View {
    let boardId: String

    private struct ShareLinkRow: Identifiable {
        let id: String
        let prefix: String
        let createdAt: Double
        let expiresAt: Double?
        let showPeople: Bool
        let showGuide: Bool
        let views: Int
    }

    @State private var loaded = false
    @State private var allowed = true
    @State private var privateBoard = false
    @State private var hasGuide = false
    @State private var links: [ShareLinkRow] = []
    @State private var expiry = "30"
    @State private var showPeople = false
    @State private var showGuide = false
    @State private var fresh: URL?
    @State private var tokens = Self.remembered()
    @State private var working = false
    @State private var revoking: ShareLinkRow?
    @State private var error: String?

    private var model: BoardSettingsModel { .shared }
    private static let storeKey = "shareLinkTokens"

    private static func remembered() -> [String: String] {
        UserDefaults.standard.dictionary(forKey: storeKey) as? [String: String] ?? [:]
    }

    private static func remember(_ id: String, _ token: String) {
        var all = remembered()
        all[id] = token
        UserDefaults.standard.set(all, forKey: storeKey)
    }

    private func url(_ token: String) -> URL { AppState.shared.server.appURL(path: "/s/\(token)") }

    var body: some View {
        Group {
            if !loaded {
                Section("Share with Clients") { ProgressView().frame(maxWidth: .infinity) }
            } else if !allowed {
                Section("Share with Clients") {
                    BoardSettingsNote(String(localized: "Client share links aren't included in this workspace's plan. To let a client follow along, add them to the board as a guest instead."))
                }
            } else {
                if privateBoard {
                    Section("Share with Clients") {
                        BoardSettingsNote(String(localized: "This board is private, so it can't be shared with a link, and existing links don't work while it stays private. Make it visible to the workspace to share it."),
                                          tone: Palette.warning)
                    }
                } else {
                    newLinkSection
                }
                activeSection
            }
        }
        .confirmationDialog("Revoke this link?", isPresented: Binding(get: { revoking != nil }, set: { if !$0 { revoking = nil } }), presenting: revoking) { l in
            Button("Revoke Link", role: .destructive) { revoke(l) }
        } message: { _ in
            Text("Anyone using it sees that the link has expired.")
        }
        .boardSettingsError($error, title: "Something Went Wrong")
        .task(id: model.board(boardId)?.visibility) { await load() }
    }

    private var newLinkSection: some View {
        Section {
            Picker("Link Expires After", selection: $expiry) {
                Text("7 Days").tag("7")
                Text("30 Days").tag("30")
                Text("90 Days").tag("90")
                Text("Never").tag("never")
            }
            .pickerStyle(.segmented)
            Toggle(isOn: $showPeople) {
                Text("Show assignee names")
                Text("First names only.")
            }
            .toggleStyle(TaskeniSwitchStyle())
            Toggle(isOn: $showGuide) {
                Text("Show the board guide")
                Text(hasGuide ? "Visitors can read it, with the list and label legend." : "This board has no guide yet. Write one in Guide.")
            }
            .toggleStyle(TaskeniSwitchStyle())
            .disabled(!hasGuide)
            LabeledContent {
                Button(action: create) { Label("Create Link", lucide: "link") }
                    .buttonStyle(.prominent)
                    .disabled(working)
                    .accessibilityIdentifier("boardsettings.share.create")
            } label: {
                if working { ProgressView().controlSize(.small) }
            }
            if let fresh {
                LabeledContent {
                    HStack {
                        Button { copy(fresh) } label: { Label("Copy", lucide: "copy") }
                        ShareLink(item: fresh) { Label("Share…", lucide: "share-2") }
                    }
                } label: {
                    Text(fresh.absoluteString)
                        .font(.callout.monospaced())
                        .textSelection(.enabled)
                        .lineLimit(1)
                        .truncationMode(.middle)
                    Text("Your new link. Copy it now: it can only be copied on this Mac.")
                }
            }
        } header: {
            Text("Share with Clients")
        } footer: {
            Text("Read-only, no sign-in. Never shows comments, files or descriptions.")
        }
    }

    private var activeSection: some View {
        Section {
            if links.isEmpty {
                BoardSettingsNote(String(localized: "No active links. Links you create show here with their view count."))
            }
            ForEach(links) { l in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(verbatim: "…/s/\(l.prefix)…").font(.body.monospaced()).foregroundStyle(Palette.ink)
                        Text(meta(l)).font(.subheadline).foregroundStyle(Palette.secondary)
                    }
                    Spacer()
                    if let t = tokens[l.id] {
                        Button { copy(url(t)) } label: { Image(lucide: "copy", size: 14) }
                            .buttonStyle(.icon)
                            .foregroundStyle(Palette.secondary)
                            .help("Copy link")
                            .accessibilityLabel("Copy link")
                    }
                    Button("Revoke…") { revoking = l }
                        .buttonStyle(.borderless)
                }
                .contextMenu {
                    if let t = tokens[l.id] {
                        Button("Copy Link") { copy(url(t)) }
                        ShareLink(item: url(t)) { Text("Share…") }
                    }
                    Button("Revoke…", role: .destructive) { revoking = l }
                }
                .accessibilityElement(children: .combine)
                .accessibilityActions {
                    if let t = tokens[l.id] { Button("Copy Link") { copy(url(t)) } }
                    Button("Revoke") { revoking = l }
                }
            }
        } header: {
            Text("Active Links")
        } footer: {
            if links.contains(where: { tokens[$0.id] == nil }) {
                Text("Links created elsewhere can't be copied here: only a fingerprint of each link is stored.")
            }
        }
    }

    private func meta(_ l: ShareLinkRow) -> String {
        let day = { (ms: Double) in Date(ms: ms).formatted(date: .abbreviated, time: .omitted) }
        return [String(localized: "Created \(day(l.createdAt))"),
                l.expiresAt.map { String(localized: "expires \(day($0))") } ?? String(localized: "never expires"),
                l.views == 1 ? String(localized: "1 view") : String(localized: "\(l.views) views"),
                l.showPeople ? String(localized: "shows names") : nil,
                l.showGuide ? String(localized: "shows the guide") : nil].compactMap { $0 }.joined(separator: " · ")
    }

    private func copy(_ u: URL) {
        Clipboard.copy(u)
        AppState.shared.toast = ToastMessage(text: String(localized: "Link copied"), icon: "link")
    }

    private func load() async {
        do {
            let r = try await model.query("share:list", ["boardId": .string(boardId)])
            allowed = r["allowed"].bool ?? false
            privateBoard = r["privateBoard"].bool ?? false
            hasGuide = r["hasGuide"].bool ?? !(model.board(boardId)?.guide.isEmpty ?? true)
            links = r["links"].array.compactMap { l in
                guard let id = l["id"].string else { return nil }
                return ShareLinkRow(id: id, prefix: l["prefix"].string ?? "", createdAt: l["createdAt"].double ?? 0, expiresAt: l["expiresAt"].double,
                                    showPeople: l["showPeople"].bool ?? false, showGuide: l["showGuide"].bool ?? false, views: l["views"].int ?? 0)
            }
            tokens = Self.remembered()
        } catch { self.error = errorText(error) }
        loaded = true
    }

    private func create() {
        working = true
        Task {
            defer { working = false }
            do {
                let r = try await model.mutation("share:create", [
                    "boardId": .string(boardId), "expiresInDays": expiry == "never" ? .null : .number(Double(expiry) ?? 30),
                    "showPeople": .bool(showPeople), "showGuide": .bool(showGuide && hasGuide),
                ])
                guard let id = r["id"].string, let token = r["token"].string else { throw ConvexClient.Failure.server("") }
                Self.remember(id, token)
                Motion.perform { fresh = url(token) }
                AppState.shared.toast = ToastMessage(text: String(localized: "Link created"), icon: "link")
                await load()
            } catch { self.error = boardSettingsPlanError(error, feature: String(localized: "Client share links")) }
        }
    }

    private func revoke(_ l: ShareLinkRow) {
        Task {
            do {
                try await model.mutation("share:revoke", ["id": .string(l.id)])
                AppState.shared.toast = ToastMessage(text: String(localized: "Link revoked. It stopped working right away."))
                await load()
            } catch { self.error = errorText(error) }
        }
    }
}

// MARK: - Request form

/// A public page anyone can use to send a request, which becomes a task. The requester's email goes
/// in the board's "Requester email" field.
struct BoardRequestFormSections: View {
    let boardId: String
    @Environment(\.boardSettingsPage) private var page
    @State private var loaded = false
    @State private var token: String?
    @State private var enabled = true
    @State private var title = ""
    @State private var intro = ""
    @State private var listId = ""
    @State private var fieldIds: [String] = []
    @State private var saved: [String: JSONValue] = [:]
    @State private var saving = false
    @State private var confirmRotate = false
    @State private var error: String?

    private var model: BoardSettingsModel { .shared }
    private var link: URL? { token.map { AppState.shared.server.appURL(path: "/f/\($0)") } }
    private var facts: BoardFacts { model.facts(boardId) }
    private var askable: [BoardFacts.Item] { facts.fields.filter { $0.name != "Requester email" } }
    private var current: [String: JSONValue] {
        ["enabled": .bool(enabled), "title": .string(title), "intro": .string(intro), "listId": .string(listId), "fieldIds": .array(fieldIds.map { .string($0) })]
    }
    private var dirty: Bool { token == nil || current != saved }

    var body: some View {
        Group {
            if !loaded {
                Section("Request Form") { ProgressView().frame(maxWidth: .infinity) }
            } else {
                Section {
                    Toggle(isOn: $enabled) {
                        Text("Accept requests")
                        Text("Turning it off closes the link straight away.")
                    }
                    .toggleStyle(TaskeniSwitchStyle())
                    .accessibilityIdentifier("boardsettings.form.enabled")
                    TextField("Form Title", text: $title)
                    TextField("Intro", text: $intro, prompt: Text("Tell us what you need and when. We reply within two working days."), axis: .vertical)
                        .lineLimit(3...8)
                    Picker("New Requests Go To", selection: $listId) {
                        ForEach(facts.lists) { Text($0.name).tag($0.id) }
                    }
                } header: {
                    Text("Request Form")
                } footer: {
                    Text("Anyone with the link can send a request; each becomes a task.")
                }
                Section {
                    if askable.isEmpty {
                        LabeledContent {
                            Button("Custom Fields…") { page?.wrappedValue = .fields }
                        } label: {
                            Text("No custom fields yet")
                            Text("Fields on this board can be added to the form.")
                        }
                    }
                    ForEach(askable) { f in
                        Toggle(f.name, isOn: Binding(get: { fieldIds.contains(f.id) }, set: { on in
                            if on { fieldIds.append(f.id) } else { fieldIds.removeAll { $0 == f.id } }
                        }))
                        .toggleStyle(.checkbox)
                    }
                } header: {
                    Text("Also Ask For")
                }
                Section {
                    if let b = model.board(boardId) {
                        LabeledContent {
                            Button("Votes…") { page?.wrappedValue = .votes }
                        } label: {
                            Text("Visitors can vote")
                            Text(b.publicVotes && b.votes ? "On: visitors see open requests and vote with their email." : "Off.")
                        }
                    }
                    if let link {
                        LabeledContent {
                            HStack {
                                Button { copy(link) } label: { Label("Copy", lucide: "copy") }
                                Button { NSWorkspace.shared.open(link) } label: { Label("Preview", lucide: "arrow-up-right") }
                            }
                        } label: {
                            Text(link.absoluteString).font(.callout.monospaced()).textSelection(.enabled).lineLimit(1).truncationMode(.middle)
                            Text("Public link")
                        }
                    }
                    HStack {
                        if link != nil {
                            Button("New Link…") { confirmRotate = true }
                                .debugModal(delay: 2) { if $0 == "bs.rotateLink" { confirmRotate = true } }
                                .confirmationDialog("Make a new link?", isPresented: $confirmRotate) {
                                    Button("Make New Link", role: .destructive, action: rotate)
                                } message: {
                                    Text("The old link stops working.")
                                }
                        }
                        Spacer()
                        if saving { ProgressView().controlSize(.small) }
                        Button(token == nil ? "Create Form" : "Save Form", action: save)
                            .buttonStyle(.prominent)
                            .disabled(saving || listId.isEmpty || !dirty)
                            .accessibilityIdentifier("boardsettings.form.save")
                    }
                }
            }
        }
        .boardSettingsError($error)
        .task { await load() }
    }

    private func copy(_ u: URL) {
        Clipboard.copy(u)
        AppState.shared.toast = ToastMessage(text: String(localized: "Link copied"), icon: "link")
    }

    private func load() async {
        do {
            let f = try await model.query("forms:forBoard", ["boardId": .string(boardId)])
            let lists = facts.lists
            if f.isNull {
                token = nil
                enabled = true
                title = String(localized: "Request for \(facts.name)")
                intro = ""
                listId = lists.first?.id ?? ""
                fieldIds = []
            } else {
                token = f["token"].string
                enabled = f["enabled"].bool ?? true
                title = f["title"].string ?? ""
                intro = f["intro"].string ?? ""
                listId = f["listId"].string ?? lists.first?.id ?? ""
                if !lists.contains(where: { $0.id == listId }) { listId = lists.first?.id ?? "" }
                fieldIds = f["fieldIds"].array.compactMap(\.string)
            }
            saved = current
        } catch { self.error = errorText(error) }
        loaded = true
    }

    private func save() {
        saving = true
        Task {
            defer { saving = false }
            do {
                var args = current
                args["boardId"] = .string(boardId)
                let r = try await model.mutation("forms:save", args)
                token = r["token"].string ?? token
                saved = current
                AppState.shared.toast = ToastMessage(text: enabled ? String(localized: "Form saved") : String(localized: "Form turned off"))
            } catch { self.error = errorText(error) }
        }
    }

    private func rotate() {
        Task {
            do {
                let r = try await model.mutation("forms:rotate", ["boardId": .string(boardId)])
                token = r["token"].string ?? token
                AppState.shared.toast = ToastMessage(text: String(localized: "New link made. The old one stopped working."))
            } catch { self.error = errorText(error) }
        }
    }
}
