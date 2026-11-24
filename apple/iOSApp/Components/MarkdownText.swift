import SwiftUI
import Synchronization

/// Task descriptions and comments: inline Markdown (bold, italic, code, links), with list,
/// checkbox and heading lines kept readable. Body text, selectable, links in `info`.
struct MarkdownText: View {
    let source: String
    var font: Font = .body
    init(_ source: String, font: Font = .body) {
        self.source = source
        self.font = font
    }

    var body: some View {
        Text(Self.render(source))
            .font(font)
            .foregroundStyle(Palette.ink)
            .tint(Palette.info)
            .textSelection(.enabled)
            .frame(maxWidth: .infinity, alignment: .leading)
    }

    /// Rendered once per text (a page redraws on each keystroke in a composer). Bounded.
    static func render(_ s: String) -> AttributedString {
        if let hit = cache.withLock({ $0[s] }) { return hit }
        let out = parse(s)
        cache.withLock {
            if $0.count > 400 { $0.removeAll(keepingCapacity: true) }
            $0[s] = out
        }
        return out
    }
    private static let cache = Mutex<[String: AttributedString]>([:])

    private static func parse(_ s: String) -> AttributedString {
        let lines = s.split(separator: "\n", omittingEmptySubsequences: false).map { line -> String in
            let t = line.trimmingCharacters(in: .whitespaces)
            if t.hasPrefix("- [ ] ") { return "☐ " + t.dropFirst(6) }
            if t.lowercased().hasPrefix("- [x] ") { return "☑ " + t.dropFirst(6) }
            if t.hasPrefix("- ") || t.hasPrefix("* ") { return "• " + t.dropFirst(2) }
            if t.hasPrefix("#") { return "**" + t.drop(while: { $0 == "#" }).trimmingCharacters(in: .whitespaces) + "**" }
            return String(line)
        }
        let joined = lines.joined(separator: "\n")
        return (try? AttributedString(markdown: joined, options: .init(interpretedSyntax: .inlineOnlyPreservingWhitespace))) ?? AttributedString(joined)
    }
}
