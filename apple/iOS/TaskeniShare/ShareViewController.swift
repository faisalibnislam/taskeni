import SwiftUI
import TaskeniKit
import UIKit
import UniformTypeIdentifiers

/// Share extension: a shared URL/text → a Taskeni task on the default board.
///
/// It needs the token, which only reaches extensions through the App Group + shared Keychain
/// group (paid Apple Developer account, Config/Team.xcconfig). Without those it explains how to
/// enable sharing instead of failing silently. iOS doesn't let share extensions open their app.
final class ShareViewController: UIViewController {
    private var model: ShareModel?

    override func viewDidLoad() {
        super.viewDidLoad()
        let model = ShareModel(finish: { [weak self] in
            self?.extensionContext?.completeRequest(returningItems: nil)
        }, cancel: { [weak self] in
            self?.extensionContext?.cancelRequest(withError: NSError(domain: NSCocoaErrorDomain, code: NSUserCancelledError))
        })
        self.model = model
        let host = UIHostingController(rootView: ShareView(model: model))
        addChild(host)
        host.view.frame = view.bounds
        host.view.autoresizingMask = [.flexibleWidth, .flexibleHeight]
        view.addSubview(host.view)
        host.didMove(toParent: self)
        let items = (extensionContext?.inputItems as? [NSExtensionItem]) ?? []
        Task { await model.load(from: items) }
    }
}

@MainActor
@Observable
final class ShareModel {
    var title = ""
    var details = ""
    var status: String?
    var isError = false
    var isSending = false
    var loaded = false
    let session = TaskeniSession()
    let finish: () -> Void
    let cancel: () -> Void

    init(finish: @escaping () -> Void, cancel: @escaping () -> Void) {
        self.finish = finish
        self.cancel = cancel
    }

    var canSend: Bool { session.isLinked && session.prefs.defaultBoardID != nil }

    func load(from items: [NSExtensionItem]) async {
        var pageTitle: String?
        var text: String?
        var url: URL?
        for item in items {
            if pageTitle == nil, let t = item.attributedTitle?.string, !t.isEmpty { pageTitle = t }
            if text == nil, let t = item.attributedContentText?.string, !t.isEmpty { text = t }
            for provider in item.attachments ?? [] {
                if url == nil, provider.hasItemConformingToTypeIdentifier(UTType.url.identifier) {
                    url = await Self.load(provider, UTType.url) { ($0 as? URL) ?? ($0 as? String).flatMap(URL.init(string:)) }
                }
                if text == nil, provider.hasItemConformingToTypeIdentifier(UTType.plainText.identifier) {
                    text = await Self.load(provider, UTType.plainText) { ($0 as? String) ?? ($0 as? NSAttributedString)?.string }
                }
            }
        }
        if url?.isFileURL == true { url = nil }
        if pageTitle == nil, let t = text, !t.contains("\n"), url != nil { pageTitle = t; text = nil }
        let draft = SharedContent.draft(title: pageTitle, text: text, url: url)
        title = draft.title
        details = draft.description
        loaded = true
        if !canSend {
            status = SharedStore.isShared
                ? "Open Taskeni and link your account first, then share again."
                : "Sharing to Taskeni needs this build to be signed with an App Group (see apple/README.md)."
            isError = true
        }
    }

    func send() {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !isSending, let board = session.prefs.defaultBoardID, let api = session.api() else { return }
        isSending = true
        status = "Adding…"
        let description = details.isEmpty ? nil : details
        Task {
            defer { isSending = false }
            do {
                let task = try await api.createTask(NewTask(board: board, title: t, description: description))
                status = "Added \(task.key)"
                isError = false
                try? await Task.sleep(for: .milliseconds(600))
                finish()
            } catch {
                status = error.localizedDescription
                isError = true
            }
        }
    }

    private static func load<T: Sendable>(_ provider: NSItemProvider, _ type: UTType, _ convert: @escaping @Sendable (Any?) -> T?) async -> T? {
        await withCheckedContinuation { (c: CheckedContinuation<T?, Never>) in
            provider.loadItem(forTypeIdentifier: type.identifier, options: nil) { item, _ in
                c.resume(returning: convert(item))
            }
        }
    }
}

struct ShareView: View {
    @Bindable var model: ShareModel
    @FocusState private var focused: Bool

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Task title", text: $model.title, axis: .vertical)
                        .focused($focused)
                } footer: {
                    if let board = model.session.prefs.defaultBoardName { Text("Adds to \(board)") }
                }
                if !model.details.isEmpty {
                    Section("Notes") { Text(model.details).font(.footnote).foregroundStyle(.secondary) }
                }
                if let status = model.status {
                    Section { Text(status).foregroundStyle(model.isError ? .red : .primary) }
                }
            }
            .navigationTitle("Add to Taskeni")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: model.cancel) }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Add", action: model.send)
                        .disabled(!model.canSend || !model.loaded || model.isSending || model.title.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { focused = true }
        }
    }
}
