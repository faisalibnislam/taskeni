import PhotosUI
import SwiftUI
import TaskeniKit

/// The workspace this device is in: picture, name, time zone, default board visibility, Keni AI,
/// ownership, leaving and deleting.
struct WorkspaceSettingsView: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var name = ""
    @State private var timezone = TimeZone.current.identifier
    @State private var visibility = "workspace"
    @State private var loadedFor: String?
    @State private var photo: PhotosPickerItem?
    @State private var pickingOwner = false
    @State private var transferTo: AccountStore.Profile?
    @State private var confirmLeave = false
    @State private var confirmDelete = false
    @State private var deleteName = ""
    @State private var creating = false
    @State private var saving = false
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    private var ws: AccountStore.Workspace? { account.workspace }
    private var readOnly: Bool { !account.canManage }
    private var dirty: Bool {
        guard let ws else { return false }
        return name != ws.name || timezone != (ws.timezone ?? "") || visibility != (ws.defaultVisibility ?? "workspace")
    }

    var body: some View {
        Form {
            if let ws {
                Section {
                    HStack(spacing: 14) {
                        WorkspaceTile(name: ws.name, avatar: ws.avatar, size: 56)
                        VStack(alignment: .leading, spacing: 6) {
                            Text(ws.name).font(.geist(.headline)).foregroundStyle(Theme.ink)
                            if !readOnly {
                                HStack(spacing: 8) {
                                    PhotosPicker(selection: $photo, matching: .images) { Text(ws.avatar == nil ? "Add picture" : "Change") }
                                        .buttonStyle(WebButtonStyle(kind: .outline, height: 32))
                                    if ws.avatar != nil {
                                        Button("Remove", role: .destructive) { run { try await account.setAvatar(nil, workspace: true) } }
                                            .buttonStyle(WebButtonStyle(kind: .outline, height: 32))
                                    }
                                }
                                .font(.geist(.footnote).weight(.medium))
                            }
                        }
                    }
                    .padding(.vertical, 4)
                } footer: {
                    if readOnly {
                        Text("Ask an owner or admin to change workspace settings. Owner: \(account.users[ws.ownerId ?? ""]?.name ?? "—").")
                    }
                }
                Section {
                    LabeledContent("Name") {
                        TextField("Workspace name", text: $name).multilineTextAlignment(.trailing).disabled(readOnly)
                    }
                    TimeZoneRow(title: "Time zone", selection: $timezone, disabled: readOnly)
                    WebPicker("New boards are visible to", selection: $visibility) {
                        Text("Everyone here").tag("workspace")
                        Text("Only people I add").tag("private")
                    }
                    .disabled(readOnly)
                } footer: {
                    Text("Due dates and reminders are read in the workspace's time zone.")
                }
                Section {
                    LabeledContent("Members", value: "\(ws.memberIds?.count ?? 0)")
                    LabeledContent("Pending invitations", value: "\(account.invitations.filter { $0.status == "pending" }.count)")
                    LabeledContent("Boards", value: "\(account.boardCount)")
                    LabeledContent("Private boards", value: "\(account.privateBoardCount)")
                    NavigationLink("Members and invitations") { MembersView() }
                } header: {
                    Text("Team")
                }
                if let ai = account.ai, ai["configured"].bool == true {
                    Section {
                        Toggle("Keni AI", isOn: Binding(get: { ai["enabled"].bool ?? false }, set: { on in run { try await account.setAI(on) } }))
                            .tint(Theme.success)
                            .disabled(!account.canManage)
                    } footer: {
                        Text("Catch-ups, task breakdowns, smart search and the Keni assistant, for everyone in this workspace.")
                    }
                }
                if account.isOwner {
                    Section {
                        Button { pickingOwner = true } label: {
                            HStack {
                                Text("Transfer ownership…").foregroundStyle(TK.ink)
                                Spacer()
                                TKIcon("chevron-right", size: 14).foregroundStyle(TK.ink3)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(account.members.count < 2)
                        .tkSheet(isPresented: $pickingOwner, title: "New owner") {
                            TKPersonPicker(people: account.members.filter { $0.id != account.me?.id }.map {
                                TKPickPerson(id: $0.id, name: $0.name, color: $0.color ?? "gray", avatar: $0.avatar, detail: $0.title)
                            }) { picked in
                                if let p = account.members.first(where: { $0.id == picked.id }) {
                                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) { transferTo = p }
                                }
                            }
                        }
                    } header: {
                        Text("Ownership")
                    } footer: {
                        Text("You own this workspace. Transferring makes someone else the owner and leaves you an admin.")
                    }
                } else {
                    Section {
                        Button("Leave workspace", role: .destructive) { confirmLeave = true }
                    } footer: {
                        Text("You lose access to every board in \(ws.name). An owner or admin can invite you back.")
                    }
                }
                Section {
                    Button("New workspace…") { creating = true }
                } footer: {
                    Text("A separate set of boards, members and invitations. You become its owner.")
                }
                if account.isOwner {
                    Section {
                        Button("Delete workspace…", role: .destructive) { deleteName = ""; confirmDelete = true }
                    } footer: {
                        Text("Every board, list, task, comment and file in \(ws.name) is removed for everyone. This can't be undone.")
                    }
                }
            } else {
                Section { TKSpinner().foregroundStyle(TK.ink3).frame(maxWidth: .infinity) }
            }
        }
        .settingsPage("Workspace")
        .settingsActions {
            if !readOnly {
                SettingsAction(.confirmationAction) {
                    if saving { TKSpinner().foregroundStyle(TK.ink3) } else {
                        Button("Save") {
                            run {
                                try await account.saveWorkspace(name: name, timezone: timezone, visibility: visibility)
                                AppState.shared.toast = ToastMessage(text: "Workspace saved", icon: "checkmark.circle.fill")
                            }
                        }
                        .disabled(!dirty)
                    }
                }
            }
        }
        .onAppear(perform: fill)
        .onChange(of: ws) { _, _ in fill() }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            run {
                defer { photo = nil }
                guard let data = try await item.loadTransferable(type: Data.self), let image = PlatformImage(data: data) else {
                    throw ConvexClient.Failure.function("That picture couldn't be opened.")
                }
                try await account.setAvatar(image, workspace: true)
            }
        }
        .tkConfirm(isPresented: Binding(get: { transferTo != nil }, set: { if !$0 { transferTo = nil } }), title: "Make \(transferTo?.name ?? "") the owner?",
                   message: "They can delete the workspace. You stay on as an admin.", confirmTitle: "Transfer ownership", destructive: true) {
            guard let to = transferTo else { return }
            run {
                try await account.transferOwnership(to: to.id)
                AppState.shared.toast = ToastMessage(text: "\(to.name) owns the workspace now", icon: "checkmark.circle.fill")
            }
        }
        .tkConfirm(isPresented: $confirmLeave, title: "Leave \(ws?.name ?? "this workspace")?",
                   message: "You lose access to its boards. The owner can invite you back.", confirmTitle: "Leave workspace", destructive: true) {
            run { try await account.leaveWorkspace() }
        }
        .tkConfirm(isPresented: $confirmDelete, title: "Delete \(ws?.name ?? "workspace")?",
                   message: "Everything in it is removed for everyone. Type its name to confirm.", confirmTitle: "Delete", destructive: true,
                   field: $deleteName, fieldPrompt: "Workspace name") {
            guard deleteName.trimmingCharacters(in: .whitespaces) == ws?.name else {
                error = "Type the workspace's name exactly to delete it."
                return
            }
            run { try await account.deleteWorkspace() }
        }
        .tkPageCover(isPresented: $creating) { NewWorkspaceSheet() }
        .errorAlert($error)
        .task { await account.loadWorkspace() }
    }

    private func fill() {
        guard let ws, loadedFor != ws.id + ws.name + (ws.timezone ?? "") + (ws.defaultVisibility ?? "") else { return }
        loadedFor = ws.id + ws.name + (ws.timezone ?? "") + (ws.defaultVisibility ?? "")
        name = ws.name
        timezone = ws.timezone ?? TimeZone.current.identifier
        visibility = ws.defaultVisibility ?? "workspace"
    }

    private func run(_ work: @escaping () async throws -> Void) {
        saving = true
        Task {
            defer { saving = false }
            do { try await work() } catch { self.error = errorText(error) }
        }
    }
}

struct NewWorkspaceSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var timezone = AccountStore.shared.workspace?.timezone ?? TimeZone.current.identifier
    @State private var working = false
    @State private var error: String?

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Workspace name", text: $name)
                    TimeZoneRow(title: "Time zone", selection: $timezone)
                } footer: {
                    Text("A workspace holds its own boards, members and invitations. The app moves to it once it's made.")
                }
            }
            .settingsPage("New workspace")
            .settingsActions {
                SettingsAction(.cancellationAction) { Button("Cancel") { dismiss() } }
                SettingsAction(.confirmationAction) {
                    if working { TKSpinner().foregroundStyle(TK.ink3) } else {
                        Button("Create") {
                            working = true
                            Task {
                                defer { working = false }
                                do {
                                    try await AccountStore.shared.createWorkspace(name: name, timezone: timezone)
                                    AppState.shared.toast = ToastMessage(text: "\(name) created", icon: "checkmark.circle.fill")
                                    dismiss()
                                } catch { self.error = errorText(error) }
                            }
                        }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
            }
            .errorAlert($error)
        }
    }
}

/// Every workspace you're in, switching between them, and invitations waiting for you.
struct WorkspacesView: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var working: String?
    @State private var creating = false
    @State private var error: String?

    var body: some View {
        Form {
            if !account.myInvitations.isEmpty {
                Section("Invitations for you") {
                    ForEach(account.myInvitations) { inv in
                        let wsName = account.workspaces.first { $0.id == inv.wsId }?.name ?? "A workspace"
                        VStack(alignment: .leading, spacing: 8) {
                            Text(wsName).font(.geist(.headline)).foregroundStyle(Theme.ink)
                            Text("As \(RoleTag.label(inv.role).lowercased())" + (inv.invitedBy.flatMap { account.users[$0]?.name }.map { " · from \($0)" } ?? ""))
                                .font(.geist(.footnote)).foregroundStyle(Theme.ink3)
                            HStack {
                                Button("Join") { run(inv.id) { try await account.accept(inv) } }
                                    .buttonStyle(SettingsActionStyle(primary: true))
                                    .tint(Theme.action)
                                    .foregroundStyle(Theme.onAction)
                                Button("Decline") { run(inv.id) { try await account.decline(inv) } }
                                    .buttonStyle(WebButtonStyle(kind: .outline, height: 32))
                                if working == inv.id { TKSpinner().foregroundStyle(TK.ink3) }
                            }
                            .font(.geist(.subheadline).weight(.medium))
                        }
                        .padding(.vertical, 4)
                    }
                }
            }
            Section {
                ForEach(account.memberWorkspaces) { ws in
                    Button {
                        guard ws.id != account.wsId else { return }
                        run(ws.id) {
                            try await account.switchWorkspace(to: ws.id, name: ws.name)
                            AppState.shared.toast = ToastMessage(text: "Now in \(ws.name)", icon: "arrow.left.arrow.right")
                        }
                    } label: {
                        HStack(spacing: 12) {
                            WorkspaceTile(name: ws.name, avatar: ws.avatar, size: 36)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(ws.name).foregroundStyle(Theme.ink)
                                Text("\(ws.memberIds?.count ?? 0) \((ws.memberIds?.count ?? 0) == 1 ? "person" : "people")")
                                    .font(.geist(.footnote)).foregroundStyle(Theme.ink3)
                            }
                            Spacer()
                            if working == ws.id { TKSpinner().foregroundStyle(TK.ink3) }
                            else if ws.id == account.wsId { Image(systemName: "checkmark").foregroundStyle(Theme.ink).accessibilityLabel("Current workspace") }
                            else if let me = account.me { RoleTag(role: ws.roles?[me.id] ?? "member") }
                        }
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                }
            } header: {
                Text("Your workspaces")
            } footer: {
                Text("The app shows one workspace at a time. Tap another to switch.")
            }
            Section {
                Button("New workspace…") { creating = true }
            }
        }
        .settingsPage("All workspaces")
        .tkPageCover(isPresented: $creating) { NewWorkspaceSheet() }
        .errorAlert($error)
        .task { await account.load() }
        .refreshable { await account.load() }
    }

    private func run(_ id: String, _ work: @escaping () async throws -> Void) {
        working = id
        Task {
            defer { working = nil }
            do { try await work() } catch { self.error = errorText(error) }
        }
    }
}
