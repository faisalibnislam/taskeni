import SwiftUI
import TaskeniKit

// MARK: - Share with clients

/// Board settings › Share with Clients: read-only links that need no sign-in (convex/share.ts).
/// The server keeps only a fingerprint of each link, so this device remembers the links it made
/// in order to copy them again, as the web app does in its browser.
struct BoardSettingsShareLinksPage: View {
    let boardId: String

    private struct Link: Identifiable {
        let id: String
        let prefix: String
        let createdAt: Double
        let expiresAt: Double?
        let showPeople: Bool
        let views: Int
    }

    @State private var loaded = false
    @State private var allowed = true
    @State private var privateBoard = false
    @State private var links: [Link] = []
    @State private var expiry = "30"
    @State private var showPeople = false
    @State private var fresh: URL?
    @State private var tokens = Self.remembered()
    @State private var working = false
    @State private var revoking: Link?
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
        Form {
            if !loaded {
                Section { ProgressView().frame(maxWidth: .infinity) }.cellBackground()
            } else if !allowed {
                Section {
                    Text("Client share links aren't included in this workspace's plan. To let a client follow along, add them to the board as a guest instead.")
                        .foregroundStyle(Palette.secondary)
                }
                .cellBackground()
            } else {
                if privateBoard {
                    Section {
                        Text("This board is private, so it can't be shared with a link, and existing links don't work while it stays private. Make it visible to the workspace to share it.")
                            .foregroundStyle(Palette.secondary)
                    }
                    .cellBackground()
                } else {
                    newLinkSection
                    if let fresh {
                        Section("Your New Link") {
                            Text(fresh.absoluteString)
                                .font(.callout.monospaced())
                                .foregroundStyle(Palette.ink)
                                .textSelection(.enabled)
                            ShareLink(item: fresh) { Label("Share Link", lucide: "share-2") }
                            Button { copy(fresh) } label: { Label("Copy Link", lucide: "copy") }
                        }
                        .cellBackground()
                    }
                }
                activeSection
            }
        }
        .groupedPage()
        .navigationTitle("Share with Clients")
        .navigationBarTitleDisplayMode(.inline)
        .confirmationDialog("Revoke this link?", isPresented: Binding(get: { revoking != nil }, set: { if !$0 { revoking = nil } }),
                            titleVisibility: .visible, presenting: revoking) { l in
            Button("Revoke Link", role: .destructive) { revoke(l) }
        } message: { _ in
            Text("Anyone using it sees that the link has expired.")
        }
        .boardSettingsError($error, title: "Something Went Wrong")
        .task { await load() }
        .refreshable { await load() }
    }

    private var newLinkSection: some View {
        Section {
            Picker("Link Expires After", selection: $expiry) {
                Text("7 Days").tag("7")
                Text("30 Days").tag("30")
                Text("90 Days").tag("90")
                Text("Never").tag("never")
            }
            Toggle(isOn: $showPeople) {
                VStack(alignment: .leading, spacing: 2) {
                    Text("Show Assignee Names")
                    Text("First names only.").font(.footnote).foregroundStyle(Palette.secondary)
                }
            }.toggleStyle(TaskeniSwitchStyle())
            Button(action: create) {
                HStack {
                    Label("Create Link", lucide: "link")
                    if working { Spacer(); ProgressView() }
                }
            }
            .disabled(working)
            .accessibilityIdentifier("boardsettings.share.create")
        } header: {
            Text("New Link")
        } footer: {
            Text("Read-only, no sign-in. Never shows comments, files or descriptions.")
        }
        .cellBackground()
    }

    private var activeSection: some View {
        Section {
            if links.isEmpty {
                Text("No active links. Links you create show here with their view count.").foregroundStyle(Palette.secondary)
            }
            ForEach(links) { l in
                VStack(alignment: .leading, spacing: 3) {
                    Text(verbatim: "…/s/\(l.prefix)…").font(.body.monospaced()).foregroundStyle(Palette.ink)
                    Text(meta(l)).font(.footnote).foregroundStyle(Palette.secondary)
                }
                .frame(maxWidth: .infinity, minHeight: Metrics.touch, alignment: .leading)
                .contentShape(Rectangle())
                .swipeActions(edge: .trailing) {
                    Button(role: .destructive) { revoking = l } label: { Label("Revoke", lucide: "x") }
                    if let t = tokens[l.id] {
                        Button { copy(url(t)) } label: { Label("Copy", lucide: "copy") }.tint(Palette.swipeInfo)
                    }
                }
                .contextMenu {
                    if let t = tokens[l.id] {
                        Button { copy(url(t)) } label: { Label("Copy Link", lucide: "copy") }
                        ShareLink(item: url(t)) { Label("Share…", lucide: "share-2") }
                    }
                    Button(role: .destructive) { revoking = l } label: { Label("Revoke…", lucide: "x") }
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
            if !links.isEmpty { Text("Swipe a link to copy or revoke it.") }
        }
        .cellBackground()
    }

    private func meta(_ l: Link) -> String {
        let day = { (ms: Double) in Date(ms: ms).formatted(date: .abbreviated, time: .omitted) }
        return [String(localized: "Created \(day(l.createdAt))"),
                l.expiresAt.map { String(localized: "expires \(day($0))") } ?? String(localized: "never expires"),
                l.views == 1 ? String(localized: "1 view") : String(localized: "\(l.views) views"),
                l.showPeople ? String(localized: "shows names") : nil].compactMap { $0 }.joined(separator: " · ")
    }

    private func copy(_ u: URL) {
        Clipboard.copy(u)
        Haptics.success()
        AppState.shared.toast = ToastMessage(text: String(localized: "Link copied"), icon: "link")
    }

    private func load() async {
        do {
            let r = try await model.query("share:list", ["boardId": .string(boardId)])
            allowed = r["allowed"].bool ?? false
            privateBoard = r["privateBoard"].bool ?? false
            links = r["links"].array.compactMap { l in
                guard let id = l["id"].string else { return nil }
                return Link(id: id, prefix: l["prefix"].string ?? "", createdAt: l["createdAt"].double ?? 0, expiresAt: l["expiresAt"].double,
                            showPeople: l["showPeople"].bool ?? false, views: l["views"].int ?? 0)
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
                    "boardId": .string(boardId), "expiresInDays": expiry == "never" ? .null : .number(Double(expiry) ?? 30), "showPeople": .bool(showPeople),
                ])
                guard let id = r["id"].string, let token = r["token"].string else { throw ConvexClient.Failure.server("") }
                Self.remember(id, token)
                Motion.perform { fresh = url(token) }
                Haptics.success()
                await load()
            } catch { self.error = boardSettingsPlanError(error, feature: String(localized: "Client share links")) }
        }
    }

    private func revoke(_ l: Link) {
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

/// Board settings › Request Form: a public page anyone can use to send a request, which becomes a
/// task (convex/forms.ts). The requester's email goes in the board's "Requester email" field.
struct BoardSettingsFormPage: View {
    let boardId: String
    @State private var facts = BoardFacts()
    @State private var loaded = false
    @State private var token: String?
    @State private var enabled = true
    @State private var title = ""
    @State private var intro = ""
    @State private var listId = ""
    @State private var fieldIds: [String] = []
    @State private var saving = false
    @State private var confirmRotate = false
    @State private var error: String?

    private var model: BoardSettingsModel { .shared }
    private var link: URL? { token.map { AppState.shared.server.appURL(path: "/f/\($0)") } }
    private var askable: [BoardFacts.Item] { facts.fields.filter { $0.name != "Requester email" } }

    var body: some View {
        Form {
            if !loaded {
                Section { ProgressView().frame(maxWidth: .infinity) }.cellBackground()
            } else {
                Section {
                    Toggle(isOn: $enabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Accept Requests")
                            Text("Turning it off closes the link straight away.").font(.footnote).foregroundStyle(Palette.secondary)
                        }
                    }.toggleStyle(TaskeniSwitchStyle())
                } footer: {
                    Text("Anyone with the link can send a request; each becomes a task.")
                }
                .cellBackground()
                Section("What People See") {
                    TextField("Form Title", text: $title)
                    TextField("Tell us what you need and when. We reply within two working days.", text: $intro, axis: .vertical)
                        .lineLimit(3...8)
                }
                .cellBackground()
                Section {
                    Picker("New Requests Go To", selection: $listId) {
                        ForEach(facts.lists) { Text($0.name).tag($0.id) }
                    }
                }
                .cellBackground()
                Section("Also Ask For") {
                    if askable.isEmpty {
                        Text("Custom fields on this board can be added to the form. Add them to the board first.").foregroundStyle(Palette.secondary)
                    }
                    ForEach(askable) { f in
                        Toggle(f.name, isOn: Binding(get: { fieldIds.contains(f.id) }, set: { on in
                            if on { fieldIds.append(f.id) } else { fieldIds.removeAll { $0 == f.id } }
                        })).toggleStyle(TaskeniSwitchStyle())
                    }
                }
                .cellBackground()
                if let link {
                    Section {
                        Text(link.absoluteString).font(.callout.monospaced()).foregroundStyle(Palette.ink).textSelection(.enabled)
                        ShareLink(item: link) { Label("Share Link", lucide: "share-2") }
                        Button {
                            Clipboard.copy(link)
                            Haptics.success()
                            AppState.shared.toast = ToastMessage(text: String(localized: "Link copied"), icon: "link")
                        } label: { Label("Copy Link", lucide: "copy") }
                        Button(role: .destructive) { confirmRotate = true } label: { Label("Make a New Link…", lucide: "repeat") }
                            .confirmationDialog("Make a new link?", isPresented: $confirmRotate, titleVisibility: .visible) {
                                Button("Make New Link", role: .destructive, action: rotate)
                            } message: {
                                Text("The old link stops working.")
                            }
                    } header: {
                        Text("Public Link")
                    } footer: {
                        Text("A new link stops the old one working.")
                    }
                    .cellBackground()
                }
            }
        }
        .groupedPage()
        .navigationTitle("Request Form")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if saving {
                    ProgressView()
                } else {
                    Button(token == nil ? "Create" : "Save", action: save)
                        .disabled(!loaded || listId.isEmpty)
                        .accessibilityIdentifier("boardsettings.form.save")
                }
            }
        }
        .boardSettingsError($error)
        .task { await load() }
    }

    private func load() async {
        do {
            facts = try await model.facts(boardId)
            let f = try await model.query("forms:forBoard", ["boardId": .string(boardId)])
            if f.isNull {
                token = nil
                enabled = true
                title = String(localized: "Request for \(facts.name)")
                intro = ""
                listId = facts.lists.first?.id ?? ""
                fieldIds = []
            } else {
                token = f["token"].string
                enabled = f["enabled"].bool ?? true
                title = f["title"].string ?? ""
                intro = f["intro"].string ?? ""
                listId = f["listId"].string ?? facts.lists.first?.id ?? ""
                if !facts.lists.contains(where: { $0.id == listId }) { listId = facts.lists.first?.id ?? "" }
                fieldIds = f["fieldIds"].array.compactMap(\.string)
            }
        } catch { self.error = errorText(error) }
        loaded = true
    }

    private func save() {
        saving = true
        Task {
            defer { saving = false }
            do {
                let r = try await model.mutation("forms:save", [
                    "boardId": .string(boardId), "enabled": .bool(enabled), "title": .string(title), "intro": .string(intro),
                    "listId": .string(listId), "fieldIds": .array(fieldIds.map { .string($0) }),
                ])
                token = r["token"].string ?? token
                Haptics.success()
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
