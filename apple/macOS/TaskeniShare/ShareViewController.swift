import AppKit
import SwiftUI
import TaskeniKit
import UniformTypeIdentifiers

/// Share extension: share a page or text from any app → a Taskeni task on the default board.
///
/// Two ways to deliver the task:
/// 1. Hand-off (default, works with free/ad-hoc signing): open `taskeni://add?title=…` and let the
///    main app — which has the token in its Keychain — create the task and post a notification.
/// 2. Direct (needs a paid Apple Developer account): when an App Group and a shared Keychain access
///    group are configured, read the token from the shared Keychain and POST to the API here.
final class ShareViewController: NSViewController {
    private var model: ShareModel?

    override var nibName: NSNib.Name? { nil }

    override func loadView() {
        let model = ShareModel(finish: { [weak self] in self?.complete() }, cancel: { [weak self] in self?.cancel() })
        self.model = model
        let host = NSHostingView(rootView: ShareView(model: model))
        host.frame = NSRect(x: 0, y: 0, width: 440, height: 260)
        view = host
        preferredContentSize = NSSize(width: 440, height: 260)
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        Task { await model.load(from: items) }
    }

    private func complete() {
        extensionContext?.completeRequest(returningItems: nil, completionHandler: nil)
    }

    private func cancel() {
        extensionContext?.cancelRequest(withError: NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError))
    }
}

@MainActor
@Observable
final class ShareModel {
    var title = ""
    var details = ""
    var boardName: String?
    var status: String?
    var isError = false
    var isSending = false
    var loaded = false

    private let finish: () -> Void
    private let cancelAction: () -> Void
    private let shared = SharedConfig.load()

    init(finish: @escaping () -> Void, cancel: @escaping () -> Void) {
        self.finish = finish
        self.cancelAction = cancel
        self.boardName = shared?.defaultBoardName
    }

    func load(from items: [NSExtensionItem]) async {
        var pageTitle: String?
        var text: String?
        var url: URL?
        for item in items {
            if pageTitle == nil, let t = item.attributedTitle?.string, !t.isEmpty { pageTitle = t }
            if text == nil, let t = item.attributedContentText?.string, !t.isEmpty { text = t }
            for provider in item.attachments ?? [] {
                if url == nil, provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                    url = await Self.loadURL(provider)
                }
                if text == nil, provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                    text = await Self.loadText(provider)
                }
            }
        }
        if url?.isFileURL == true { url = nil }
        // Safari sometimes passes the page title as the content text.
        if pageTitle == nil, let t = text, !t.contains("\n"), url != nil { pageTitle = t; text = nil }
        let draft = SharedContent.draft(title: pageTitle, text: text, url: url)
        title = draft.title
        details = draft.description
        loaded = true
    }

    func send() {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !isSending else { return }
        let description = details.isEmpty ? nil : details
        if let shared, let token = shared.token, let board = shared.defaultBoardID {
            isSending = true
            status = "Adding…"
            Task {
                defer { isSending = false }
                do {
                    let api = TaskeniAPI(baseURL: shared.apiURL, token: token)
                    let task = try await api.createTask(NewTask(board: board, title: t, description: description))
                    status = "Added \(task.key)"
                    isError = false
                    try? await Task.sleep(for: .milliseconds(700))
                    finish()
                } catch {
                    status = error.localizedDescription
                    isError = true
                }
            }
            return
        }
        // Hand off to the main app.
        let config = NSWorkspace.OpenConfiguration()
        config.activates = false
        NSWorkspace.shared.open(DeepLink.addTask(title: t, description: description).url, configuration: config) { _, error in
            Task { @MainActor in
                if let error {
                    self.status = "Couldn't reach the Taskeni app: \(error.localizedDescription)"
                    self.isError = true
                } else {
                    self.finish()
                }
            }
        }
    }

    func cancel() { cancelAction() }

    // MARK: item loading (convert to Sendable values inside the callbacks)

    private static func loadURL(_ provider: NSItemProvider) async -> URL? {
        await withCheckedContinuation { (cont: CheckedContinuation<URL?, Never>) in
            provider.loadItem(forTypeIdentifier: UTType.url.identifier, options: nil) { item, _ in
                var url: URL?
                if let u = item as? URL { url = u }
                else if let d = item as? Data { url = URL(dataRepresentation: d, relativeTo: nil) }
                else if let s = item as? String { url = URL(string: s) }
                cont.resume(returning: url)
            }
        }
    }

    private static func loadText(_ provider: NSItemProvider) async -> String? {
        await withCheckedContinuation { (cont: CheckedContinuation<String?, Never>) in
            provider.loadItem(forTypeIdentifier: UTType.plainText.identifier, options: nil) { item, _ in
                var text: String?
                if let s = item as? String { text = s }
                else if let a = item as? NSAttributedString { text = a.string }
                else if let d = item as? Data { text = String(data: d, encoding: .utf8) }
                cont.resume(returning: text)
            }
        }
    }
}

/// Settings shared through the App Group (only when one is configured — needs a paid account).
struct SharedConfig {
    var apiURL: URL
    var defaultBoardID: String?
    var defaultBoardName: String?
    var token: String?

    static func load() -> SharedConfig? {
        guard SharedStore.isShared else { return nil }
        let session = TaskeniSession()
        return SharedConfig(apiURL: session.server.apiURL, defaultBoardID: session.prefs.defaultBoardID,
                            defaultBoardName: session.prefs.defaultBoardName, token: session.token)
    }
}

struct ShareView: View {
    @Bindable var model: ShareModel
    @FocusState private var titleFocused: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "checklist").accessibilityHidden(true)
                Text("Add to Taskeni").font(.headline)
                Spacer()
                Text(model.boardName.map { "Board: \($0)" } ?? "Default board")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
            TextField("Task title", text: $model.title)
                .textFieldStyle(.roundedBorder)
                .focused($titleFocused)
                .onSubmit(model.send)
            if !model.details.isEmpty {
                Text(model.details)
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .lineLimit(4)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            if let status = model.status {
                Text(status)
                    .font(.caption)
                    .foregroundStyle(model.isError ? .red : .secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
            Spacer(minLength: 0)
            HStack {
                Spacer()
                Button("Cancel", role: .cancel) { model.cancel() }
                    .keyboardShortcut(.cancelAction)
                Button("Add Task") { model.send() }
                    .keyboardShortcut(.defaultAction)
                    .disabled(model.title.trimmingCharacters(in: .whitespaces).isEmpty || model.isSending || !model.loaded)
            }
        }
        .padding(16)
        .frame(width: 440, height: 260)
        .defaultFocus($titleFocused, true)
    }
}
