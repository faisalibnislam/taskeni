import PhotosUI
import SwiftUI
import TaskeniKit

/// Settings › Profile: photo, name, job title, email and time zone. Changes save on their own
/// (leaving a field, Return, picking a time zone, leaving the page), like the web app.
struct SettingsProfileView: View {
    private enum Field { case name, title }

    private var account: AccountStore { AccountStore.shared }
    @State private var name = ""
    @State private var title = ""
    @State private var timezone = ""
    @State private var filledFor: String?
    @State private var saving = false
    @State private var photo: PhotosPickerItem?
    @State private var photoWorking = false
    @State private var error: String?
    @Environment(\.dynamicTypeSize) private var typeSize
    @FocusState private var focus: Field?

    private var dirty: Bool {
        guard let me = account.me else { return false }
        return name != me.name || title != (me.title ?? "") || timezone != (me.timezone ?? "")
    }

    var body: some View {
        Form {
            Section {
                VStack(spacing: 12) {
                    let me = account.me
                    Avatar(name: me?.name ?? name, color: me?.color, image: me?.avatar, size: 96)
                        .overlay { if photoWorking { ProgressView().controlSize(.large) } }
                    PhotosPicker(selection: $photo, matching: .images) {
                        Text(me?.avatar == nil ? "Add Photo" : "Change Photo")
                            .frame(minHeight: Metrics.touch)
                    }
                    .buttonStyle(.borderless)
                    .accessibilityIdentifier("settings.profile.photo")
                    if me?.avatar != nil {
                        Button("Remove Photo", role: .destructive) { setAvatar(nil) }
                            .buttonStyle(.borderless)
                            .frame(minHeight: Metrics.touch)
                    }
                }
                .frame(maxWidth: .infinity)
                .padding(.vertical, 8)
                .disabled(photoWorking)
            }
            .listRowBackground(Color.clear)

            Section {
                LabeledContent("Name") {
                    TextField("Name", text: $name, prompt: Text("Your name"), axis: .vertical)
                        .onChange(of: name) { _, v in
                            // Return ends the edit (the field wraps, so it would add a line).
                            if v.contains("\n") { name = v.replacingOccurrences(of: "\n", with: ""); dismissKeyboard() }
                        }
                        .textContentType(.name)
                        .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                        .focused($focus, equals: .name)
                        .submitLabel(.done)
                        .onSubmit { save() }
                }
                LabeledContent("Job Title") {
                    TextField("Job Title", text: $title, prompt: Text("Design lead"), axis: .vertical)
                        .onChange(of: title) { _, v in
                            // Return ends the edit (the field wraps, so it would add a line).
                            if v.contains("\n") { title = v.replacingOccurrences(of: "\n", with: ""); dismissKeyboard() }
                        }
                        .textContentType(.jobTitle)
                        .multilineTextAlignment(typeSize.isAccessibilitySize ? .leading : .trailing)
                        .focused($focus, equals: .title)
                        .submitLabel(.done)
                        .onSubmit { save() }
                }
                LabeledContent("Email", value: account.account?.email ?? account.me?.email ?? "")
                SettingsTimeZoneRow(selection: $timezone)
            } footer: {
                Text("Contact support to change your email.")
            }
            .cellBackground()
        }
        .settingsPage(String(localized: "Profile"))
        .onAppear(perform: fill)
        .onChange(of: account.me?.id) { _, _ in fill() }
        .onChange(of: focus) { old, new in if old != nil, new == nil { save() } }
        .onChange(of: timezone) { _, _ in save() }
        .onChange(of: photo) { _, item in if let item { load(item) } }
        .onDisappear { if dirty { save() } }
        .settingsError($error, title: String(localized: "Couldn't Save the Change"))
    }

    private func fill() {
        guard let me = account.me, filledFor != me.id else { return }
        filledFor = me.id
        name = me.name
        title = me.title ?? ""
        timezone = me.timezone ?? ""
    }

    private func save() {
        guard dirty, !saving, let me = account.me else { return }
        guard !name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            name = me.name
            return
        }
        saving = true
        let (n, t, z) = (name, title, timezone)
        Task {
            defer { saving = false }
            if let e = await SettingsDemo.attempt({ try await account.saveProfile(name: n, title: t, timezone: z) }) {
                error = e
            } else if !SettingsDemo.isOn {
                SettingsDemo.toast(String(localized: "Saved"))
            }
        }
    }

    private func load(_ item: PhotosPickerItem) {
        photo = nil
        Task {
            guard let data = try? await item.loadTransferable(type: Data.self), let image = UIImage(data: data) else {
                error = String(localized: "That picture couldn't be opened.")
                return
            }
            setAvatar(image)
        }
    }

    private func setAvatar(_ image: UIImage?) {
        photoWorking = true
        Task {
            defer { photoWorking = false }
            if let e = await SettingsDemo.attempt({ try await account.setAvatar(image) }) { error = e }
        }
    }
}
