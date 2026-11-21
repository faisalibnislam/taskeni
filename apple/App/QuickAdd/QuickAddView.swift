import SwiftUI
import TaskeniKit

/// Quick add: one line in plain language ("Write brief tomorrow 3pm !high #design @priya"),
/// live chips showing what was understood, a board, and an offline queue.
struct QuickAddView: View {
    @Environment(Router.self) private var router
    @Bindable var state: AppState
    @Environment(\.tkDismiss) private var tkDismiss
    @Environment(\.dynamicTypeSize) private var typeSize
    @Environment(\.horizontalSizeClass) private var hSize
    @State private var text = ""
    @State private var pickingBoard = false
    @State private var boardID: String?
    @State private var isSending = false
    /// The client key of a create that failed: sending the same line to the same board again
    /// reuses it, so a request that reached the server after all returns that task, not a copy.
    @State private var retryKey: (line: String, board: String, key: UUID)?
    @State private var keepOpen = false
    @State private var error: String?
    @State private var legacyToSend: PendingTask?
    /// A queued task to remove: it hasn't reached the server, so removing it loses it.
    @State private var pendingToRemove: PendingTask?
    @State private var boardLabels: [LabelTag] = []
    /// The form scrolls (it's taller than its room): a hairline shows above the buttons on iPad
    /// when the content runs under them (landscape with the keyboard up). Read from the scroll
    /// view's geometry, written only when it flips.
    @State private var scrolls = false
    /// The iPad dialog's cap on the form's height (see `HugsContentHeight`).
    private static let formCap: CGFloat = 490
    @FocusState private var focused: Bool

    private var parsed: QuickAddResult {
        QuickAdd.parse(text, context: QuickAddContext(
            today: state.today,
            members: state.people.isEmpty ? nil : state.people.map { QuickAddMember(id: $0.id, name: $0.name, email: $0.email) },
            labels: boardLabels.isEmpty ? nil : boardLabels.map { QuickAddLabel(id: $0.id, name: $0.name) }))
    }
    private var canAdd: Bool { !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && (boardID ?? state.defaultBoardID) != nil && !isSending && state.isLinked }
    private var boardName: String { state.boards.first { $0.id == boardID }?.name ?? state.prefs.defaultBoardName ?? "Board" }

    private func dismiss() { tkDismiss() }

    /// The form is taller than the room it has, so it scrolls under the buttons.
    /// iPad only: the phone's bottom sheet keeps its own layout.
    private var overflows: Bool { hSize == .regular && scrolls }

    private var header: some View {
        HStack(spacing: 8) {
            Text("New task")
                .font(TK.Font.h3)
                .foregroundStyle(TK.ink)
                .accessibilityAddTraits(.isHeader)
            if !state.isOnline {
                TKTag(text: "Offline", fill: TK.muted, ink: TK.ink2, icon: "cloud-off")
            }
            Spacer()
            TKIconButton(icon: "x", label: "Close", variant: .subtle, size: .sm) { dismiss() }
                .frame(minWidth: 32, minHeight: 32)
                .accessibilityIdentifier("quickAdd.close")
        }
    }

    private var actions: some View {
        (typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 12)) : AnyLayout(HStackLayout(spacing: 12))) {
            TKButton("Cancel", variant: .secondary, fullWidth: true) { dismiss() }
                .accessibilityIdentifier("quickAdd.cancel")
            TKButton(isSending ? "Creating…" : "Create task", variant: .primary, loading: isSending, fullWidth: true, action: add)
                .accessibilityIdentifier("quickAdd.create")
                .disabled(!canAdd)
                .keyboardShortcut(.return, modifiers: .command)
        }
    }

    /// Chips keyed by what they say (kind and value, numbered when repeated), not by position:
    /// typing before a token moves it without making it a different chip.
    private static func chips(_ tokens: [QuickAddToken]) -> [(id: String, token: QuickAddToken)] {
        var seen: [String: Int] = [:]
        return tokens.map { t in
            let base = t.kind.rawValue + ":" + t.value
            seen[base, default: 0] += 1
            return (seen[base]! == 1 ? base : base + "#\(seen[base]!)", t)
        }
    }

    var body: some View {
        let parsed = self.parsed
        VStack(spacing: 0) {
            header.padding(.horizontal, 20).padding(.top, 20)
                .zIndex(1)
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Task").font(TK.Font.label).foregroundStyle(TK.ink2)
                        TextField("", text: $text, prompt: Text("Review launch email tomorrow 3pm").foregroundStyle(TK.placeholder), axis: .vertical)
                            .font(TK.Font.body)
                            .foregroundStyle(TK.ink)
                            .lineLimit(typeSize.isAccessibilitySize ? 2...3 : 2...5)
                            .focused($focused)
                            .submitLabel(.send)
                            .onSubmit(add)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 12)
                            .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous))
                            .overlay { RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous).strokeBorder(focused ? TK.focus : TK.border) }
                            .background { RoundedRectangle(cornerRadius: TK.R.xl, style: .continuous).stroke(TK.focusRing, lineWidth: focused ? 6 : 0).padding(-1) }
                            .tkAnimation(TK.Motion.fast, value: focused)
                            .accessibilityLabel("New task")
                            .accessibilityIdentifier("quickAdd.field")
                        if !parsed.tokens.isEmpty {
                            FlowLayout {
                                ForEach(Self.chips(parsed.tokens), id: \.id) { chip in
                                    let token = chip.token
                                    HStack(spacing: 4) {
                                        TKIcon(icon(token.kind), size: 12)
                                        Text(token.display)
                                    }
                                    .font(TK.Font.label)
                                    .padding(.horizontal, 8)
                                    .frame(minHeight: 22)
                                    .background(TK.accentSubtle, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
                                    .foregroundStyle(TK.ink)
                                    .accessibilityElement(children: .ignore)
                                    .accessibilityLabel(spoken(token))
                                }
                            }
                            .transition(.opacity)
                        } else {
                            Text("@person  #label  !priority  “tomorrow 3pm”  “every monday”")
                                .font(TK.Font.meta)
                                .foregroundStyle(TK.ink3)
                        }
                    }
                    // The chips row appearing fades (above); the field's layout doesn't animate on
                    // every keystroke.
                    .tkAnimation(TK.Motion.normal, value: parsed.tokens.isEmpty)

                    VStack(alignment: .leading, spacing: 8) {
                        Text("Board").font(TK.Font.label).foregroundStyle(TK.ink2)
                        Button {
                            Haptics.select()
                            tkWithAnimation(TK.Motion.normal) { pickingBoard.toggle() }
                        } label: {
                            HStack(spacing: 8) {
                                if let b = state.boards.first(where: { $0.id == (boardID ?? state.defaultBoardID) }) {
                                    BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 20)
                                }
                                Text(state.boards.isEmpty ? (state.prefs.defaultBoardName ?? "Loading boards…") : boardName).lineLimit(1)
                                Spacer()
                                TKIcon("chevron-down", size: 14).foregroundStyle(TK.ink3).rotationEffect(.degrees(pickingBoard ? 180 : 0))
                            }
                            .font(TK.Font.body)
                            .foregroundStyle(TK.ink)
                            .padding(.horizontal, 12)
                            .tkControlHeight(40, fixed: !typeSize.isAccessibilitySize)
                            .background(TK.surface, in: RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous))
                            .overlay { RoundedRectangle(cornerRadius: TK.R.lg, style: .continuous).strokeBorder(pickingBoard ? TK.focus : TK.border) }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                        .disabled(state.boards.isEmpty)
                        .accessibilityLabel("Board: \(boardName)")
                        .accessibilityIdentifier("quickAdd.board")
                        if pickingBoard {
                            ScrollView {
                                VStack(spacing: 0) {
                                    ForEach(state.boards) { b in
                                        let on = b.id == (boardID ?? state.defaultBoardID)
                                        Button {
                                            Haptics.select()
                                            boardID = b.id
                                            tkWithAnimation(TK.Motion.normal) { pickingBoard = false }
                                        } label: {
                                            HStack(spacing: 12) {
                                                BoardTile(id: b.id, icon: b.icon, colorHex: b.colorHex, size: 20)
                                                Text(b.name).font(TK.Font.body).foregroundStyle(TK.ink).lineLimit(1)
                                                Spacer()
                                                if on { TKIcon("check", size: 15).foregroundStyle(TK.ink) }
                                            }
                                            .padding(.horizontal, 12)
                                            .frame(minHeight: 42)
                                            .contentShape(Rectangle())
                                        }
                                        .buttonStyle(TKRowPressStyle(radius: TK.R.md))
                                        .accessibilityAddTraits(on ? [.isButton, .isSelected] : .isButton)
                                    }
                                }
                                .padding(4)
                            }
                            .scrollIndicators(.hidden)
                            .frame(maxHeight: 230)
                            .overlay { RoundedRectangle(cornerRadius: TK.R.card, style: .continuous).strokeBorder(TK.borderSubtle) }
                            .tkShadow(.popover, fill: TK.surface, radius: TK.R.card)
                            .transition(.opacity.combined(with: .scale(scale: 0.98, anchor: .top)))
                        }
                    }

                    if let error {
                        HStack(spacing: 8) {
                            TKIcon("circle-alert", size: 15)
                            Text(error).font(TK.Font.bodySm)
                        }
                        .foregroundStyle(TK.danger)
                    }

                    Toggle(isOn: $keepOpen) { Text("Add another after this one").font(TK.Font.body).foregroundStyle(TK.ink) }
                        .toggleStyle(WebToggleStyle())
                        .padding(.vertical, 2)

                    if !state.pending.isEmpty { pendingList }
                }
                .padding(.horizontal, 20)
                .padding(.top, 16)
                .padding(.bottom, 16)
                .frame(maxWidth: 560)
                .frame(maxWidth: .infinity)
            }
            .scrollIndicators(.hidden)
            .accessibilityIdentifier("quickAdd.scroll")
            .scrollBounceBehavior(.basedOnSize)
            .scrollDismissesKeyboard(.interactively)
            .contentShape(Rectangle())
            // With hysteresis: turning it on gives the buttons 12pt more, which takes 12pt from the
            // room the form has, so content within 12pt of the room could flip it back and forth.
            // On once it overflows; off only once it fits with at least 16pt to spare. Measured
            // against the room itself, so the iPhone sheet (no cap) behaves as the iPad dialog does.
            .onScrollGeometryChange(for: QuickAddFit.self) { g in
                let content = g.contentSize.height + g.contentInsets.top + g.contentInsets.bottom
                if content > g.containerSize.height + 1 { return .overflows }
                return content < g.containerSize.height - 16 ? .fits : .between
            } action: { _, fit in
                switch fit {
                case .overflows: if !scrolls { scrolls = true }
                case .fits: if scrolls { scrolls = false }
                case .between: break
                }
            }
            // iPad: the dialog is as tall as its content (filling 620pt left a blank band), up to 490
            // for the scroll area; the phone's bottom sheet keeps its own layout.
            .modifier(HugsContentHeight(max: hSize == .regular ? Self.formCap : nil))
            actions.padding(.horizontal, 20).padding(.bottom, 16)
                .padding(.top, overflows ? 12 : 0)
                .overlay(alignment: .top) {
                    if overflows { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
                }
                .zIndex(1)
        }
        // A max height makes a frame take all of it; the iPad dialog caps its scroll area instead
        // (490 + title + buttons is the same 620), so it ends where its content does.
        .frame(maxWidth: 560, maxHeight: hSize == .regular ? nil : 620)
        .onAppear {
            boardID = router.quickAddBoardID ?? boardID ?? state.defaultBoardID
            if let draft = router.quickAddDraft { text = draft }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { focused = true }
        }
        // Retain the draft as it changes, without depending on dismissal callbacks.
        .onChange(of: text) { _, value in router.quickAddDraft = value.isEmpty ? nil : value }
        .onChange(of: boardID) { _, value in router.quickAddBoardID = value }
        .task { if state.boards.isEmpty { await state.refreshBoards(); if boardID == nil { boardID = state.defaultBoardID } } }
        .task { await state.loadPeople() }
        .task(id: boardID) {
            guard let id = boardID ?? state.defaultBoardID else { return }
            let labels = await state.boardDetail(id)?.labels ?? []
            guard !Task.isCancelled else { return }
            boardLabels = labels
        }
        .alert("Remove this task?", isPresented: Binding(get: { pendingToRemove != nil }, set: { if !$0 { pendingToRemove = nil } }), presenting: pendingToRemove) { item in
            Button("Remove", role: .destructive) { Task { await state.removePending(item.id) } }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("It hasn't been sent yet, so it will be lost.")
        }
        .alert("Send this saved task?", isPresented: Binding(get: { legacyToSend != nil }, set: { if !$0 { legacyToSend = nil } }), presenting: legacyToSend) { item in
            Button("Send") { Task { await state.recoverLegacyPending(item.id) } }
            Button("Cancel", role: .cancel) {}
        } message: { _ in
            Text("This task was saved by an older app version without account information. Send it using the account and workspace you're signed into now?")
        }
    }

    /// Tasks made offline, waiting to send: retry or remove each.
    private var pendingList: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                TKSectionTitle(text: "Waiting to send")
                Text("\(state.pending.count)").font(TK.Font.labelSm).monospacedDigit().foregroundStyle(TK.ink3)
            }
            ForEach(state.pending) { item in
                HStack(alignment: .top, spacing: 12) {
                    TKIcon(item.failure == nil ? "clock" : "circle-alert", size: 15)
                        .foregroundStyle(item.failure == nil ? TK.ink3 : TK.danger)
                        .padding(.top, 2)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(item.title).font(TK.Font.taskTitleSm).foregroundStyle(TK.ink)
                        Text(item.owner == nil ? "Saved by an older version. Confirm the account before sending." : (item.failure ?? "\(item.boardName ?? "Board") · sends when you're online"))
                            .font(TK.Font.meta)
                            .foregroundStyle(item.failure == nil ? TK.ink3 : TK.danger)
                    }
                    Spacer()
                    if item.owner == nil {
                        TKIconButton(icon: "upload", label: "Send with this account", variant: .subtle, size: .sm) { legacyToSend = item }
                            .frame(minWidth: 44, minHeight: 44)
                    } else if item.failure != nil {
                        TKIconButton(icon: "repeat", label: "Try again", variant: .subtle, size: .sm) { Task { await state.retryPending(item.id) } }
                            .frame(minWidth: 44, minHeight: 44)
                    }
                    TKIconButton(icon: "trash", label: "Remove", variant: .destructive, size: .sm) { pendingToRemove = item }
                        .frame(minWidth: 44, minHeight: 44)
                }
                .padding(12)
                .tkRow()
            }
        }
    }

    private func spoken(_ token: QuickAddToken) -> String {
        switch token.kind {
        case .date: return "Due \(token.display)"
        case .time: return "At \(token.display)"
        case .priority: return "Priority \(token.display)"
        case .label: return "Label \(token.display)"
        case .assignee: return "Assign to \(token.display)"
        case .repeat: return "Repeats \(token.display)"
        }
    }

    private func icon(_ kind: QuickAddToken.Kind) -> String {
        switch kind {
        case .date: return "calendar"
        case .time: return "clock"
        case .priority: return "flag"
        case .label: return "tag"
        case .assignee: return "user"
        case .repeat: return "repeat"
        }
    }

    private func add() {
        let line = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard canAdd, let board = boardID ?? state.defaultBoardID else { return }
        let revision = state.dataRevision
        let key = retryKey.flatMap { $0.line == line && $0.board == board ? $0.key : nil } ?? UUID()
        retryKey = (line, board, key)
        isSending = true
        error = nil
        Task {
            defer { isSending = false }
            guard revision == state.dataRevision else { return }
            do {
                let result = try await state.add(line, boardID: board, clientKey: key)
                guard revision == state.dataRevision else { return }
                retryKey = nil
                switch result {
                case .created(let outcome):
                    Haptics.success()
                    state.toast = ToastMessage(text: "Added \(outcome.task.key)" + (outcome.note.map { ". \($0)" } ?? ""), icon: "plus.circle.fill", undoTitle: "Open", undo: { [router] in router.openTask(outcome.task.key) })
                    Platform.announce("Added \(outcome.task.key)")
                case .queued:
                    Haptics.tap()
                    state.toast = ToastMessage(text: "Saved offline. It'll be sent when you're back online.", icon: "tray.and.arrow.down.fill")
                }
                text = ""
                // Sent: never offer this text again as a retained draft (that would add it twice).
                router.quickAddDraft = nil
                if keepOpen { focused = true } else { dismiss() }
            } catch {
                guard revision == state.dataRevision else { return }
                Haptics.warning()
                self.error = state.message(for: error)
            }
        }
    }
}

/// How the Quick Add form sits in its scroll view: overflowing, fitting with room to spare, or in
/// the band between (where the hairline keeps whatever it was).
private enum QuickAddFit: Equatable {
    case overflows, between, fits
}

/// A scroll view as tall as its content, up to `max` and the room it's offered, then it scrolls.
/// A layout rather than a measured height: the content's ideal height is asked for during layout,
/// so no geometry → state → layout round trip. `max` nil passes the offer through unchanged.
private struct HugsContentHeight: ViewModifier {
    let max: CGFloat?
    func body(content: Content) -> some View { HugHeightLayout(max: max) { content } }
}

private struct HugHeightLayout: Layout {
    let max: CGFloat?

    private func proposal(for proposal: ProposedViewSize, _ view: LayoutSubview) -> ProposedViewSize {
        guard let max else { return proposal }
        // A scroll view's ideal height (nil height offered) is its content's.
        let ideal = view.sizeThatFits(ProposedViewSize(width: proposal.width, height: nil)).height
        return ProposedViewSize(width: proposal.width, height: min(ideal, max, proposal.height ?? .infinity))
    }

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        guard let view = subviews.first else { return .zero }
        let p = self.proposal(for: proposal, view)
        let size = view.sizeThatFits(p)
        return max == nil ? size : CGSize(width: size.width, height: p.height ?? size.height)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        subviews.first?.place(at: bounds.origin, proposal: ProposedViewSize(bounds.size))
    }
}
