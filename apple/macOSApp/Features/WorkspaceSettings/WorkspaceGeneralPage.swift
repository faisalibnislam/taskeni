import AppKit
import PhotosUI
import SwiftUI
import TaskeniKit
import UniformTypeIdentifiers

/// Workspace › Workspace: picture, name, time zone and default visibility (owners and admins),
/// team numbers, your workspaces and invitations, a new workspace, ownership, leaving or deleting.
struct WorkspaceGeneralPage: View {
    private var account: AccountStore { AccountStore.shared }
    @Environment(\.showWorkspacePage) private var showPage
    @State private var name = ""
    @State private var timezone = ""
    @State private var visibility = "workspace"
    @State private var filledFor: String?
    @State private var saving = false
    @State private var photo: PhotosPickerItem?
    @State private var photoWorking = false
    @State private var creating = false
    @State private var confirm: SettingsConfirm?
    @State private var working: String?
    @State private var error: String?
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
                ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
            }
        }
        .workspacePage()
        .task {
            await SettingsLoader.load()
            if !SettingsDemo.isOn { await account.loadWorkspace() }
            fill()
        }
        .onChange(of: account.workspace?.id) { _, _ in filledFor = nil; fill() }
        .onChange(of: nameFocused) { was, now in if was, !now { save() } }
        .onChange(of: timezone) { _, _ in save() }
        .onChange(of: visibility) { _, _ in save() }
        .onChange(of: photo) { _, item in if let item { loadPhoto(item) } }
        .onDisappear { if dirty { save() } }
        .sheet(isPresented: $creating) { WorkspaceNewSheet(timezone: account.workspace?.timezone) }
        .settingsConfirm($confirm)
        .settingsError($error, title: String(localized: "Couldn't Save the Change"))
    }

    private func form(_ ws: AccountStore.Workspace) -> some View {
        Form {
            Section {
                HStack(spacing: 16) {
                    WorkspaceTile(name: ws.name, picture: account.workspacePicture, size: 64)
                        .overlay { if photoWorking { ProgressView().controlSize(.small) } }
                    VStack(alignment: .leading, spacing: 6) {
                        Text(ws.name).font(.title2.weight(.semibold)).foregroundStyle(Palette.ink)
                        Text("\(SettingsRoleTag.label(account.myRole)) · \(SettingsTimeZoneRow.label(ws.timezone ?? ""))")
                            .font(.subheadline).foregroundStyle(Palette.secondary)
                        if !readOnly {
                            HStack(spacing: 8) {
                                Button(ws.avatar == nil ? "Choose Picture…" : "Change Picture…") { choosePicture() }
                                    .accessibilityIdentifier("workspace.picture.choose")
                                PhotosPicker(selection: $photo, matching: .images) { Text("From Photos…") }
                                if ws.avatar != nil {
                                    Button("Remove", role: .destructive) { setPicture(nil) }
                                }
                            }
                            .controlSize(.small)
                            .disabled(photoWorking)
                        }
                    }
                }
                .padding(.vertical, 4)
                .dropDestination(for: Data.self) { items, _ in
                    guard !readOnly, let data = items.first, let image = NSImage(data: data) else { return false }
                    setPicture(image)
                    return true
                }
            }

            Section {
                TextField("Name", text: $name, prompt: Text("Workspace name"))
                    .focused($nameFocused)
                    .onSubmit { save() }
                    .disabled(readOnly)
                    .accessibilityIdentifier("workspace.name")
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
                    .foregroundStyle(Palette.secondary)
            }

            Section("Team") {
                WorkspaceStatsRow(stats: [
                    (String(localized: "Members"), ws.memberIds?.count ?? 0),
                    (String(localized: "Invited"), account.invitations.filter { $0.status == "pending" }.count),
                    (String(localized: "Boards"), account.boardCount),
                    (String(localized: "Private Boards"), account.privateBoardCount),
                ])
                Button("Members and Invitations…") { showPage(.members) }
            }

            if !account.myInvitations.isEmpty {
                Section("Invitations for You") {
                    ForEach(account.myInvitations) { invitationRow($0) }
                }
            }

            Section {
                ForEach(account.memberWorkspaces) { workspaceRow($0) }
                Button { creating = true } label: { Label("New Workspace…", lucide: "plus") }
                    .accessibilityIdentifier("workspace.new")
            } header: {
                Text("Your Workspaces")
            } footer: {
                Text("Taskeni shows one workspace at a time. Switch here or from the workspace menu at the top of the sidebar.")
                    .foregroundStyle(Palette.secondary)
            }

            if account.isOwner {
                Section {
                    LabeledContent {
                        Menu("Choose Member…") {
                            ForEach(otherMembers) { p in
                                Button(p.name) { askTransfer(to: p) }
                            }
                        }
                        .fixedSize()
                        .disabled(otherMembers.isEmpty || working != nil)
                    } label: {
                        SettingsTwoLine(String(localized: "Transfer Ownership"), detail: String(localized: "You stay on as an admin."))
                    }
                } header: {
                    Text("Ownership")
                }
            }

            Section {
                LabeledContent {
                    if account.isOwner {
                        SettingsActionButton(title: String(localized: "Delete Workspace…"), role: .destructive, working: working == "leave") { askDelete(ws) }
                    } else {
                        SettingsActionButton(title: String(localized: "Leave Workspace…"), role: .destructive, working: working == "leave") { askLeave(ws) }
                    }
                } label: {
                    SettingsTwoLine(account.isOwner ? String(localized: "Delete This Workspace") : String(localized: "Leave This Workspace"),
                                    detail: account.isOwner ? String(localized: "Deleted for everyone, for good.") : String(localized: "You lose access to its boards."))
                }
                .disabled(working != nil)
            }
        }
    }

    private var otherMembers: [AccountStore.Profile] {
        account.members.filter { $0.id != account.me?.id && $0.deleted != true }
    }

    // MARK: rows

    private func invitationRow(_ inv: AccountStore.Invitation) -> some View {
        let ws = account.workspaces.first { $0.id == inv.wsId }
        let from = inv.invitedBy.flatMap { account.users[$0]?.name }
        let detail = String(localized: "As \(SettingsRoleTag.label(inv.role).lowercased())") + (from.map { String(localized: " · from \($0)") } ?? "")
        return HStack(spacing: 10) {
            WorkspaceTile(name: ws?.name ?? "?", picture: account.picture(of: ws), size: 28)
            SettingsTwoLine(ws?.name ?? String(localized: "A workspace"), detail: detail)
            Spacer()
            if working == inv.id { ProgressView().controlSize(.small) }
            Button("Decline") { run(inv.id) { try await account.decline(inv) } }
            Button("Join") { run(inv.id, ok: String(localized: "Joined \(ws?.name ?? "the workspace")")) { try await account.accept(inv) } }
                .buttonStyle(.prominent)
        }
        .controlSize(.small)
        .disabled(working != nil)
        .accessibilityElement(children: .contain)
    }

    private func workspaceRow(_ ws: AccountStore.Workspace) -> some View {
        let current = ws.id == account.wsId
        let count = ws.memberIds?.count ?? 0
        return HStack(spacing: 10) {
            WorkspaceTile(name: ws.name, picture: account.picture(of: ws), size: 28)
            SettingsTwoLine(ws.name, detail: String(localized: "\(count) \(count == 1 ? "person" : "people") · \(SettingsRoleTag.label(account.me.flatMap { ws.roles?[$0.id] }))"))
            Spacer()
            if working == ws.id {
                ProgressView().controlSize(.small)
            } else if current {
                Label("Current", lucide: "check")
                    .labelStyle(.titleAndIcon)
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondary)
            } else {
                Button("Switch") {
                    run(ws.id, ok: String(localized: "Now in \(ws.name)")) { try await account.switchWorkspace(to: ws.id, name: ws.name) }
                }
                .controlSize(.small)
                .disabled(working != nil)
            }
        }
        .accessibilityElement(children: .contain)
        .accessibilityValue(current ? Text("Current workspace") : Text(""))
    }

    // MARK: actions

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

    private func choosePicture() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.image]
        panel.allowsMultipleSelection = false
        panel.message = String(localized: "Choose a picture for the workspace.")
        guard panel.runModal() == .OK, let url = panel.url else { return }
        guard let image = NSImage(contentsOf: url) else {
            error = String(localized: "That picture couldn't be opened.")
            return
        }
        setPicture(image)
    }

    private func loadPhoto(_ item: PhotosPickerItem) {
        photo = nil
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self), let image = NSImage(data: data) else {
                error = String(localized: "That picture couldn't be opened.")
                return
            }
            setPicture(image)
        }
    }

    private func setPicture(_ image: NSImage?) {
        photoWorking = true
        Task {
            defer { photoWorking = false }
            if let e = await SettingsDemo.attempt({ try await account.setAvatar(image, workspace: true) }) { error = e }
        }
    }

    private func askTransfer(to p: AccountStore.Profile) {
        confirm = SettingsConfirm(
            title: String(localized: "Make \(p.name) the Owner?"),
            message: String(localized: "They can delete the workspace. You stay on as an admin."),
            action: String(localized: "Transfer Ownership")) { _ in
                run("leave", ok: String(localized: "\(p.name) owns the workspace now")) { try await account.transferOwnership(to: p.id) }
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
                run("leave") { try await account.deleteWorkspace() }
            }
    }

    private func askLeave(_ ws: AccountStore.Workspace) {
        confirm = SettingsConfirm(
            title: String(localized: "Leave \(ws.name)?"),
            message: String(localized: "You lose access to its boards. The owner can invite you back."),
            action: String(localized: "Leave Workspace")) { _ in
                run("leave") { try await account.leaveWorkspace() }
            }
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

/// Numbers side by side (Members, Invited, Boards, Private); two to a row at large text sizes.
struct WorkspaceStatsRow: View {
    let stats: [(String, Int)]
    @Environment(\.dynamicTypeSize) private var typeSize

    var body: some View {
        let columns = typeSize >= .xxLarge ? 2 : stats.count
        Grid(horizontalSpacing: 12, verticalSpacing: 12) {
            ForEach(Array(stride(from: 0, to: stats.count, by: columns)), id: \.self) { start in
                GridRow {
                    ForEach(stats[start..<min(start + columns, stats.count)], id: \.0) { s in
                        VStack(spacing: 2) {
                            Text("\(s.1)").font(.title2.monospacedDigit().weight(.semibold)).foregroundStyle(Palette.ink)
                            Text(s.0).font(.subheadline).foregroundStyle(Palette.secondary).multilineTextAlignment(.center)
                        }
                        .frame(maxWidth: .infinity)
                        .accessibilityElement(children: .ignore)
                        .accessibilityLabel("\(s.0): \(s.1)")
                    }
                }
            }
        }
        .padding(.vertical, 4)
    }
}

/// A new workspace: its name and time zone. You own it, and the app moves into it.
struct WorkspaceNewSheet: View {
    var timezone: String?
    @Environment(\.dismiss) private var dismiss
    @State private var name = ""
    @State private var zone = ""
    @State private var working = false
    @State private var error: String?
    @FocusState private var focused: Bool

    var body: some View {
        VStack(spacing: 0) {
            Form {
                Section {
                    TextField("Name", text: $name, prompt: Text("Workspace name"))
                        .focused($focused)
                        .onSubmit { create() }
                        .accessibilityIdentifier("workspace.new.name")
                    SettingsTimeZoneRow(selection: $zone)
                } header: {
                    Text("New Workspace").font(.headline)
                } footer: {
                    Text("You become its owner, and Taskeni switches to it.").foregroundStyle(Palette.secondary)
                }
            }
            .workspaceSheet(minHeight: 200)
            WorkspaceSheetButtons(confirm: String(localized: "Create"), working: working,
                                  disabled: name.trimmingCharacters(in: .whitespaces).isEmpty,
                                  cancel: { dismiss() }, run: create)
        }
        .onAppear {
            if zone.isEmpty { zone = timezone ?? TimeZone.current.identifier }
            focused = true
        }
        .settingsError($error, title: String(localized: "Couldn't Create the Workspace"))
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

/// Cancel and the default action along a sheet's bottom edge, as Mac sheets place them.
struct WorkspaceSheetButtons: View {
    let confirm: String
    var working = false
    var disabled = false
    var destructive = false
    let cancel: () -> Void
    let run: () -> Void

    var body: some View {
        HStack {
            if working { ProgressView().controlSize(.small) }
            Spacer()
            Button("Cancel", role: .cancel, action: cancel)
                .keyboardShortcut(.cancelAction)
            Button(confirm, role: destructive ? .destructive : nil, action: run)
                .keyboardShortcut(.defaultAction)
                .disabled(disabled || working)
                .accessibilityIdentifier("workspace.sheet.confirm")
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .padding(.top, 4)
    }
}

/// A sheet's single Done button (after something was created and shown once).
struct WorkspaceSheetDone: View {
    let done: () -> Void

    var body: some View {
        HStack {
            Spacer()
            Button("Done", action: done)
                .keyboardShortcut(.defaultAction)
                .accessibilityIdentifier("workspace.sheet.done")
        }
        .padding(.horizontal, 20)
        .padding(.bottom, 16)
        .padding(.top, 4)
    }
}
