import SwiftUI
import TaskeniKit

/// Settings › API & agents › Webhooks (owners and admins): signed event deliveries.
struct WebhooksSection: View {
    @Environment(Engine.self) private var engine
    @State private var data = ServerValue()
    @State private var adding = false

    private static let about = "Send task and comment events to your own service as signed JSON. Failed deliveries retry for about 15 hours."

    var body: some View {
        if Engine.canManageWorkspace(engine.state) {
            Group {
                switch data.phase {
                case .failed(let why): SettingsLoadError(title: "Webhooks", reason: why) { data.retry() }
                case .ready(.null): SettingsLoadError(title: "Webhooks") { data.retry() }
                default: section
                }
            }
            .loads(data, engine, "webhooks:list", engine.state.currentWorkspaceId.map { ["wsId": .string($0)] })
            .sheet(isPresented: $adding, onDismiss: { data.attempt += 1 }) { AddWebhookDialog(events: data.value?["events"].array.compactMap(\.string) ?? []) }
        } else {
            SettingsSection("Webhooks", description: Self.about, mark: .webhooks) { TKNote("Ask an owner or admin to set up webhooks.") }
        }
    }

    private var section: some View {
        let hooks = data.value?["hooks"].array.map(\.object) ?? []
        return SettingsSection("Webhooks", description: Self.about, mark: .webhooks) {
            if data.value == nil { SettingsLoading() }
            else if hooks.isEmpty { TKEmptyState(icon: "link", title: "No webhooks yet", description: "Add one to get a POST request when tasks or comments change.") }
            else { VStack(spacing: 12) { ForEach(hooks, id: \.id) { WebhookCard(hook: $0) { data.attempt += 1 } } } }
        } actions: { TKButton("Add webhook", icon: "plus", size: .sm) { adding = true }.disabled(data.value == nil || hooks.count >= 10) }
    }
}

private struct WebhookCard: View {
    let hook: Doc
    let changed: () -> Void
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @State private var showAll = false
    @State private var testing = false
    @State private var pending: Bool?
    @State private var ask: SettingsAsk?

    var body: some View {
        let active = pending ?? hook.bool("active")
        let all = hook.docs("deliveries")
        VStack(alignment: .leading, spacing: 12) {
            WrapPair(basis: 170, top: true) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(hook.string("url")).tkFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary)
                    SettingsMeta("Secret \(hook.string("secretHint")) · added \(settingsRelDate(hook.num("createdAt")))")
                }
                .fixedSize(horizontal: false, vertical: true).frame(maxWidth: .infinity, alignment: .leading)
                TKSwitch(label: "Active", isOn: Binding(get: { active }, set: setActive), size: .sm).disabled(pending != nil)
            }
            FlowRow(spacing: 8) { ForEach(hook.strings("events"), id: \.self) { TKTag(text: $0, size: .sm) } }
            VStack(alignment: .leading, spacing: 0) {
                SettingsEyebrow("Recent deliveries")
                if all.isEmpty { SettingsMeta("None yet. Send a test to check your endpoint.") }
                VStack(alignment: .leading, spacing: 8) { ForEach(showAll ? all : Array(all.prefix(5)), id: \.id) { delivery($0) } }
                if all.count > 5 { TKButton(showAll ? "Show fewer" : "Show all \(all.count)", variant: .subtle, size: .sm) { showAll.toggle() }.padding(.top, 8) }
            }
            FlowRow(spacing: 8) {
                TKButton("Send test", size: .sm, loading: testing, action: test).disabled(!active)
                TKButton("Delete", icon: "trash", variant: .destructiveSubtle, size: .sm, action: remove)
            }
        }
        .padding(16).frame(maxWidth: .infinity, alignment: .leading)
        .background(TK.surfaceSubtle, in: .rect(cornerRadius: 6))
        .overlay(RoundedRectangle(cornerRadius: 6).strokeBorder(TK.borderSubtle, lineWidth: 1))
        .contextMenu {
            Button("Send a test event", systemImage: "arrow.up.right", action: test).disabled(testing || !active)
            Button(active ? "Pause" : "Turn on", systemImage: active ? "pause" : "checkmark") { setActive(!active) }
            Button("Copy URL", systemImage: "link") { toasts.copy(hook.string("url"), "URL copied") }
            Divider()
            Button("Delete webhook", systemImage: "trash", role: .destructive, action: remove)
        }
        .settingsAsk($ask)
    }

    private func delivery(_ d: Doc) -> some View {
        let n = d.int("attempts") ?? 0
        let status = d.string("status")
        let details = [d.int("responseCode").map { "HTTP \($0)" }, "\(n) attempt" + (n == 1 ? "" : "s"), settingsRelDate(d.num("at"))].compactMap { $0 }.joined(separator: " · ")
        return VStack(alignment: .leading, spacing: 4) {
            FlowRow(spacing: 8) {
                TKTag(text: status, tone: ["ok": "green", "pending": "yellow", "failed": "red"][status] ?? "gray", size: .sm)
                SettingsMeta(d.string("event"), color: TK.textSecondary)
                SettingsMeta(details)
            }
            if status != "ok", let why = d.str("lastError"), !why.isEmpty { SettingsMeta(why) }
        }
        .accessibilityElement(children: .combine)
    }

    private var id: [String: JSONValue] { ["id": .string(hook.id)] }

    private func setActive(_ on: Bool) {
        pending = on
        Task {
            await toasts.run(fail: "Couldn’t update the webhook") {
                let r = try await engine.settingsCall(.mutation, "webhooks:update", id.merging(["active": .bool(on)]) { a, _ in a })
                changed()
                try? await Task.sleep(for: .milliseconds(600))
                return r
            }
            pending = nil
        }
    }

    private func test() {
        testing = true
        Task {
            await toasts.run(ok: "Test event sent", fail: "Couldn’t send a test event") { try await engine.settingsCall(.mutation, "webhooks:test", id) }
            testing = false
            changed()
        }
    }

    private func remove() {
        ask = SettingsAsk(title: "Delete this webhook?", message: "Deliveries to \(hook.string("url")) stop, and its delivery log is removed.", action: "Delete webhook") {
            do {
                try await engine.settingsCall(.mutation, "webhooks:remove", id)
                toasts.push(Toast(tone: .success, title: "Webhook deleted"))
                changed()
                return nil
            } catch { return Engine.errorText(error) }
        }
    }
}

private struct AddWebhookDialog: View {
    let events: [String]
    @Environment(Engine.self) private var engine
    @Environment(\.dismiss) private var dismiss
    @State private var url = ""
    @State private var off: Set<String> = []
    @State private var saving = false
    @State private var error: String?
    @State private var secret: String?

    var body: some View {
        let picked = events.filter { !off.contains($0) }
        if let secret {
            TKDialog("Webhook added", description: "Copy the signing secret now. It isn’t shown again.", large: true) {
                VStack(alignment: .leading, spacing: 16) {
                    TKSecretBox(label: "Signing secret", value: secret)
                    VStack(alignment: .leading, spacing: 0) {
                        SettingsEyebrow("Verifying deliveries")
                        Text("Each request carries this header. Compute the HMAC with your secret over the timestamp, a dot, and the raw body, compare it with v1, and reject old timestamps.")
                            .tkFont(.bodySm).foregroundStyle(TK.textSecondary).padding(.bottom, 8)
                        SettingsCode(code: "Taskeni-Signature: t=<unix>,v1=<hex HMAC-SHA256 of \"<t>.<body>\">")
                    }
                }
            } footer: { TKButton("Done", variant: .primary, fullWidth: true) { dismiss() } }
            .interactiveDismissDisabled()
        } else {
            TKDialog("Add webhook", description: "Gets a POST for each event you pick.", large: true) {
                VStack(alignment: .leading, spacing: 16) {
                    if let error { TKErrorState(title: "Couldn’t add the webhook", description: error) }
                    TKInput("Endpoint URL", placeholder: "https://example.com/taskeni", text: $url, size: .md, hint: "Must use https://.")
                        .keyboardType(.URL).textInputAutocapitalization(.never).autocorrectionDisabled()
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Events").tkFont(.label).foregroundStyle(TK.textSecondary)
                        LazyVGrid(columns: [GridItem(.adaptive(minimum: 160), alignment: .leading)], alignment: .leading, spacing: 16) {
                            ForEach(events, id: \.self) { e in SettingsCheck(e, on: !off.contains(e)) { if off.remove(e) == nil { off.insert(e) } } }
                        }
                    }
                }
            } footer: {
                TKButton("Cancel", variant: .subtle, fullWidth: true) { dismiss() }.disabled(saving)
                TKButton("Add webhook", variant: .primary, fullWidth: true, loading: saving) { add(picked) }
                    .disabled(url.trimmingCharacters(in: .whitespaces).isEmpty || picked.isEmpty)
            }
            .interactiveDismissDisabled(saving)
        }
    }

    private func add(_ picked: [String]) {
        saving = true
        error = nil
        Task {
            do {
                let args: [String: JSONValue] = ["wsId": .string(engine.state.currentWorkspaceId ?? ""), "url": .string(url.trimmingCharacters(in: .whitespacesAndNewlines)),
                                                 "events": .strings(picked)]
                guard let s = try await engine.settingsCall(.mutation, "webhooks:create", args)["secret"].string else { throw KitClient.Failure.server("") }
                secret = s
            } catch { self.error = Engine.errorText(error) }
            saving = false
        }
    }
}
