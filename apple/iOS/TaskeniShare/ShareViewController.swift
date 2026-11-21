import SwiftUI
import TaskeniKit
import UIKit
import UniformTypeIdentifiers

/// Share extension: a shared URL/text → a Taskeni task on a board.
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
        let host = UIHostingController(rootView: ShareComposeView(model: model))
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
    enum Phase: Equatable {
        case loading
        /// No token in the shared Keychain: the app isn't signed in, or this build has no App Group.
        case signedOut
        case ready
    }

    var phase: Phase = .loading
    var title = ""
    var details = ""
    var link: URL?
    var boards: [Board] = []
    var boardID: String?
    var due: Due = .none
    var isSending = false
    var error: String?
    /// The key of the task just added (drives the success haptic and the confirmation).
    var addedKey: String?
    let session = TaskeniSession()

    enum Due: String, CaseIterable, Identifiable {
        case none, today, tomorrow, nextWeek
        var id: String { rawValue }

        var title: LocalizedStringResource {
            switch self {
            case .none: "No Date"
            case .today: "Today"
            case .tomorrow: "Tomorrow"
            case .nextWeek: "Next Week"
            }
        }

        var icon: String {
            switch self {
            case .none: "x"
            case .today: "sun"
            case .tomorrow: "calendar"
            case .nextWeek: "calendar-days"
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

    var board: Board? { boards.first { $0.id == boardID } }
    var boardName: String { board?.name ?? session.prefs.defaultBoardName ?? String(localized: "Board") }
    var canAdd: Bool {
        phase == .ready && !isSending && addedKey == nil && boardID != nil
            && !title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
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
        #if DEBUG
        if SharedStore.defaults.bool(forKey: Self.demoKey) {
            isDemo = true
            boards = Self.demoBoards
            boardID = boards.first?.id
            phase = .ready
            return
        }
        #endif
        guard session.isLinked, let api = session.api() else {
            phase = .signedOut
            return
        }
        do {
            boards = try await api.boards().boards
        } catch {
            // Keep going with the default board; the error shows if adding fails too.
            boards = []
        }
        // The default board, else the first one (as the Add Task shortcut does).
        if !boards.isEmpty, board == nil { boardID = boards.first?.id }
        if boardID == nil {
            error = String(localized: "Pick a default board in Taskeni's Settings, then share again.")
        }
        phase = .ready
    }

    func send() {
        let t = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canAdd, let board = boardID else { return }
        #if DEBUG
        if isDemo {
            isSending = true
            Task {
                try? await Task.sleep(for: .milliseconds(500))
                isSending = false
                addedKey = "TSK-58"
                try? await Task.sleep(for: .seconds(2))
                finish()
            }
            return
        }
        #endif
        guard let api = session.api() else { return }
        isSending = true
        error = nil
        let description = details.isEmpty ? nil : details
        Task {
            defer { isSending = false }
            do {
                let task = try await api.createTask(NewTask(board: board, title: t, description: description, dueDate: due.date))
                addedKey = task.key
                try? await Task.sleep(for: .milliseconds(700))
                finish()
            } catch {
                self.error = String(localized: "Couldn't add the task. \(error.localizedDescription)")
            }
        }
    }

    #if DEBUG
    /// Screenshots and UI tests: the app's Debug section `share-demo` sets this flag in the App
    /// Group, and the sheet then shows sample boards and adds nothing.
    static let demoKey = "debug.shareDemo"
    private var isDemo = false
    private static let demoBoards = [
        Board(id: "b_marketing", name: "Marketing", colorHex: "#F8C59C", icon: "megaphone"),
        Board(id: "b_website", name: "Website", colorHex: "#AED8DC", icon: "monitor"),
        Board(id: "b_ops", name: "Operations", private: true, colorHex: "#BEDC8C", icon: "briefcase"),
    ]
    #endif

    private static func load<T: Sendable>(_ provider: NSItemProvider, _ type: UTType, _ convert: @escaping @Sendable (Any?) -> T?) async -> T? {
        await withCheckedContinuation { (c: CheckedContinuation<T?, Never>) in
            provider.loadItem(forTypeIdentifier: type.identifier, options: nil) { item, _ in
                c.resume(returning: convert(item))
            }
        }
    }
}

/// The compose sheet: the shared item as a task (title prefilled), when it's due and which board.
struct ShareComposeView: View {
    @Bindable var model: ShareModel
    @FocusState private var titleFocused: Bool

    var body: some View {
        NavigationStack {
            content
                .navigationTitle("Add to Taskeni")
                .toolbarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .cancellationAction) {
                        Button(role: .cancel) { model.cancel() }
                            .accessibilityIdentifier("share.cancel")
                    }
                    if model.phase == .ready {
                        ToolbarItem(placement: .confirmationAction) {
                            if model.isSending {
                                ProgressView()
                                    .accessibilityLabel(Text("Adding"))
                            } else {
                                Button(role: .confirm) { model.send() }
                                    .disabled(!model.canAdd)
                                    .accessibilityLabel(Text("Add Task"))
                                    .accessibilityIdentifier("share.add")
                            }
                        }
                    }
                }
        }
        .tint(Palette.accent)
        .sensoryFeedback(.success, trigger: model.addedKey) { _, new in new != nil }
        .sensoryFeedback(.error, trigger: model.error) { _, new in new != nil }
    }

    @ViewBuilder
    private var content: some View {
        switch model.phase {
        case .loading:
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Palette.background)
        case .signedOut:
            ContentUnavailableView {
                Label {
                    Text("Sign In to Taskeni")
                } icon: {
                    Image(lucide: "lock", size: 44)
                }
            } description: {
                if SharedStore.isShared {
                    Text("Open Taskeni and sign in, then share again.")
                } else {
                    Text("Sharing to Taskeni needs this build to be signed with an App Group (see apple/README.md).")
                }
            }
            .foregroundStyle(Palette.secondary)
            .background(Palette.background)
        case .ready:
            form
        }
    }

    private var form: some View {
        Form {
            Section {
                TextField("Task Name", text: $model.title, axis: .vertical)
                    .font(.taskName)
                    .foregroundStyle(Palette.ink)
                    .lineLimit(1...5)
                    .focused($titleFocused)
                    .submitLabel(.done)
                    .accessibilityIdentifier("share.title")
                if let link = model.link {
                    Label {
                        Text(link.host() ?? link.absoluteString)
                            .foregroundStyle(Palette.secondary)
                            .lineLimit(1)
                    } icon: {
                        Image(lucide: "link")
                            .foregroundStyle(Tone.of("blue").ink)
                    }
                    .font(.subheadline)
                    .accessibilityLabel(Text("Link: \(link.host() ?? link.absoluteString)"))
                } else if !model.details.isEmpty {
                    Text(model.details)
                        .font(.subheadline)
                        .foregroundStyle(Palette.secondary)
                        .lineLimit(4)
                }
            }
            .listRowBackground(Palette.surface)

            Section {
                Picker(selection: $model.due) {
                    ForEach(ShareModel.Due.allCases) { d in
                        Label { Text(d.title) } icon: { Image(lucide: d.icon) }.tag(d)
                    }
                } label: {
                    Label { Text("Due") } icon: { Image(lucide: "calendar") }
                }
                .pickerStyle(.menu)
                .accessibilityIdentifier("share.due")

                if model.boards.count > 1 {
                    Picker(selection: $model.boardID) {
                        ForEach(model.boards) { b in
                            ShareBoardLabel(board: b).tag(Optional(b.id))
                        }
                    } label: {
                        Label { Text("Board") } icon: { Image(lucide: "columns-3") }
                    }
                    .pickerStyle(.navigationLink)
                    .accessibilityIdentifier("share.board")
                } else if model.boardID != nil {
                    LabeledContent {
                        Text(model.boardName).foregroundStyle(Palette.secondary)
                    } label: {
                        Label { Text("Board") } icon: { Image(lucide: "columns-3") }
                    }
                }
            }
            .listRowBackground(Palette.surface)

            if let key = model.addedKey {
                Section {
                    Label {
                        Text("Added \(key) to \(model.boardName)")
                    } icon: {
                        Image(lucide: "circle-check").foregroundStyle(Palette.success)
                    }
                    .foregroundStyle(Palette.success)
                }
                .listRowBackground(Palette.successFill)
            } else if let error = model.error {
                Section {
                    Label {
                        Text(error)
                    } icon: {
                        Image(lucide: "triangle-alert")
                    }
                    .foregroundStyle(Palette.danger)
                }
                .listRowBackground(Palette.dangerFill)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Palette.background)
        .scrollDismissesKeyboard(.interactively)
        .onAppear { titleFocused = true }
        .onSubmit { titleFocused = false }
        .onChange(of: model.addedKey) { titleFocused = false }
        .motionFree(animation: model.addedKey)
    }
}

/// A board in the picker: its pastel tile with its icon, the name, and a lock when private.
private struct ShareBoardLabel: View {
    let board: Board

    var body: some View {
        Label {
            HStack(spacing: 4) {
                Text(board.name)
                if board.private {
                    Image(lucide: "lock", size: 14)
                        .foregroundStyle(Palette.tertiary)
                        .accessibilityLabel(Text("Private"))
                }
            }
        } icon: {
            let name = Lucide.icon(board.icon ?? "") != nil ? board.icon! : "columns-3"
            Image(lucide: name, size: 16, weight: 2)
                .foregroundStyle(Palette.inkFixed)
                .frame(width: 28, height: 28)
                .background(Palette.board(board.colorHex, id: board.id), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
        }
    }
}

private extension View {
    /// The confirmation row appears with the system's default animation, or none with Reduce
    /// Motion.
    func motionFree<V: Equatable>(animation value: V) -> some View {
        modifier(ShareReduceMotionAnimation(value: value))
    }
}

private struct ShareReduceMotionAnimation<V: Equatable>: ViewModifier {
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    let value: V

    func body(content: Content) -> some View {
        content.animation(reduceMotion ? nil : .smooth, value: value)
    }
}
