import AppKit
import Observation
import SwiftUI
import TaskeniKit

/// One quick-add line for the menu bar panel and the floating quick-add bar: the text, the board,
/// the parser's tokens (dates, times, !priority, #labels, @people) and sending it. A failed send
/// keeps its client key, so pressing Return again on the same text and board can't make the task
/// twice; offline, the task waits in the queue.
@MainActor
@Observable
final class MenuQuickAddComposer {
    enum Status: Equatable {
        case idle
        case sending
        case added(key: String, title: String, note: String?)
        case queued
        case failed(String)
    }

    var text = ""
    var boardID: String?
    private(set) var status: Status = .idle
    private var retry: (line: String, board: String, key: UUID)?
    private var clearStatus: Task<Void, Never>?

    private var state: AppState { AppState.shared }

    var parsed: QuickAddResult {
        QuickAdd.parse(text, context: QuickAddContext(
            today: state.today,
            members: state.people.isEmpty ? nil : state.people.map { QuickAddMember(id: $0.id, name: $0.name, email: $0.email) }))
    }

    var resolvedBoardID: String? { boardID ?? state.defaultBoardID ?? state.boards.first?.id }
    var board: Board? { state.boards.first { $0.id == resolvedBoardID } }
    var boardName: String { board?.name ?? state.prefs.defaultBoardName ?? String(localized: "Choose a Board") }
    var isEmpty: Bool { text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty }
    var canAdd: Bool { !isEmpty && resolvedBoardID != nil && status != .sending }

    /// Sends the line. Returns the created task's key, or nil (queued, failed or nothing to send).
    @discardableResult
    func add() async -> String? {
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty, let board = resolvedBoardID, status != .sending else { return nil }
        let key = retry.flatMap { $0.line == line && $0.board == board ? $0.key : nil } ?? UUID()
        retry = (line, board, key)
        clearStatus?.cancel()
        Motion.perform(Motion.snappy) { status = .sending }
        do {
            let sent = try await Self.send(line, boardID: board, key: key)
            retry = nil
            Motion.perform {
                text = ""
                switch sent {
                case .created(let task, let note): status = .added(key: task.key, title: task.title, note: note)
                case .queued: status = .queued
                }
            }
            clearStatus = Task { [weak self] in
                try? await Task.sleep(for: .seconds(6))
                guard !Task.isCancelled else { return }
                Motion.perform { self?.status = .idle }
            }
            if case .created(let task, _) = sent { return task.key }
            return nil
        } catch is CancellationError {
            Motion.perform { status = .idle }
            return nil
        } catch {
            Motion.perform { status = .failed(state.message(for: error)) }
            return nil
        }
    }

    func dismissStatus() {
        clearStatus?.cancel()
        if status != .sending { status = .idle }
    }

    enum Sent {
        case created(TaskSummary, note: String?)
        case queued
    }

    /// Creates the task (or, with `--demo-data`, pretends to).
    static func send(_ line: String, boardID: String, key: UUID) async throws -> Sent {
        #if DEBUG
        if AppState.shared.isDemo {
            try await Task.sleep(for: .milliseconds(300))
            let title = QuickAdd.parse(line, context: QuickAddContext(today: AppState.shared.today)).title
            let task = TaskSummary(id: key.uuidString, key: "TSK-99", title: title,
                                   board: AppState.shared.boards.first { $0.id == boardID }?.name ?? "", boardId: boardID)
            return .created(task, note: nil)
        }
        #endif
        switch try await AppState.shared.add(line, boardID: boardID, clientKey: key) {
        case .created(let outcome): return .created(outcome.task, note: outcome.note)
        case .queued: return .queued
        }
    }

    // MARK: chips

    /// The parser's tokens keyed by what they say (kind and value, numbered when repeated), so
    /// typing before a token doesn't make it a different chip.
    static func chips(_ tokens: [QuickAddToken]) -> [(id: String, token: QuickAddToken)] {
        var seen: [String: Int] = [:]
        return tokens.map { t in
            let base = t.kind.rawValue + ":" + t.value
            seen[base, default: 0] += 1
            return (seen[base]! == 1 ? base : base + "#\(seen[base]!)", t)
        }
    }

    static func icon(_ kind: QuickAddToken.Kind) -> String {
        switch kind {
        case .date: "calendar"
        case .time: "clock"
        case .priority: "flag"
        case .label: "tag"
        case .assignee: "user"
        case .repeat: "repeat"
        }
    }

    static func spoken(_ t: QuickAddToken) -> String {
        switch t.kind {
        case .date: String(localized: "Due \(t.display)")
        case .time: String(localized: "At \(t.display)")
        case .priority: String(localized: "Priority \(t.display)")
        case .label: String(localized: "Label \(t.display)")
        case .assignee: String(localized: "Assign to \(t.display)")
        case .repeat: String(localized: "Repeats \(t.display)")
        }
    }
}

/// A parsed token as a small capsule: what the line will set.
struct MenuQuickAddChip: View {
    let token: QuickAddToken
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        let tint: (ink: Color, fill: Color) = switch token.kind {
        case .priority: (Palette.priority(token.value).ink, Palette.raised)
        case .label: (Tone.hashed(token.display).ink, Tone.hashed(token.display).fill)
        case .date, .time: (Palette.info, Palette.infoFill)
        default: (Palette.ink, Palette.raised)
        }
        HStack(spacing: 4) {
            Icon(MenuQuickAddComposer.icon(token.kind), size: 12, relativeTo: .subheadline)
            Text(token.display).lineLimit(1)
        }
        .font(.subheadline.weight(.medium))
        .foregroundStyle(tint.ink)
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(tint.fill, in: Capsule())
        .help(token.kind == .repeat ? String(localized: "Repeats can't be set from quick add; the first date is used.") : MenuQuickAddComposer.spoken(token))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(MenuQuickAddComposer.spoken(token))
        // A chip arriving pops in a little; with Reduce Motion it fades.
        .transition(reduce ? .opacity : .scale(scale: 0.85).combined(with: .opacity))
    }
}

/// The chips in one scrolling row.
struct MenuQuickAddChips: View {
    let tokens: [QuickAddToken]

    var body: some View {
        let chips = MenuQuickAddComposer.chips(tokens)
        ScrollView(.horizontal) {
            HStack(spacing: 4) {
                ForEach(chips, id: \.id) { MenuQuickAddChip(token: $0.token) }
            }
            .motion(Motion.snappy, value: chips.map(\.id))
        }
        .scrollIndicators(.hidden)
        .accessibilityElement(children: .contain)
        .accessibilityLabel("Details Found")
    }
}

/// The board new tasks go on, as a small pill that opens a menu of boards.
struct MenuBoardPill: View {
    @Bindable var composer: MenuQuickAddComposer
    var onPick: () -> Void = {}
    private var state: AppState { AppState.shared }

    var body: some View {
        Menu {
            if state.boards.isEmpty {
                Text("No Boards Yet")
            }
            ForEach(state.boards, id: \.id) { b in
                Button {
                    composer.boardID = b.id
                    onPick()
                } label: {
                    Label {
                        Text(b.name)
                    } icon: {
                        Image(nsImage: Self.swatch(b))
                    }
                }
            }
        } label: {
            HStack(spacing: 5) {
                if let b = composer.board {
                    BoardTile(id: b.id, icon: b.icon, color: b.colorHex, size: 14)
                }
                Text(composer.boardName).lineLimit(1)
            }
            .font(.subheadline)
            .frame(maxWidth: 150)
        }
        .menuStyle(.button)
        .buttonStyle(.bordered)
        .buttonBorderShape(.capsule)
        .controlSize(.small)
        .fixedSize()
        .help("Board for New Tasks")
        .accessibilityLabel("Board: \(composer.boardName)")
        .accessibilityIdentifier("quickadd.board")
    }

    /// The board's pastel tile as a small image for the menu.
    private static func swatch(_ b: Board) -> NSImage {
        let size = NSSize(width: 12, height: 12)
        let color = NSColor(Palette.board(b.colorHex, id: b.id))
        let image = NSImage(size: size, flipped: false) { rect in
            color.setFill()
            NSBezierPath(roundedRect: rect.insetBy(dx: 0.5, dy: 0.5), xRadius: 3, yRadius: 3).fill()
            return true
        }
        return image
    }
}

/// "Added TSK-99", "Saved offline", or the error, under the field.
struct MenuQuickAddStatusLine: View {
    let status: MenuQuickAddComposer.Status
    var open: (String) -> Void

    var body: some View {
        switch status {
        case .added(let key, let title, let note):
            HStack(spacing: 4) {
                Icon("circle-check", size: 12, relativeTo: .subheadline).foregroundStyle(Palette.success)
                Text("Added")
                Button(key) { open(key) }
                    .buttonStyle(.link)
                    .help("Open \(key)")
                Text(note ?? title).foregroundStyle(Palette.secondary).lineLimit(1)
            }
            .font(.subheadline)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("quickadd.added")
        case .queued:
            Label("Saved offline. It's sent when you're back online.", lucide: "cloud-off")
                .font(.subheadline)
                .foregroundStyle(Palette.secondary)
        case .failed(let message):
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Icon("circle-alert", size: 12, relativeTo: .subheadline)
                Text(message).fixedSize(horizontal: false, vertical: true)
            }
            .font(.subheadline)
            .foregroundStyle(Palette.danger)
            .accessibilityElement(children: .combine)
            .accessibilityIdentifier("quickadd.error")
        case .idle, .sending:
            EmptyView()
        }
    }
}
