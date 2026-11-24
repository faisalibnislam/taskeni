import PhotosUI
import SwiftUI
import TaskeniKit

/// Workspace › Workspace Settings: picture, name, time zone and default visibility (owners and admins),
/// team numbers, Keni AI, ownership, a new workspace, and deleting or leaving.
struct SettingsWorkspaceView: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var name = ""
    @State private var timezone = ""
    @State private var visibility = "workspace"
    @State private var filledFor: String?
    @State private var saving = false
    @State private var photo: PhotosPickerItem?
    @State private var photoWorking = false
    @State private var choosingOwner = false
    @State private var creating = false
    @State private var confirm: SettingsConfirm?
    @State private var working = false
    @State private var error: String?
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var nameFocused: Bool

    private var readOnly: Bool { !account.canManage }

    private var dirty: Bool {
        guard let ws = account.workspace else { return false }
        return name != ws.name || timezone != (ws.timezone ?? "") || visibility != (ws.defaultVisibility ?? "workspace")
    }

    var body: some View {
        Group {
            if let ws = account.workspace {
                form(ws)
            } else {
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity).background(Palette.background)
            }
        }
        .settingsPage(SettingsPage.workspace.workspaceTitle)
        .task {
            await SettingsLoader.load()
            if !SettingsDemo.isOn { await account.loadWorkspace() }
            fill()
        }
        .onChange(of: account.workspace?.id) { _, _ in fill() }
        .onChange(of: nameFocused) { was, now in if was, !now { save() } }
        .onChange(of: timezone) { _, _ in save() }
        .onChange(of: visibility) { _, _ in save() }
        .onChange(of: photo) { _, item in if let item { loadPhoto(item) } }
        .onDisappear { if dirty { save() } }
        .sheet(isPresented: $choosingOwner) {
            PeoplePickerSheet(title: String(localized: "New Owner"), people: otherMembers, selected: [], multiple: false) { ids in
                guard let id = ids.first, let p = account.users[id] else { return }
                Task {
                    try? await Task.sleep(for: .milliseconds(350))
                    askTransfer(to: p)
                }
            }
        }
        .sheet(isPresented: $creating) { SettingsNewWorkspaceSheet(timezone: account.workspace?.timezone) }
        .settingsConfirm($confirm)
        .settingsError($error, title: String(localized: "Couldn't Save the Change"))
    }

    private var otherMembers: [TKPickPerson] {
        account.members.filter { $0.id != account.me?.id && $0.deleted != true }
            .map { TKPickPerson(id: $0.id, name: $0.name, color: $0.color ?? "gray", avatar: $0.avatar, detail: $0.title) }
    }

    private func form(_ ws: AccountStore.Workspace) -> some View {
        Form {
            Section {
                VStack(spacing: 12) {
                    WorkspaceTile(name: ws.name, picture: account.workspacePicture, size: 72)
                        .overlay { if photoWorking { ProgressView() } }
                    Text(ws.name).font(.title3.weight(.semibold)).foregroundStyle(Palette.ink)
                    if !readOnly {
                        HStack(spacing: 20) {
                            PhotosPicker(selection: $photo, matching: .images) {
                                Text(ws.avatar == nil ? "Add Picture" : "Change Picture").frame(minHeight: Metrics.touch)
                            }
                            if ws.avatar != nil {
                                Button("Remove", role: .destructive) { setPicture(nil) }.frame(minHeight: Metrics.touch)
                            }
                        }
                        .buttonStyle(.borderless)
                        .disabled(photoWorking)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 6)
            }
            .listRowBackground(Color.clear)

            Section {
                LabeledContent("Name") {
                    TextField("Name", text: $name, prompt: Text("Workspace name"), axis: .vertical)
                        .onChange(of: name) { _, v in
                            // Return ends the edit (the field wraps, so it would add a line).
                            if v.contains("\n") { name = v.replacingOccurrences(of: "\n", with: ""); dismissKeyboard() }
                        }
                        .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                        .focused($nameFocused)
                        .submitLabel(.done)
                        .onSubmit { save() }
                        .disabled(readOnly)
                }
                SettingsTimeZoneRow(selection: $timezone, disabled: readOnly)
                Picker("New Boards Are Visible To", selection: $visibility) {
                    Text("Everyone Here").tag("workspace")
                    Text("Only People I Add").tag("private")
                }
                .disabled(readOnly)
            } header: {
                Text("General")
            } footer: {
                Text(readOnly ? "Owners and admins manage the workspace." : "Due dates and reminders use the workspace's time zone.")
            }
            .cellBackground()

            Section("Team") {
                SettingsStatsRow(stats: [
                    (String(localized: "Members"), ws.memberIds?.count ?? 0),
                    (String(localized: "Invited"), account.invitations.filter { $0.status == "pending" }.count),
                    (String(localized: "Boards"), account.boardCount),
                    (String(localized: "Private"), account.privateBoardCount),
                ])
                NavigationLink(value: Route.section(.admin(.members))) { Text("Members and Invitations") }
            }
            .cellBackground()

            if let ai = account.ai, ai["configured"].bool == true {
                Section {
                    Toggle("Keni AI for Everyone", isOn: Binding(get: { ai["enabled"].bool ?? false }, set: { setAI($0) })).toggleStyle(TaskeniSwitchStyle())
                        .disabled(!account.canManage)
                } header: {
                    Text("Keni AI")
                } footer: {
                    Text("Catch-ups, task breakdowns, smart search and the assistant.")
                }
                .cellBackground()
            }

            if account.isOwner {
                Section {
                    Button("Transfer Ownership…") { choosingOwner = true }
                        .disabled((ws.memberIds?.count ?? 0) < 2 || working)
                } header: {
                    Text("Ownership")
                } footer: {
                    Text("You stay on as an admin.")
                }
                .cellBackground()
            }

            Section {
                Button { creating = true } label: { Label("New Workspace", lucide: "plus") }
            } footer: {
                Text("You become its owner.")
            }
            .cellBackground()

            Section {
                if account.isOwner {
                    SettingsActionButton(title: String(localized: "Delete Workspace"), role: .destructive, working: working) { askDelete(ws) }
                        .disabled(working)
                } else {
                    SettingsActionButton(title: String(localized: "Leave Workspace"), role: .destructive, working: working) { askLeave(ws) }
                        .disabled(working)
                }
            } footer: {
                Text(account.isOwner ? "Deleted for everyone, for good." : "You lose access to its boards.")
            }
            .cellBackground()
        }
    }

    private func fill() {
        guard let ws = account.workspace, filledFor != ws.id else { return }
        filledFor = ws.id
        name = ws.name
        timezone = ws.timezone ?? ""
        visibility = ws.defaultVisibility ?? "workspace"
    }

    private func save() {
        guard filledFor != nil, dirty, !saving, !readOnly, let ws = account.workspace else { return }
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            name = ws.name
            return
        }
        saving = true
        let (n, z, v) = (name, timezone, visibility)
        Task {
            defer { saving = false }
            if let e = await SettingsDemo.attempt({ try await account.saveWorkspace(name: n, timezone: z, visibility: v) }) {
                error = e
            } else if !SettingsDemo.isOn {
                SettingsDemo.toast(String(localized: "Saved"))
            }
        }
    }

    private func loadPhoto(_ item: PhotosPickerItem) {
        photo = nil
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                error = String(localized: "That picture couldn't be opened.")
                return
            }
            setPicture(image)
        }
    }

    private func setPicture(_ image: UIImage?) {
        photoWorking = true
        Task {
            defer { photoWorking = false }
            if let e = await SettingsDemo.attempt({ try await account.setAvatar(image, workspace: true) }) { error = e }
        }
    }

    private func setAI(_ on: Bool) {
        Task {
            if let e = await SettingsDemo.attempt({ try await account.setAI(on) }) { error = e }
        }
    }

    private func askTransfer(to p: AccountStore.Profile) {
        confirm = SettingsConfirm(
            title: String(localized: "Make \(p.name) the Owner?"),
            message: String(localized: "They can delete the workspace. You stay on as an admin."),
            action: String(localized: "Transfer Ownership")) { _ in
                perform(ok: String(localized: "\(p.name) owns the workspace now")) { try await account.transferOwnership(to: p.id) }
            }
    }

    private func askDelete(_ ws: AccountStore.Workspace) {
        confirm = SettingsConfirm(
            title: String(localized: "Delete \(ws.name)?"),
            message: String(localized: "Everything in it is removed for everyone. Type its name to confirm."),
            action: String(localized: "Delete Workspace"), field: String(localized: "Workspace name")) { typed in
                guard typed.trimmingCharacters(in: .whitespaces) == ws.name else {
                    error = String(localized: "Type the workspace's name exactly to delete it.")
                    return
                }
                perform(ok: nil) { try await account.deleteWorkspace() }
            }
    }

    private func askLeave(_ ws: AccountStore.Workspace) {
        confirm = SettingsConfirm(
            title: String(localized: "Leave \(ws.name)?"),
            message: String(localized: "You lose access to its boards. The owner can invite you back."),
            action: String(localized: "Leave Workspace")) { _ in
                perform(ok: nil) { try await account.leaveWorkspace() }
            }
    }

    private func perform(ok: String?, _ work: @escaping () async throws -> Void) {
        working = true
        Task {
            defer { working = false }
            if let e = await SettingsDemo.attempt(work) {
                error = e
            } else if let ok, !SettingsDemo.isOn {
                SettingsDemo.toast(ok)
            }
        }
    }
}

/// Four numbers side by side (Members, Invited, Boards, Private); stacked at large text sizes.
struct SettingsStatsRow: View {
    let stats: [(String, Int)]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let columns = typeSize.isAccessibilitySize ? 2 : stats.count
        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            ForEach(Array(stride(from: 0, to: stats.count, by: columns)), id: \.self) { start in
                GridRow {
                    ForEach(stats[start..<min(start + columns, stats.count)], id: \.0) { s in
                        VStack(spacing: 2) {
                            Text("\(s.1)").font(.title2.monospacedDigit().weight(.semibold)).foregroundStyle(Palette.ink)
                            Text(s.0).font(.footnote).foregroundStyle(Palette.secondary)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(s.0): \(s.1)")
                    }
                }
            }
        }
        .padding(.vertical, 6)
    }
}

/// A new workspace: its name and time zone. You own it, and the app moves into it.
struct SettingsNewWorkspaceSheet: View {
    var timezone: String?
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var zone = ""
    @State private var working = false
    @State private var error: String?
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Workspace Name", text: $name)
                        .focused($focused)
                        .submitLabel(.done)
                        .onSubmit { create() }
                    SettingsTimeZoneRow(selection: $zone)
                } footer: {
                    Text("You become its owner.")
                }
                .cellBackground()
            }
            .groupedSheet()
            .navigationTitle("New Workspace")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", role: .cancel) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    if working { ProgressView() } else {
                        Button("Create", role: .confirm) { create() }
                            .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            .onAppear {
                if zone.isEmpty { zone = timezone ?? TimeZone.current.identifier }
                focused = true
            }
            .settingsError($error, title: String(localized: "Couldn't Create the Workspace"))
        }
        .presentationDetents([.medium, .large])
    }

    private func create() {
        let n = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !n.isEmpty, !working else { return }
        working = true
        Task {
            defer { working = false }
            if let e = await SettingsDemo.attempt({ try await AccountStore.shared.createWorkspace(name: n, timezone: zone) }) {
                error = e
            } else {
                if !SettingsDemo.isOn { SettingsDemo.toast(String(localized: "\(n) created")) }
                dismiss()
            }
        }
    }
}

/// Settings › Switch Workspace: invitations for you, and every workspace you're in.
struct SettingsWorkspacesView: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var working: String?
    @State private var creating = false
    @State private var error: String?

    var body: some View {
        List {
            if !account.myInvitations.isEmpty {
                Section("Invitations for You") {
                    ForEach(account.myInvitations) { inv in invitationRow(inv).cellBackground() }
                }
            }
            Section {
                ForEach(account.memberWorkspaces) { ws in workspaceRow(ws).cellBackground() }
            } header: {
                Text("Your Workspaces")
            } footer: {
                Text("The app shows one workspace at a time. Tap another to switch.")
            }
            Section {
                Button { creating = true } label: { Label("New Workspace…", lucide: "plus") }
                    .cellBackground()
            }
        }
        .listStyle(.insetGrouped)
        .settingsPage(String(localized: "Switch Workspace"))
        .task { await SettingsLoader.load() }
        .refreshable { await SettingsLoader.load(force: true) }
        .sheet(isPresented: $creating) { SettingsNewWorkspaceSheet(timezone: account.workspace?.timezone) }
        .settingsError($error)
    }

    private func invitationRow(_ inv: AccountStore.Invitation) -> some View {
        let ws = account.workspaces.first { $0.id == inv.wsId }
        let from = inv.invitedBy.flatMap { account.users[$0]?.name }
        let detail = String(localized: "As \(SettingsRoleTag.label(inv.role).lowercased())") + (from.map { String(localized: " · from \($0)") } ?? "")
        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                WorkspaceTile(name: ws?.name ?? "?", picture: account.picture(of: ws), size: 36)
                SettingsTwoLine(ws?.name ?? String(localized: "A workspace"), detail: detail)
            }
            .accessibilityElement(children: .combine)
            HStack(spacing: 10) {
                Button("Join") { run(inv.id) { try await account.accept(inv) } }
                    .buttonStyle(.prominent)
                Button("Decline") { run(inv.id) { try await account.decline(inv) } }
                    .buttonStyle(.bordered)
                if working == inv.id { ProgressView() }
            }
            .controlSize(.small)
            .disabled(working != nil)
        }
        .padding(.vertical, 4)
    }

    private func workspaceRow(_ ws: AccountStore.Workspace) -> some View {
        let current = ws.id == account.wsId
        let count = ws.memberIds?.count ?? 0
        return Button {
            guard !current else { return }
            run(ws.id, ok: String(localized: "Now in \(ws.name)")) { try await account.switchWorkspace(to: ws.id, name: ws.name) }
        } label: {
            HStack(spacing: 12) {
                WorkspaceTile(name: ws.name, picture: account.picture(of: ws), size: 36)
                SettingsTwoLine(ws.name, detail: String(localized: "\(count) \(count == 1 ? "person" : "people")"))
                Spacer()
                if working == ws.id {
                    ProgressView()
                } else if current {
                    Image(lucide: "check").foregroundStyle(Palette.accent)
                } else {
                    SettingsRoleTag(role: account.me.flatMap { ws.roles?[$0.id] } ?? "member")
                }
            }
            .contentShape(Rectangle())
        }
        .disabled(working != nil)
        .accessibilityValue(current ? Text("Current workspace") : Text(""))
        .accessibilityAddTraits(current ? .isSelected : [])
    }

    private func run(_ id: String, ok: String? = nil, _ work: @escaping () async throws -> Void) {
        working = id
        Task {
            defer { working = nil }
            if let e = await SettingsDemo.attempt(work) {
                error = e
            } else if let ok, !SettingsDemo.isOn {
                SettingsDemo.toast(ok)
            }
        }
    }
}
