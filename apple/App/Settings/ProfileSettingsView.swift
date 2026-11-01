import PhotosUI
import SwiftUI
import TaskeniKit

/// How you appear to teammates: photo, name, job title, and your time zone.
struct ProfileSettingsView: View {
    private var account: AccountStore { AccountStore.shared }
    @State private var name = ""
    @State private var title = ""
    @State private var timezone = TimeZone.current.identifier
    @State private var loadedFor: String?
    @State private var photo: PhotosPickerItem?
    @State private var saving = false
    @State private var error: String?
    @Environment(\.dismiss) private var dismiss

    private var dirty: Bool {
        guard let me = account.me else { return false }
        return name != me.name || title != (me.title ?? "") || timezone != (me.timezone ?? TimeZone.current.identifier)
    }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 12) {
                    Avatar(name: name.isEmpty ? (account.me?.name ?? "You") : name, color: account.me?.color ?? "teal", image: account.me?.avatar, size: 96)
                    HStack(spacing: 10) {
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
                }
                LabeledContent("Job title") {
                    TextField("Design lead", text: $title)
                        .multilineTextAlignment(.trailing)
                        .textContentType(.jobTitle)
                }
                LabeledContent("Email", value: account.account?.email ?? "")
                TimeZoneRow(title: "Time zone", selection: $timezone)
            } footer: {
                Text("Contact support to change your email.")
            }
        }
        .settingsPage("Profile")
        .settingsActions {
            SettingsAction(.confirmationAction, hidesUntilEnabled: true) {
                if saving { TKSpinner().foregroundStyle(TK.ink3) } else {
                    Button("Save") {
                        run {
                            try await account.saveProfile(name: name, title: title, timezone: timezone)
                            AppState.shared.toast = ToastMessage(text: "Profile saved", icon: "checkmark.circle.fill")
                            dismiss()
                        }
                    }
                    .disabled(!dirty)
                }
            }
        }
        .tkUnsavedChanges(dirty) {
            let account = AccountStore.shared
            Task { try? await account.saveProfile(name: name, title: title, timezone: timezone) }
        }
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
        .errorAlert($error)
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
