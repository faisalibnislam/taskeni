import SwiftUI
import TaskeniKit

/// The Guide view (BoardGuide.jsx): one Markdown page on how the board works, and its legend.
struct BoardGuideView: View {
    let data: BoardData
    @Environment(Engine.self) private var engine
    @Environment(Toasts.self) private var toasts
    @State private var draft: String?

    var body: some View {
        let b = data.board, text = b.string("guide"), editable = !Engine.isGuest(data.state)
        VStack(alignment: .leading, spacing: 20) {
            HStack(spacing: 12) {
                TKIcon("book-open", size: 18).foregroundStyle(TK.textTertiary)
                Text("How this board works").tkFont(.label).foregroundStyle(TK.textPrimary).frame(maxWidth: .infinity, alignment: .leading).accessibilityAddTraits(.isHeader)
                if editable && draft == nil { TKButton(text.isEmpty ? "Write a guide" : "Edit guide", icon: "pencil", size: .sm) { draft = text.isEmpty ? BoardGuideText.starter : text }.fixedSize() }
            }
            if let draft {
                let over = draft.utf16.count - BoardGuideText.max
                VStack(alignment: .leading, spacing: 8) {
                    TKTextArea(placeholder: "What each list means, what done looks like, who to ask. Markdown works.", text: Binding(get: { draft }, set: { self.draft = $0 }), rows: 12, maxRows: 24)
                    HStack(spacing: 8) {
                        TKButton("Save guide", variant: .primary, size: .sm) { save(draft) }.disabled(over > 0)
                        TKButton("Cancel", variant: .subtle, size: .sm) { self.draft = nil }
                    }
                    Text(over > 0 ? "Too long: \(over.formatted()) characters over" : "Markdown works. Everyone on the board sees it once after you change it.")
                        .tkFont(.meta).foregroundStyle(over > 0 ? TK.textDanger : TK.textTertiary)
                }
            } else if text.isEmpty {
                Text(editable ? "No guide yet. Write down what each list means, what done looks like and who to ask. New members see it the first time they open the board, and Keni AI follows it." : "This board has no guide yet.")
                    .tkFont(.bodySm).foregroundStyle(TK.textTertiary)
            } else { BoardMarkdown(text: text) }
            BoardLegend(board: b, lists: data.state.lists)
        }
        .padding(24)
        .frame(maxWidth: 720, alignment: .leading)
        .tkCard(shadow: .xs)
        .task(id: text) { engine.markGuideSeen(b.id) }
    }

    private func save(_ text: String) {
        let clean = text.replacing(/\s+$/, with: "")
        engine.edit { s in
            s.boards[data.board.id]?["guide"] = .string(clean)
            // The writer has seen their own version, so it doesn't pop up for them.
            if !clean.isEmpty { Engine.guideSeen(&s, data.board.id, clean) }
        }
        draft = nil
        toasts.push(Toast(tone: .success, title: clean.isEmpty ? "Guide cleared" : "Guide saved"))
    }
}

extension Engine {
    static func guideSeen(_ s: inout AppState, _ board: String, _ text: String) {
        var seen = s.prefs.doc("guideSeen")
        seen[board] = .string(BoardGuideText.hash(text))
        s.prefs["guideSeen"] = .object(seen)
    }

    /// I've read this version of the board's guide.
    func markGuideSeen(_ board: String) {
        let guide = state.boards[board]?.str("guide")
        guard BoardGuideText.shouldShow(guide, seen: state.prefs.doc("guideSeen"), board: board) else { return }
        edit { Engine.guideSeen(&$0, board, guide ?? "") }
    }
}

/// Lists in order with their limits, and labels with their colours (GuideLegend.jsx).
struct BoardLegend: View {
    let board: Doc
    let lists: [String: Doc]

    var body: some View {
        let legend = BoardGuideText.legend(board, lists)
        if !legend.columns.isEmpty || !legend.labels.isEmpty {
            VStack(alignment: .leading, spacing: 20) {
                if !legend.columns.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Lists, in order").tkFont(.label).foregroundStyle(TK.textSecondary).accessibilityAddTraits(.isHeader)
                        ForEach(Array(legend.columns.enumerated()), id: \.element.id) { i, c in
                            HStack(alignment: .firstTextBaseline, spacing: 8) {
                                Text("\(i + 1)").tkFont(.labelSm).foregroundStyle(TK.textTertiary).monospacedDigit().frame(minWidth: 20, alignment: .leading)
                                Text(c.name).tkFont(TKType.bodySm.with(weight: .medium)).foregroundStyle(TK.textPrimary)
                                if !c.notes.isEmpty { Text(c.notes.joined(separator: " · ")).tkFont(.meta).foregroundStyle(TK.textTertiary) }
                            }
                            .accessibilityElement(children: .combine)
                        }
                    }
                }
                if !legend.labels.isEmpty {
                    VStack(alignment: .leading, spacing: 8) {
                        Text("Labels").tkFont(.label).foregroundStyle(TK.textSecondary).accessibilityAddTraits(.isHeader)
                        FlowRow(spacing: 8) { ForEach(legend.labels, id: \.id) { TKTag(text: $0.string("name"), tone: $0.str("tone"), size: .sm) } }
                    }
                }
            }
            .padding(.top, 20)
            .frame(maxWidth: .infinity, alignment: .leading)
            .overlay(alignment: .top) { Rectangle().fill(TK.borderSubtle).frame(height: 1) }
        }
    }
}

/// The guide, once, for anyone who opens a board and hasn't read this version (`GuideFirstVisit`).
struct GuideVisitDialog: View {
    let board: Doc
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        TKDialog("How \(board.string("name")) works", description: "The team wrote this guide for the board. You can open it again from the Guide view.", large: true) {
            VStack(alignment: .leading, spacing: 20) {
                BoardMarkdown(text: board.string("guide"))
                BoardLegend(board: board, lists: engine.state.lists)
            }
        } footer: {
            TKButton("Open the guide", fullWidth: true) { dismiss(); router.go(.board(board.id, view: "guide")) }
            TKButton("Got it", variant: .primary, fullWidth: true) { dismiss() }
        }
        .onDisappear { engine.markGuideSeen(board.id) }
    }
}

/// Markdown as the web shows it (src/shared/markdown.jsx): headings, lists, checkboxes, quotes, code,
/// links, and task keys that open their task.
struct BoardMarkdown: View {
    let text: String
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router

    enum Block: Equatable {
        case heading(Int, String), paragraph(String), quote(String), code(String), rule
        case item(depth: Int, marker: String, text: String), check(depth: Int, done: Bool, text: String)
    }

    static func blocks(_ text: String) -> [Block] {
        var out: [Block] = [], para: [String] = [], quote: [String] = []
        func flush() {
            if !para.isEmpty { out.append(.paragraph(para.joined(separator: "\n"))); para = [] }
            if !quote.isEmpty { out.append(.quote(quote.joined(separator: "\n"))); quote = [] }
        }
        let lines = text.replacingOccurrences(of: "\r\n", with: "\n").components(separatedBy: "\n")
        var i = 0
        while i < lines.count {
            let raw = lines[i], line = raw.trimmingCharacters(in: .whitespaces)
            i += 1
            if line.isEmpty { flush(); continue }
            if line.hasPrefix("```") || line.hasPrefix("~~~") {
                flush()
                let fence = String(line.prefix(3))
                var body: [String] = []
                while i < lines.count, !lines[i].trimmingCharacters(in: .whitespaces).hasPrefix(fence) { body.append(lines[i]); i += 1 }
                i += 1
                out.append(.code(body.joined(separator: "\n")))
                continue
            }
            if line.wholeMatch(of: /([-*_])(?:\s*\1){2,}/) != nil { flush(); out.append(.rule); continue }
            if let m = line.wholeMatch(of: /(#{1,6})\s+(.*?)(?:\s+#+)?/) { flush(); out.append(.heading(min(3, m.1.count), String(m.2))); continue }
            if line.hasPrefix(">") {
                if !para.isEmpty { flush() }
                quote.append(String(line.dropFirst()).trimmingCharacters(in: .whitespaces))
                continue
            }
            let depth = raw.prefix { $0 == " " || $0 == "\t" }.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) } / 2
            if let m = line.wholeMatch(of: /[-*+]\s+\[([ xX])\]\s*(.*)/) { flush(); out.append(.check(depth: depth, done: m.1 != " ", text: String(m.2))); continue }
            if let m = line.wholeMatch(of: /[-*+](?:\s+(.*))?/) { flush(); out.append(.item(depth: depth, marker: "•", text: String(m.1 ?? ""))); continue }
            if let m = line.wholeMatch(of: /(\d{1,9})[.)](?:\s+(.*))?/) { flush(); out.append(.item(depth: depth, marker: m.1 + ".", text: String(m.2 ?? ""))); continue }
            if !quote.isEmpty { flush() }
            para.append(line)
        }
        flush()
        return out
    }

    var body: some View {
        let blocks = Self.blocks(text)
        VStack(alignment: .leading, spacing: 0) {
            ForEach(blocks.indices, id: \.self) { i in
                view(blocks[i]).padding(.top, i == 0 ? 0 : isItem(blocks[i]) && isItem(blocks[i - 1]) ? 2 : 12)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .environment(\.openURL, OpenURLAction { url in
            guard url.scheme == "taskeni-key", let t = engine.state.tasks[url.host(percentEncoded: false) ?? ""] ?? engine.state.tasks.values.first(where: { $0.string("key") == url.lastPathComponent }) else { return .systemAction }
            router.go(.task(t.id))
            return .handled
        })
    }

    private func isItem(_ b: Block) -> Bool { switch b { case .item, .check: true; default: false } }

    @ViewBuilder private func view(_ b: Block) -> some View {
        switch b {
        case .heading(let n, let s): inline(s).tkFont(TKType(size: [18, 16, 14][n - 1], weight: n == 3 ? .semibold : .medium, lineHeight: 1.34, relativeTo: .headline)).foregroundStyle(TK.textPrimary).accessibilityAddTraits(.isHeader)
        case .paragraph(let s): inline(s).tkFont(.bodySm).foregroundStyle(TK.textPrimary)
        case .quote(let s):
            inline(s).tkFont(.bodySm).foregroundStyle(TK.textSecondary).padding(.leading, 16)
                .overlay(alignment: .leading) { Rectangle().fill(TK.borderDefault).frame(width: 2) }
        case .code(let s):
            ScrollView(.horizontal) { Text(s).font(.system(size: 12, design: .monospaced)).foregroundStyle(TK.textPrimary).textSelection(.enabled).padding(.horizontal, 16).padding(.vertical, 12) }
                .scrollIndicators(.hidden).background(TK.surfaceMuted, in: .rect(cornerRadius: 3)).overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(TK.borderSubtle, lineWidth: 1))
        case .rule: Rectangle().fill(TK.borderSubtle).frame(height: 1)
        case .item(let depth, let marker, let s):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                Text(marker).tkFont(.bodySm).foregroundStyle(TK.textPrimary).frame(minWidth: 16, alignment: .trailing)
                inline(s).tkFont(.bodySm).foregroundStyle(TK.textPrimary)
            }
            .padding(.leading, 4 + CGFloat(depth) * 14).accessibilityElement(children: .combine)
        case .check(let depth, let done, let s):
            HStack(alignment: .firstTextBaseline, spacing: 8) {
                TKIcon(done ? "circle-check" : "circle", size: 13).foregroundStyle(TK.textTertiary).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }
                inline(s).tkFont(.bodySm).strikethrough(done).foregroundStyle(done ? TK.textSecondary : TK.textPrimary)
            }
            .padding(.leading, CGFloat(depth) * 14).accessibilityElement(children: .combine).accessibilityValue(Text(done ? "Done" : "Not done"))
        }
    }

    private func inline(_ s: String) -> Text {
        var a = (try? AttributedString(markdown: s, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(s)
        for r in a.runs {
            if let url = r.link {
                // Only web and mail links open; anything else stays text.
                if ["http", "https", "mailto"].contains(url.scheme?.lowercased() ?? "") { a[r.range].underlineStyle = .single } else { a[r.range].link = nil }
            }
        }
        let plain = String(a.characters)
        for m in plain.matches(of: /\b[A-Z]{2,6}-\d+\b/) where engine.state.tasks.values.contains(where: { $0.string("key") == m.0 }) {
            let from = a.index(a.startIndex, offsetByCharacters: plain.distance(from: plain.startIndex, to: m.range.lowerBound))
            let to = a.index(from, offsetByCharacters: m.0.count)
            a[from..<to].link = URL(string: "taskeni-key:///" + m.0)
        }
        return Text(a)
    }
}
