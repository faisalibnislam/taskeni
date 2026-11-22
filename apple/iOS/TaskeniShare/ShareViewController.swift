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
    var link: URL?
    var boards: [Board] = []
    var boardID: String?
    var due: Due = .none
    let session = TaskeniSession()

    enum Due: String, CaseIterable, Identifiable {
        case none = "No date", today = "Today", tomorrow = "Tomorrow", nextWeek = "Next week"
        var id: String { rawValue }
        var icon: String {
            switch self {
            case .none: "calendar.badge.minus"
            case .today: "sun.max"
            case .tomorrow: "sunrise"
            case .nextWeek: "calendar"
            }
        }
        /// YYYY-MM-DD in the device's time zone, like the rest of the app.
        var date: String? {
            let cal = Calendar.current
            let now = Date()
            let day: Date?
            switch self {
            case .none: return nil
            case .today: day = now
            case .tomorrow: day = cal.date(byAdding: .day, value: 1, to: now)
            case .nextWeek:
                // The coming Monday (a week from today when it is Monday).
                let weekday = cal.component(.weekday, from: now) // 1 = Sunday
                day = cal.date(byAdding: .day, value: weekday == 2 ? 7 : (9 - weekday) % 7, to: now)
            }
            guard let day else { return nil }
            let c = cal.dateComponents([.year, .month, .day], from: day)
            return String(format: "%04d-%02d-%02d", c.year ?? 0, c.month ?? 0, c.day ?? 0)
        }
    }
    let finish: () -> Void
    let cancel: () -> Void

    init(finish: @escaping () -> Void, cancel: @escaping () -> Void) {
        self.finish = finish
        self.cancel = cancel
    }

    var canSend: Bool { session.isLinked && (boardID ?? session.prefs.defaultBoardID) != nil }
    var boardName: String {
        boards.first { $0.id == boardID }?.name ?? session.prefs.defaultBoardName ?? "Board"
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
        link = url
        boardID = session.prefs.defaultBoardID
        loaded = true
        if session.isLinked, let api = session.api() {
            boards = (try? await api.boards().boards) ?? []
        }
        if !canSend {
            status = SharedStore.isShared
                ? "Open Taskeni and link your account first, then share again."
                : "Sharing to Taskeni needs this build to be signed with an App Group (see apple/README.md)."
            isError = true
        }
    }

    func send() {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !t.isEmpty, !isSending, let board = boardID ?? session.prefs.defaultBoardID, let api = session.api() else { return }
        isSending = true
        status = "Adding…"
        let description = details.isEmpty ? nil : details
        Task {
            defer { isSending = false }
            do {
                let task = try await api.createTask(NewTask(board: board, title: t, description: description, dueDate: due.date))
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

    private var canAdd: Bool {
        model.canSend && model.loaded && !model.isSending && !model.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    VStack(alignment: .leading, spacing: 12) {
                        TextField("Task title", text: $model.title, axis: .vertical)
                            .font(.title3)
                            .lineLimit(1...5)
                            .focused($focused)
                            .foregroundStyle(Theme.ink)
                        if let link = model.link {
                            HStack(spacing: 8) {
                                Image(systemName: "link")
                                    .font(.caption.weight(.semibold))
                                    .foregroundStyle(Tone.of("blue").fg)
                                    .frame(width: 24, height: 24)
                                    // A 24pt tile: the web's tile corner, min(5, size / 4).
                                    .background(Tone.of("blue").bg, in: RoundedRectangle(cornerRadius: 5, style: .continuous))
                                Text(link.host() ?? link.absoluteString)
                                    .font(.footnote.weight(.medium))
                                    .foregroundStyle(Theme.ink2)
                                    .lineLimit(1)
                            }
                        } else if !model.details.isEmpty {
                            Text(model.details)
                                .font(.footnote)
                                .foregroundStyle(Theme.ink2)
                                .lineLimit(4)
                        }
                    }
                    .padding(16)
                    .card(radius: 8)

                    VStack(alignment: .leading, spacing: 8) {
                        label("Due")
                        ScrollView(.horizontal) {
                            HStack(spacing: 8) {
                                ForEach(ShareModel.Due.allCases) { d in
                                    chip(d.rawValue, icon: d.icon, on: model.due == d) { model.due = d }
                                }
                            }
                        }
                        .scrollIndicators(.hidden)
                    }

                    if model.boards.count > 1 {
                        VStack(alignment: .leading, spacing: 8) {
                            label("Board")
                            ScrollView(.horizontal) {
                                HStack(spacing: 8) {
                                    ForEach(model.boards) { b in
                                        chip(b.name, icon: b.private ? "lock.fill" : nil, on: b.id == model.boardID, board: b) { model.boardID = b.id }
                                    }
                                }
                            }
                            .scrollIndicators(.hidden)
                        }
                    }

                    if let status = model.status {
                        Label(status, systemImage: model.isError ? "exclamationmark.triangle.fill" : "checkmark.circle.fill")
                            .font(.subheadline)
                            .foregroundStyle(model.isError ? Theme.danger : Theme.success)
                    }
                }
                .padding(16)
            }
            .scrollDismissesKeyboard(.interactively)
            // The primary action stays put above the keyboard / home indicator while the
            // content scrolls.
            .safeAreaInset(edge: .bottom, spacing: 0) {
                Button(action: model.send) {
                    HStack {
                        if model.isSending { ProgressView().tint(Theme.onAction) }
                        Text(model.isSending ? "Adding…" : "Add to \(model.boardName)")
                            .lineLimit(1)
                    }
                    .font(.body.weight(.semibold))
                    .frame(maxWidth: .infinity)
                    .frame(minHeight: 50)
                    // The web's large button corner (6).
                    .background(Theme.action, in: RoundedRectangle(cornerRadius: 6, style: .continuous))
                    .foregroundStyle(Theme.onAction)
                }
                .buttonStyle(.plain)
                .disabled(!canAdd)
                .opacity(canAdd ? 1 : 0.5)
                .padding(.horizontal, 16)
                .padding(.top, 8)
                .padding(.bottom, 12)
                .background(Theme.background)
            }
            .background(Theme.background)
            .navigationTitle("Add to Taskeni")
            .toolbarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button("Cancel", action: model.cancel) }
            }
            .onAppear { focused = true }
        }
        .tint(Theme.ink)
    }

    private func label(_ text: String) -> some View {
        // Sentence case, like the app's section labels.
        Text(text).font(.footnote.weight(.semibold)).foregroundStyle(Theme.ink2).accessibilityAddTraits(.isHeader)
    }

    private var chipShape: RoundedRectangle { RoundedRectangle(cornerRadius: 6, style: .continuous) }

    private func chip(_ title: String, icon: String?, on: Bool, board: Board? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                if let board {
                    BoardTile(id: board.id, icon: board.icon, colorHex: board.colorHex, size: 20)
                } else if let icon {
                    Image(systemName: icon).font(.caption)
                }
                Text(title)
                if board != nil, let icon { Image(systemName: icon).font(.caption) }
            }
            .font(.subheadline.weight(.medium))
            // 44pt touch height; 12pt sides match the 12pt above and below a 20pt board tile.
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            // The web's large button corner (6), like the Add button.
            .background(on ? Theme.action : Theme.card, in: chipShape)
            .overlay { chipShape.strokeBorder(on ? .clear : Theme.line) }
            .foregroundStyle(on ? Theme.onAction : Theme.ink)
            .contentShape(chipShape)
        }
        .buttonStyle(.plain)
        .accessibilityAddTraits(on ? .isSelected : [])
    }
}
