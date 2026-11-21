import PhotosUI
import SwiftUI
import TaskeniKit

/// How you appear to teammates: photo, name, job title, and your time zone. Saves as you go, like
/// the web: a field when you leave it (or press Return), a picker when it changes.
struct ProfileSettingsView: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var name = ""
    @State private var title = ""
    @State private var timezone = TimeZone.current.identifier
    @State private var loadedFor: String?
    @State private var photo: PhotosPickerItem?
    @State private var saving = false
    @State private var error: String?
    @FocusState private var typing: Bool

    private var dirty: Bool {
        guard let me = account.me else { return false }
        return name != me.name || title != (me.title ?? "") || timezone != (me.timezone ?? TimeZone.current.identifier)
    }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 12) {
                    Avatar(name: name.isEmpty ? (account.me?.name ?? "You") : name, color: account.me?.color ?? "teal", image: account.me?.avatar, size: 96, square: true)
                    HStack(spacing: 12) {
                        PhotosPicker(selection: $photo, matching: .images) {
                            Text(account.me?.avatar == nil ? "Add photo" : "Change photo")
                        }
                        .buttonStyle(WebButtonStyle(kind: .outline, height: 32))
                        if account.me?.avatar != nil {
                            Button("Remove", role: .destructive) { run { try await account.setAvatar(nil) } }
                                .buttonStyle(WebButtonStyle(kind: .outline, height: 32))
                        }
                    }
                    .font(TK.Font.bodyMedium)
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .listRowBackground(Color.clear)
            }
            Section {
                LabeledContent("Name") {
                    TextField("Your name", text: $name)
                        .multilineTextAlignment(.trailing)
                        .textContentType(.name)
                        .focused($typing)
                        .submitLabel(.done)
                        .onSubmit(save)
                }
                LabeledContent("Job title") {
                    TextField("Design lead", text: $title)
                        .multilineTextAlignment(.trailing)
                        .textContentType(.jobTitle)
                        .focused($typing)
                        .submitLabel(.done)
                        .onSubmit(save)
                }
                LabeledContent("Email", value: account.account?.email ?? "")
                TimeZoneRow(title: "Time zone", selection: $timezone)
            } footer: {
                Text("Contact support to change your email.")
            }
        }
        .settingsPage("Profile")
        .onChange(of: typing) { _, now in if !now { save() } }
        .onChange(of: timezone) { _, _ in save() }
        .onDisappear { if dirty { save() } }
        .onAppear(perform: fill)
        .onChange(of: account.me) { _, _ in fill() }
        .onChange(of: photo) { _, item in
            guard let item else { return }
            run {
                defer { photo = nil }
                guard let data = try await item.loadTransferable(type: Data.self), let image = PlatformImage(data: data) else {
                    throw ConvexClient.Failure.function("That picture couldn't be opened.")
                }
                try await account.setAvatar(image)
            }
        }
        .errorAlert($error, title: "Couldn't save the change")
    }

    /// Saves what changed (a blank name isn't saved; the field goes back to the saved one).
    private func save() {
        guard dirty, !saving else { return }
        guard !name.trimmingCharacters(in: .whitespaces).isEmpty else { name = account.me?.name ?? ""; return }
        let (n, t, z) = (name, title, timezone)
        saving = true
        Task {
            defer { saving = false }
            do {
                try await account.saveProfile(name: n, title: t, timezone: z)
                AppState.shared.toast = ToastMessage(text: "Saved", icon: "checkmark.circle.fill")
            } catch { self.error = errorText(error) }
        }
    }

    private func fill() {
        guard let me = account.me, loadedFor != me.id else { return }
        loadedFor = me.id
        name = me.name
        title = me.title ?? ""
        timezone = me.timezone ?? TimeZone.current.identifier
    }

    private func run(_ work: @escaping () async throws -> Void) {
        saving = true
        Task {
            defer { saving = false }
            do { try await work() } catch { self.error = errorText(error) }
        }
    }
}
