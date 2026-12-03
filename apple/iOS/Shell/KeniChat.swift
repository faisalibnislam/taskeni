import SwiftUI

/// Keni AI as a native chat (docs/IOS_HYBRID_PLAN.md, Phase 3). The same Convex functions and the
/// same rules as the web panel run in the page's engine: Keni proposes changes, nothing changes
/// until you tap Apply, and one Undo takes the batch back.
struct KeniChat: View {
    let engine: Engine
    /// Opens a page of the app (a task or board Keni names) and closes the chat.
    let open: (String) -> Void
    @Environment(\.dismiss) private var dismiss
    @State private var draft = ""
    @State private var asking: String?
    @State private var error: String?
    @State private var applying: String?
    @State private var undoable: String?
    @FocusState private var focused: Bool

    private var feed: KeniFeed? { engine.keni }
    private static let examples = [
        String(localized: "What's overdue for me this week?"),
        String(localized: "Move everything tagged launch to next Monday"),
        String(localized: "Set up a board for our product launch"),
    ]

    var body: some View {
        NavigationStack {
            content
                .navigationTitle(String(localized: "Keni AI"))
                .navigationBarTitleDisplayMode(.inline)
                .toolbar {
                    ToolbarItem(placement: .topBarLeading) {
                        Button(String(localized: "Done")) { dismiss() }
                    }
                    ToolbarItem(placement: .topBarTrailing) {
                        Button { newChat() } label: { Image(systemName: "square.and.pencil") }
                            .accessibilityLabel(Text("New Chat"))
                            .disabled(feed?.messages.isEmpty ?? true)
                    }
                }
        }
        .onAppear { engine.watch("keni") }
        .onDisappear { engine.unwatch("keni") }
    }

    @ViewBuilder
    private var content: some View {
        if let feed, !feed.loading {
            if !feed.available || !feed.enabled {
                ContentUnavailableView {
                    Label(String(localized: "Keni AI Is Off"), image: "KeniMark")
                } description: {
                    Text(feed.canManage
                         ? "Turn on Keni AI for this workspace in Settings › Keni AI on the web."
                         : "An owner or admin can turn on Keni AI for this workspace.")
                }
            } else {
                chat(feed)
            }
        } else {
            ProgressView()
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
    }

    private func chat(_ feed: KeniFeed) -> some View {
        ScrollViewReader { proxy in
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 14) {
                    if feed.messages.isEmpty && asking == nil {
                        intro
                    }
                    ForEach(feed.messages) { message in
                        if message.role == "user" {
                            UserBubble(text: message.text)
                        } else {
                            answer(message)
                        }
                    }
                    if let asking, !feed.messages.contains(where: { $0.role == "user" && $0.text == asking }) {
                        UserBubble(text: asking)
                    }
                    if asking != nil {
                        HStack(spacing: 8) {
                            ProgressView()
                            Text("Keni AI is reading your boards…").foregroundStyle(.secondary)
                        }
                        .font(.callout)
                        .id("thinking")
                    }
                    if let error {
                        Label(error, systemImage: "exclamationmark.triangle")
                            .font(.callout)
                            .foregroundStyle(.red)
                    }
                    Color.clear.frame(height: 1).id("end")
                }
                .padding()
            }
            .scrollDismissesKeyboard(.interactively)
            .onChange(of: feed.messages.count) { _, _ in withAnimation { proxy.scrollTo("end", anchor: .bottom) } }
            .onChange(of: asking) { _, _ in withAnimation { proxy.scrollTo("end", anchor: .bottom) } }
            .onAppear { proxy.scrollTo("end", anchor: .bottom) }
            .safeAreaInset(edge: .bottom) { composer(feed) }
        }
    }

    private var intro: some View {
        VStack(alignment: .leading, spacing: 12) {
            Image("KeniMark").resizable().frame(width: 40, height: 40)
            Text("Ask about your boards, or describe a change.")
                .font(.headline)
            Text("Keni AI reads the boards you can see. It asks before it changes anything.")
                .font(.callout)
                .foregroundStyle(.secondary)
            ForEach(Self.examples, id: \.self) { example in
                Button { ask(example) } label: {
                    Text(example)
                        .font(.callout)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.background.secondary, in: .capsule)
                }
                .buttonStyle(.plain)
            }
        }
        .padding(.vertical, 8)
    }

    private func answer(_ m: KeniFeed.Message) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            if !m.text.isEmpty {
                Text(m.text)
                    .textSelection(.enabled)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
            let proposed = m.proposed
            if !proposed.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Proposed changes").font(.footnote.weight(.semibold)).foregroundStyle(.secondary)
                    ForEach(proposed) { change in
                        VStack(alignment: .leading, spacing: 2) {
                            Label(change.line, systemImage: "circle.dashed")
                            if let warn = change.warn { Text(warn).font(.caption).foregroundStyle(.secondary).padding(.leading, 28) }
                        }
                        .font(.callout)
                    }
                    Text("Nothing changes until you tap Apply.")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    HStack {
                        Button(String(localized: "Discard"), role: .cancel) {
                            engine.run("keni.discard", ["messageId": m.id])
                        }
                        .buttonStyle(.bordered)
                        Button {
                            apply(m)
                        } label: {
                            if applying == m.id { ProgressView() } else { Text("Apply") }
                        }
                        .buttonStyle(.borderedProminent)
                        .disabled(applying != nil)
                    }
                }
                .padding(12)
                .background(.background.secondary, in: .rect(cornerRadius: 14))
            }
            let settled = m.changes.filter { $0.state != "proposed" }
            if !settled.isEmpty {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(settled) { change in
                        Label(change.line, systemImage: icon(for: change.state))
                            .font(.caption)
                            .foregroundStyle(change.state == "failed" ? .red : .secondary)
                    }
                }
                if undoable == m.id {
                    Button(String(localized: "Undo")) {
                        undoable = nil
                        engine.run("undo")
                    }
                    .font(.callout)
                }
            }
        }
    }

    private func icon(for state: String?) -> String {
        switch state {
        case "applied": "checkmark.circle.fill"
        case "failed": "exclamationmark.circle"
        case "undone": "arrow.uturn.backward.circle"
        default: "minus.circle"
        }
    }

    private func composer(_ feed: KeniFeed) -> some View {
        HStack(alignment: .bottom, spacing: 8) {
            TextField(String(localized: "Ask Keni AI"), text: $draft, axis: .vertical)
                .lineLimit(1...5)
                .focused($focused)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(.background.secondary, in: .rect(cornerRadius: 20))
                .submitLabel(.send)
                .onSubmit { ask(draft) }
                .disabled(feed.exhausted)
            Button { ask(draft) } label: {
                Image(systemName: "arrow.up.circle.fill").font(.system(size: 32))
            }
            .disabled(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty || asking != nil || feed.exhausted)
            .accessibilityLabel(Text("Send"))
        }
        .padding(.horizontal)
        .padding(.vertical, 8)
        .background(.bar)
        .overlay(alignment: .top) {
            if feed.exhausted {
                Text("This workspace has used its Keni AI credits for now.")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .offset(y: -18)
            }
        }
    }

    private func ask(_ text: String) {
        let question = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !question.isEmpty, asking == nil else { return }
        draft = ""
        error = nil
        asking = question
        Task {
            do {
                try await engine.command("keni.ask", ["question": question])
            } catch {
                self.error = error.localizedDescription
                draft = question
            }
            asking = nil
        }
    }

    private func apply(_ m: KeniFeed.Message) {
        applying = m.id
        Task {
            do {
                let r = try await engine.command("keni.apply", ["messageId": m.id])
                if r.int("applied") > 0 { undoable = m.id }
                if r.int("failed") > 0 { error = String(localized: "Some changes couldn't be made. Check the list above.") }
            } catch {
                self.error = error.localizedDescription
            }
            applying = nil
        }
    }

    private func newChat() {
        undoable = nil
        error = nil
        engine.run("keni.new")
    }
}

private struct UserBubble: View {
    let text: String
    var body: some View {
        HStack {
            Spacer(minLength: 48)
            Text(text)
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
                .background(Color.accentColor.opacity(0.16), in: .rect(cornerRadius: 18))
                .textSelection(.enabled)
        }
    }
}

/// New Task: a title on one of your boards, optionally due and assigned to you. Created through the
/// page's engine like any change made in the app.
struct QuickAddSheet: View {
    let engine: Engine
    @Environment(\.dismiss) private var dismiss
    @State private var title = ""
    @State private var boardId: String?
    @State private var hasDue = false
    @State private var due = Date()
    @State private var mine = true
    @State private var saving = false
    @State private var error: String?
    @FocusState private var focused: Bool

    private var boards: [EngineBoard] {
        var seen = Set<String>()
        return (engine.boards?.sections ?? []).flatMap(\.boards).filter { seen.insert($0.id).inserted }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField(String(localized: "Task title"), text: $title, axis: .vertical)
                        .focused($focused)
                        .lineLimit(1...4)
                }
                Section {
                    Picker(String(localized: "Board"), selection: $boardId) {
                        ForEach(boards) { board in Text(board.name).tag(Optional(board.id)) }
                    }
                    Toggle(String(localized: "Assign to Me"), isOn: $mine)
                    Toggle(String(localized: "Due Date"), isOn: $hasDue.animation())
                    if hasDue {
                        DatePicker(String(localized: "Due"), selection: $due, displayedComponents: .date)
                    }
                }
                if let error {
                    Section { Text(error).foregroundStyle(.red) }
                }
            }
            .navigationTitle(String(localized: "New Task"))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) { Button(String(localized: "Cancel")) { dismiss() } }
                ToolbarItem(placement: .confirmationAction) {
                    Button(String(localized: "Add")) { save() }
                        .disabled(saving || boardId == nil || title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
        .onAppear {
            focused = true
            if boardId == nil { boardId = boards.first?.id }
        }
        .presentationDetents([.medium, .large])
    }

    private func save() {
        guard let boardId else { return }
        saving = true
        var args: [String: Any] = ["boardId": boardId, "title": title, "mine": mine]
        if hasDue {
            let f = DateFormatter()
            f.calendar = Calendar(identifier: .gregorian)
            f.locale = Locale(identifier: "en_US_POSIX")
            f.dateFormat = "yyyy-MM-dd"
            args["dueDate"] = f.string(from: due)
        }
        Task {
            do {
                try await engine.command("addTask", args)
                dismiss()
            } catch {
                self.error = error.localizedDescription
                saving = false
            }
        }
    }
}
