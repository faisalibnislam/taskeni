import SwiftUI
import TaskeniKit

/// The menu bar's quick add: one field that reads dates, times, !priority, #labels and @people
/// as you type (shown as chips), the board as a pill, Return adds.
struct QuickAddBar: View {
    let model: AppModel
    let focus: QuickAddFocus
    let open: (URL) -> Void

    @State private var text = ""
    @State private var boardID: String?
    @State private var isCreating = false
    @State private var created: QuickAddService.Outcome?
    @State private var errorText: String?
    @State private var dismissCreated: Task<Void, Never>?
    /// The client key of a create that failed: pressing Return again on the same text and board
    /// resends it, so a create that reached the server after all isn't made twice.
    @State private var retryKey: (line: String, board: String, key: String)?
    @FocusState private var fieldFocused: Bool
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    @Environment(\.colorSchemeContrast) private var contrast

    private var parsed: QuickAddResult {
        QuickAdd.parse(text, context: QuickAddContext(today: QuickAdd.today()))
    }

    private var board: Board? { model.boards.first { $0.id == boardID } }

    var body: some View {
        // Parse once per render.
        let parsed = self.parsed
        VStack(alignment: .leading, spacing: 8) {
            field
            if !parsed.tokens.isEmpty {
                chips(parsed.tokens).transition(.opacity)
            }
            status
        }
        // First appearance; later openings of the (reused) popover ask through `focus`, once the
        // popover window is key.
        .defaultFocus($fieldFocused, true)
        .onAppear {
            if boardID == nil { boardID = model.defaultBoardID }
        }
        .onChange(of: model.sessionRevision) { _, _ in
            dismissCreated?.cancel()
            text = ""; boardID = nil; retryKey = nil; created = nil; errorText = nil
        }
        .onChange(of: focus.generation) { _, _ in
            fieldFocused = true
            errorText = nil
        }
        .onChange(of: model.defaultBoardID) { _, new in
            if boardID == nil || !model.boards.contains(where: { $0.id == boardID }) { boardID = new }
        }
    }

    private var field: some View {
        HStack(spacing: 8) {
            Group {
                if isCreating {
                    ProgressView().controlSize(.small)
                } else {
                    Image(systemName: "plus.circle.fill")
                        .font(.system(size: 16))
                        .foregroundStyle(MacTheme.accentColor)
                }
            }
            .frame(width: 16, height: 16)
            // Decorative: the field itself is labelled "New task".
            .accessibilityHidden(true)

            // Typing animates what the text adds or removes below the field (chips, the hint), so
            // the rows under it ease down instead of jumping.
            TextField("Add a task", text: $text.animation(reduceMotion ? MacTheme.Motion.reduced : MacTheme.Motion.normal), prompt: Text("Add a task — “Call Sam tomorrow”"))
                .textFieldStyle(.plain)
                .font(.system(size: 14))
                .focused($fieldFocused)
                .disabled(isCreating)
                .onSubmit(create)
                .accessibilityLabel("New task")

            boardPicker
        }
        .padding(.leading, 12)
        .padding(.trailing, Self.pickerInset)
        .frame(height: 40)
        .background {
            RoundedRectangle(cornerRadius: MacTheme.R.field, style: .continuous)
                .fill(Color(nsColor: .controlBackgroundColor).opacity(0.7))
        }
        .overlay {
            RoundedRectangle(cornerRadius: MacTheme.R.field, style: .continuous)
                .strokeBorder(fieldFocused ? MacTheme.accentColor.opacity(0.8) : Color.primary.opacity(0.1), lineWidth: 1)
        }
        .tkAnimation(MacTheme.Motion.fast, value: fieldFocused)
    }

    /// The board picker sits 4pt inside the 40pt field on every side it touches, so its corner is
    /// concentric with the field's: 6 - 4 = 2.
    private static let pickerInset: CGFloat = 4
    private static let pickerShape = RoundedRectangle(cornerRadius: MacTheme.R.field - pickerInset, style: .continuous)

    private var boardPicker: some View {
        Menu {
            if model.boards.isEmpty {
                Text(model.boardsError ?? "No boards")
            }
            ForEach(model.boards) { b in
                Button {
                    boardID = b.id
                    fieldFocused = true
                } label: {
                    if let swatch = MainMenu.boardSwatch(BoardStyle.hex(b.colorHex, id: b.id)) {
                        Label { Text(b.name) } icon: { Image(nsImage: swatch) }
                    } else {
                        Text(b.name)
                    }
                }
            }
        } label: {
            HStack(spacing: 4) {
                if let board {
                    BoardDot(board: board)
                    Text(board.name).lineLimit(1)
                } else {
                    Text(model.prefs.defaultBoardName ?? "Board").lineLimit(1)
                }
                Image(systemName: "chevron.down").font(.system(size: 8, weight: .semibold))
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .padding(.horizontal, 8)
            .frame(height: 40 - 2 * Self.pickerInset)
            .frame(maxWidth: 140)
            .background { Self.pickerShape.fill(Color.primary.opacity(contrast == .increased ? 0.14 : 0.06)) }
            .contentShape(Self.pickerShape)
        }
        .menuStyle(.button)
        .buttonStyle(.plain)
        .menuIndicator(.hidden)
        .fixedSize()
        .help("Board for new tasks")
    }

    private func chips(_ tokens: [QuickAddToken]) -> some View {
        ScrollView(.horizontal) {
            HStack(spacing: 4) {
                // A token keeps its identity while you type more of it (same start and kind).
                ForEach(tokens, id: \.chipID) { token in
                    Label(token.display, systemImage: icon(for: token.kind))
                        .font(.caption)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background { Capsule().fill(MacTheme.accentColor.opacity(0.18)) }
                        .help(token.kind == .repeat ? "Repeat rules can't be set from quick add — the first date is used." : token.kind.rawValue.capitalized)
                }
            }
            .padding(.horizontal, 4)
            // A chip's text changes as you type more of its token: swap it, don't morph it.
            .contentTransition(.identity)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder private var status: some View {
        if let errorText {
            Label(errorText, systemImage: "exclamationmark.triangle.fill")
                .font(.caption)
                .foregroundStyle(.red)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 4)
                .transition(.opacity)
        } else if let created {
            HStack(spacing: 4) {
                Image(systemName: "checkmark.circle.fill").foregroundStyle(.green)
                Text("Added")
                Button(created.task.key) { open(model.webURL(for: created.task)) }
                    .buttonStyle(.link)
                    .help("Open \(created.task.key) in Taskeni")
                Text(created.note ?? created.task.title)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .truncationMode(.tail)
            }
            .font(.caption)
            .padding(.horizontal, 4)
            .transition(.opacity)
        } else if !text.trimmingCharacters(in: .whitespaces).isEmpty {
            Text("Return to add to \(board?.name ?? "your board")")
                .font(.caption)
                .foregroundStyle(.tertiary)
                .padding(.horizontal, 4)
                .transition(.opacity)
        }
    }

    private func icon(for kind: QuickAddToken.Kind) -> String {
        switch kind {
        case .date: return "calendar"
        case .time: return "clock"
        case .priority: return "flag.fill"
        case .label: return "tag"
        case .assignee: return "person"
        case .repeat: return "repeat"
        }
    }

    private func create() {
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !line.isEmpty, let board = boardID ?? model.defaultBoardID, !isCreating else { return }
        isCreating = true
        if errorText != nil { tkWithAnimation(MacTheme.Motion.fadeOut) { errorText = nil } }
        let key = retryKey.flatMap { $0.line == line && $0.board == board ? $0.key : nil } ?? UUID().uuidString
        retryKey = (line, board, key)
        let session = model.sessionRevision
        Task {
            defer { isCreating = false }
            guard session == model.sessionRevision else { return }
            do {
                let outcome = try await model.createQuickTask(line, boardID: board, clientKey: key)
                guard session == model.sessionRevision else { return }
                retryKey = nil
                fieldFocused = true
                // One transaction: the chips and hint go as "Added" comes in.
                tkWithAnimation(MacTheme.Motion.normal) {
                    text = ""
                    created = outcome
                }
                dismissCreated?.cancel()
                dismissCreated = Task {
                    try? await Task.sleep(for: .seconds(6))
                    guard !Task.isCancelled else { return }
                    tkWithAnimation(MacTheme.Motion.fadeOut) { created = nil }
                }
                await model.refreshTasks()
            } catch {
                guard session == model.sessionRevision else { return }
                tkWithAnimation(MacTheme.Motion.normal) { errorText = error.localizedDescription }
            }
        }
    }
}

/// A board's colour as a small rounded square, like the web app's tiles.
struct BoardDot: View {
    let hex: String

    init(board: Board) { hex = BoardStyle.hex(board.colorHex, id: board.id) }
    init(hex: String?, id: String) { self.hex = BoardStyle.hex(hex, id: id) }

    var body: some View {
        RoundedRectangle(cornerRadius: MacTheme.R.boardDot, style: .continuous)
            .fill(Color(hex: hex))
            .overlay {
                RoundedRectangle(cornerRadius: MacTheme.R.boardDot, style: .continuous)
                    .strokeBorder(Color.black.opacity(0.15), lineWidth: 0.5)
            }
            .frame(width: 8, height: 8)
    }
}

private extension QuickAddToken {
    /// Stable chip identity: two tokens never start at the same offset.
    var chipID: String { "\(start)-\(kind.rawValue)" }
}

extension Color {
    /// "#RRGGBB"; anything else is grey.
    init(hex: String) {
        guard hex.count == 7, let v = UInt32(hex.dropFirst(), radix: 16) else { self = .gray; return }
        self.init(.sRGB, red: Double((v >> 16) & 0xFF) / 255, green: Double((v >> 8) & 0xFF) / 255, blue: Double(v & 0xFF) / 255)
    }
}
