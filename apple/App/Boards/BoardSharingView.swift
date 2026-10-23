import SwiftUI
import TaskeniKit

// MARK: - share links

/// Board → Share with clients: read-only links that need no sign-in (convex/share.ts). Only a
/// fingerprint of each link is stored on the server, so this device remembers the links it made
/// to copy them again, like the web app does in its browser.
struct BoardShareLinksView: View {
    let boardId: String

    private struct ShareRow: Identifiable {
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
    @State private var links: [ShareRow] = []
    @State private var expiry = "30"
    @State private var showPeople = false
    @State private var fresh: URL?
    @State private var tokens = BoardShareLinksView.remembered()
    @State private var working = false
    @State private var revoking: ShareRow?
    @State private var error: String?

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
                Section { ProgressView().frame(maxWidth: .infinity) }
            } else if !allowed {
                Section {
                    Text("Client share links aren't included in this workspace's plan. To let a client follow along, add them to the board as a guest instead.")
                        .foregroundStyle(Theme.ink2)
                }
            } else {
                if privateBoard {
                    Section {
                        Text("This board is private, so it can’t be shared with a link, and existing links don’t work while it stays private. Make it visible to the workspace to share it.")
                            .foregroundStyle(Theme.ink2)
                    }
                } else {
                    Section {
                        WebPicker("Link expires after", selection: $expiry) {
                            Text("7 days").tag("7")
                            Text("30 days").tag("30")
                            Text("90 days").tag("90")
                            Text("Never").tag("never")
                        }
                        Toggle(isOn: $showPeople) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Show assignee names")
                                Text("First names only.").font(.geist(.footnote)).foregroundStyle(Theme.ink3)
                            }
                        }
                        .tint(Theme.success)
                        Button(action: create) {
                            HStack {
                                Label("Create link", systemImage: "link")
                                if working { Spacer(); ProgressView() }
                            }
                        }
                        .disabled(working)
                    } header: {
                        Text("New link")
                    } footer: {
                        Text("A read-only view of this board that needs no sign-in: lists, task titles, due dates, labels and checklist progress. Never comments, files, time logs or descriptions. Hidden from search engines.")
                    }
                    if let fresh {
                        Section("Your new link") {
                            Text(fresh.absoluteString).font(.geist(.footnote).monospaced()).textSelection(.enabled).foregroundStyle(Theme.ink)
                            ShareLink(item: fresh) { Label("Share link", systemImage: "square.and.arrow.up") }
                            Button { copy(fresh) } label: { Label("Copy link", systemImage: "doc.on.doc") }
                        }
                    }
                }
                Section {
                    if links.isEmpty {
                        Text("No active links. Links you create show here with their view count.").foregroundStyle(Theme.ink3)
                    }
                    ForEach(links) { l in
                        VStack(alignment: .leading, spacing: 3) {
                            Text("…/s/\(l.prefix)…").font(.geist(.body).monospaced()).foregroundStyle(Theme.ink)
                            Text(meta(l)).font(.geist(.footnote)).foregroundStyle(Theme.ink3)
                        }
                        .swipeActions {
                            Button("Revoke", role: .destructive) { revoking = l }.tint(Theme.destructiveFill)
                        }
                        .contextMenu {
                            if let t = tokens[l.id] {
                                ShareLink(item: url(t)) { Label("Share link", systemImage: "square.and.arrow.up") }
                                Button { copy(url(t)) } label: { Label("Copy link", systemImage: "doc.on.doc") }
                            }
                            Button(role: .destructive) { revoking = l } label: { Label("Revoke", systemImage: "xmark.circle") }
                        }
                    }
                } header: {
                    Text("Active links")
                } footer: {
                    if links.contains(where: { tokens[$0.id] == nil }) {
                        Text("Press and hold a link to copy or revoke it. Links made on another device can't be copied here: only a fingerprint of each link is stored. Make a new one if you need it again.")
                    } else if !links.isEmpty {
                        Text("Press and hold a link to copy, share or revoke it.")
                    }
                }
            }
        }
        .settingsPage("Share with clients")
        .confirmationDialog("Revoke this link?", isPresented: Binding(get: { revoking != nil }, set: { if !$0 { revoking = nil } }), titleVisibility: .visible) {
            Button("Revoke link", role: .destructive) {
                guard let l = revoking else { return }
                Task {
                    do {
                        try await AppState.shared.session.convex()?.mutation("share:revoke", ["id": .string(l.id)])
                        AppState.shared.toast = ToastMessage(text: "Link revoked. It stopped working right away.")
                        await load()
                    } catch { self.error = errorText(error) }
                }
            }
        } message: {
            Text("Anyone using it sees that the link has expired.")
        }
        .errorAlert($error)
        .task { await load() }
        .refreshable { await load() }
    }

    private func meta(_ l: ShareRow) -> String {
        let day = { (ms: Double) in Date(ms: ms).formatted(date: .abbreviated, time: .omitted) }
        return ["Created " + day(l.createdAt), l.expiresAt.map { "expires " + day($0) } ?? "never expires",
                l.views == 1 ? "1 view" : "\(l.views) views", l.showPeople ? "shows names" : nil].compactMap { $0 }.joined(separator: " · ")
    }

    private func copy(_ u: URL) {
        Clipboard.copy(u)
        Haptics.success()
        AppState.shared.toast = ToastMessage(text: "Link copied", icon: "link")
    }

    private func load() async {
        do {
            guard let client = AppState.shared.session.convex() else { throw ConvexClient.Failure.signedOut }
            let r = try await client.query("share:list", ["boardId": .string(boardId)])
            allowed = r["allowed"].bool ?? false
            privateBoard = r["privateBoard"].bool ?? false
            links = r["links"].array.compactMap { l in
                guard let id = l["id"].string else { return nil }
                return ShareRow(id: id, prefix: l["prefix"].string ?? "", createdAt: l["createdAt"].double ?? 0, expiresAt: l["expiresAt"].double,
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
                guard let client = AppState.shared.session.convex() else { throw ConvexClient.Failure.signedOut }
                let r = try await client.mutation("share:create", [
                    "boardId": .string(boardId), "expiresInDays": expiry == "never" ? .null : .number(Double(expiry) ?? 30), "showPeople": .bool(showPeople),
                ])
                guard let id = r["id"].string, let token = r["token"].string else { throw ConvexClient.Failure.server("") }
                Self.remember(id, token)
                fresh = url(token)
                Haptics.success()
                await load()
            } catch { self.error = planAwareError(error, feature: "Client share links") }
        }
    }
}

// MARK: - request form

/// Board → Request form: a public page anyone can use to send a request, which becomes a task
/// (convex/forms.ts). The requester's email goes in the board's "Requester email" field.
struct BoardFormView: View {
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

    private var link: URL? { token.map { AppState.shared.server.appURL(path: "/f/\($0)") } }
    private var askable: [BoardFacts.Item] { facts.fields.filter { $0.name != "Requester email" } }

    var body: some View {
        Form {
            if !loaded {
                Section { ProgressView().frame(maxWidth: .infinity) }
            } else {
                Section {
                    Toggle(isOn: $enabled) {
                        VStack(alignment: .leading, spacing: 2) {
                            Text("Accept requests")
                            Text("Turning it off closes the link straight away.").font(.geist(.footnote)).foregroundStyle(Theme.ink3)
                        }
                    }
                    .tint(Theme.success)
                } footer: {
                    Text("Anyone with the link can send a request, no account needed. Each request becomes a task, with the requester’s email in a “Requester email” field. They get a receipt, and an email when it’s done.")
                }
                Section {
                    TextField("Form title", text: $title)
                    TextField("Tell us what you need and when. We reply within two working days.", text: $intro, axis: .vertical)
                        .lineLimit(3...8)
                } header: {
                    Text("What people see")
                }
                Section {
                    WebPicker("New requests go to", selection: $listId) {
                        ForEach(facts.lists) { Text($0.name).tag($0.id) }
                    }
                }
                Section {
                    if askable.isEmpty {
                        Text("Custom fields on this board can be added to the form. Add them to the board first.").foregroundStyle(Theme.ink3)
                    }
                    ForEach(askable) { f in
                        Toggle(f.name, isOn: Binding(get: { fieldIds.contains(f.id) }, set: { on in
                            if on { fieldIds.append(f.id) } else { fieldIds.removeAll { $0 == f.id } }
                        }))
                        .tint(Theme.success)
                    }
                } header: {
                    Text("Also ask for")
                }
                if let link {
                    Section {
                        Text(link.absoluteString).font(.geist(.footnote).monospaced()).textSelection(.enabled).foregroundStyle(Theme.ink)
                        ShareLink(item: link) { Label("Share link", systemImage: "square.and.arrow.up") }
                        Button {
                            Clipboard.copy(link)
                            Haptics.success()
                            AppState.shared.toast = ToastMessage(text: "Link copied", icon: "link")
                        } label: { Label("Copy link", systemImage: "doc.on.doc") }
                        Button("New link") { confirmRotate = true }
                    } header: {
                        Text("Public link")
                    } footer: {
                        Text("A new link stops the old one working.")
                    }
                }
            }
        }
        .settingsPage("Request form")
        .toolbar {
            ToolbarItem(placement: .confirmationAction) {
                if saving { ProgressView() } else {
                    Button(token == nil ? "Create" : "Save", action: save).disabled(!loaded || listId.isEmpty)
                }
            }
        }
        .confirmationDialog("Make a new link?", isPresented: $confirmRotate, titleVisibility: .visible) {
            Button("New link", role: .destructive) { rotate() }
        } message: {
            Text("The old link stops working at once. Share the new one with anyone who uses the form.")
        }
        .errorAlert($error)
        .task { await load() }
    }

    private func load() async {
        do {
            guard let client = AppState.shared.session.convex() else { throw ConvexClient.Failure.signedOut }
            facts = try await BoardFacts.load(boardId)
            let f = try await client.query("forms:forBoard", ["boardId": .string(boardId)])
            if f.isNull {
                token = nil
                enabled = true
                title = "Request for \(facts.name)"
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
                guard let client = AppState.shared.session.convex() else { throw ConvexClient.Failure.signedOut }
                let r = try await client.mutation("forms:save", [
                    "boardId": .string(boardId), "enabled": .bool(enabled), "title": .string(title), "intro": .string(intro),
                    "listId": .string(listId), "fieldIds": .array(fieldIds.map { .string($0) }),
                ])
                token = r["token"].string ?? token
                AppState.shared.toast = ToastMessage(text: enabled ? "Form saved" : "Form turned off", icon: "checkmark.circle.fill")
            } catch { self.error = errorText(error) }
        }
    }

    private func rotate() {
        Task {
            do {
                guard let client = AppState.shared.session.convex() else { throw ConvexClient.Failure.signedOut }
                let r = try await client.mutation("forms:rotate", ["boardId": .string(boardId)])
                token = r["token"].string ?? token
                AppState.shared.toast = ToastMessage(text: "New link made. The old one stopped working.")
            } catch { self.error = errorText(error) }
        }
    }
}
