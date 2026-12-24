import SwiftUI

/// Taskeni Markdown (src/shared/markdown.jsx): a small, safe subset. Links are http(s) and mailto
/// only; task keys (TSK-12) and @mentions of people on the board are recognised.
enum TaskMarkdown {
    indirect enum Inline: Equatable {
        case text(String), code(String), lineBreak
        case strong([Inline]), em([Inline]), strike([Inline])
        case link(String, [Inline]), autolink(String, String)
        case taskKey(String), mention(String)
    }

    struct Item: Equatable {
        var checked: Bool?
        var line: Int
        var children: [Inline]
        var lists: [List] = []
    }

    struct List: Equatable {
        var ordered: Bool
        var start: Int
        var items: [Item] = []
        var isTask: Bool { !ordered && items.contains { $0.checked != nil } }
    }

    indirect enum Block: Equatable {
        case paragraph([Inline]), heading(Int, [Inline]), list(List), quote([Block]), code(String), rule
    }

    // MARK: inline

    private static func isPunct(_ c: Character) -> Bool { c.isASCII && (c.isPunctuation || c.isSymbol) }
    private static func isAlnum(_ c: Character) -> Bool { c.isASCII && (c.isLetter || c.isNumber) }

    static func safeHref(_ raw: String) -> String? {
        let u = raw.trimmingCharacters(in: .whitespaces)
        guard !u.isEmpty, !u.contains(where: { $0.isWhitespace || ($0.asciiValue ?? 32) < 32 }) else { return nil }
        let low = u.lowercased()
        guard low.hasPrefix("http://") || low.hasPrefix("https://") || low.hasPrefix("mailto:"), let url = URL(string: u) else { return nil }
        if !low.hasPrefix("mailto:") && (url.host() ?? "").isEmpty { return nil }
        return u
    }

    private static func run(_ s: [Character], _ i: Int, _ c: Character) -> Int { var n = 0; while i + n < s.count, s[i + n] == c { n += 1 }; return n }

    /// Where a backtick span opened at `i` closes, or nil.
    private static func codeEnd(_ s: [Character], _ i: Int) -> Int? {
        let n = run(s, i, "`")
        var j = i + n
        while j < s.count {
            guard s[j] == "`" else { j += 1; continue }
            let m = run(s, j, "`")
            if m == n { return j }
            j += m
        }
        return nil
    }

    private static func closer(_ s: [Character], from: Int, _ d: [Character]) -> Int? {
        var j = from
        while j < s.count {
            let c = s[j]
            if c == "\\" { j += 2; continue }
            if c == "`" {
                let n = run(s, j, "`")
                j = codeEnd(s, j).map { $0 + n } ?? j + n
                continue
            }
            if d == ["*"], c == "*", j + 1 < s.count, s[j + 1] == "*" { j += 2; continue }
            if j + d.count <= s.count, Array(s[j..<(j + d.count)]) == d, j > from, !s[j - 1].isWhitespace {
                if d == ["_"], j + 1 < s.count, isAlnum(s[j + 1]) { j += 1; continue }
                return j
            }
            j += 1
        }
        return nil
    }

    private static func labelEnd(_ s: [Character], _ i: Int) -> Int? {
        var depth = 0, j = i
        while j < s.count {
            switch s[j] {
            case "\\": j += 1
            case "`": if let e = codeEnd(s, j) { j = e + run(s, j, "`") - 1 }
            case "[": depth += 1
            case "]": depth -= 1; if depth == 0 { return j }
            default: break
            }
            j += 1
        }
        return nil
    }

    private static func linkDest(_ s: [Character], _ i: Int) -> (url: String, end: Int)? {
        var j = i + 1, url = "", depth = 0
        while j < s.count, s[j] == " " { j += 1 }
        if j < s.count, s[j] == "<" {
            guard let k = s[j...].firstIndex(of: ">") else { return nil }
            url = String(s[(j + 1)..<k])
            j = k + 1
        } else {
            while j < s.count {
                let c = s[j]
                if c == "\\", j + 1 < s.count { url.append(s[j + 1]); j += 2; continue }
                if c == "(" { depth += 1 } else if c == ")" { if depth == 0 { break }; depth -= 1 } else if c.isWhitespace { break }
                url.append(c)
                j += 1
            }
        }
        while j < s.count, s[j] == " " { j += 1 }
        if j < s.count, s[j] == "\"" || s[j] == "'" {
            guard let k = s[(j + 1)...].firstIndex(of: s[j]) else { return nil }
            j = k + 1
            while j < s.count, s[j] == " " { j += 1 }
        }
        guard j < s.count, s[j] == ")" else { return nil }
        return (url, j + 1)
    }

    private static func trimURL(_ url: String) -> String {
        var u = url
        while let last = u.last {
            if "?!.,:;*_~'\"".contains(last) { u.removeLast(); continue }
            if last == ")" || last == "]" {
                let open: Character = last == ")" ? "(" : "["
                if u.count(where: { $0 == last }) > u.count(where: { $0 == open }) { u.removeLast(); continue }
            }
            break
        }
        return u
    }

    static func inline(_ text: String, names: [String] = [], inLink: Bool = false) -> [Inline] {
        let s = Array(text)
        var out: [Inline] = [], buf = "", i = 0
        func flush() { if !buf.isEmpty { out.append(.text(buf)); buf = "" } }
        func push(_ n: Inline) { flush(); out.append(n) }
        func rest(_ max: Int) -> String { String(s[i..<min(s.count, i + max)]) }
        while i < s.count {
            let c = s[i], prev: Character? = i > 0 ? s[i - 1] : nil
            if c == "\\", i + 1 < s.count, isPunct(s[i + 1]) { buf.append(s[i + 1]); i += 2; continue }
            if c == "\n" { push(.lineBreak); i += 1; continue }
            if c == "`" {
                let n = run(s, i, "`")
                guard let end = codeEnd(s, i) else { buf += String(repeating: "`", count: n); i += n; continue }
                var v = String(s[(i + n)..<end]).replacingOccurrences(of: "\n", with: " ")
                if v.count > 2, v.hasPrefix(" "), v.hasSuffix(" "), !v.allSatisfy({ $0 == " " }) { v = String(v.dropFirst().dropLast()) }
                push(.code(v))
                i = end + n
                continue
            }
            if c == "<", !inLink, let m = rest(2048).prefixMatch(of: /<([^\s<>]+)>/) {
                let inner = String(m.1)
                if let href = safeHref(inner) { push(.autolink(href, inner.replacing(/^(?i)mailto:/, with: ""))); i += m.0.count; continue }
                if inner.wholeMatch(of: Self.email) != nil { push(.autolink("mailto:" + inner, inner)); i += m.0.count; continue }
            }
            if c == "[", !inLink, let close = labelEnd(s, i), close + 1 < s.count, s[close + 1] == "(", let d = linkDest(s, close + 1) {
                let children = inline(String(s[(i + 1)..<close]), names: names, inLink: true)
                flush()
                if let href = safeHref(d.url) { out.append(.link(href, children)) } else { out += children }
                i = d.end
                continue
            }
            if c == "*" || c == "~", i + 1 < s.count, s[i + 1] == c {
                if i + 2 < s.count, !s[i + 2].isWhitespace, let end = closer(s, from: i + 2, [c, c]), end > i + 2 {
                    let children = inline(String(s[(i + 2)..<end]), names: names, inLink: inLink)
                    push(c == "*" ? .strong(children) : .strike(children))
                    i = end + 2
                    continue
                }
                buf += String([c, c]); i += 2; continue
            }
            if c == "*" || c == "_" {
                let opens = i + 1 < s.count && !s[i + 1].isWhitespace && s[i + 1] != c && !(c == "_" && prev.map(isAlnum) == true)
                if opens, let end = closer(s, from: i + 1, [c]), end > i + 1 {
                    push(.em(inline(String(s[(i + 1)..<end]), names: names, inLink: inLink)))
                    i = end + 1
                    continue
                }
                buf.append(c); i += 1; continue
            }
            if !inLink, prev.map({ !isAlnum($0) }) ?? true {
                if "hHwW".contains(c), prev.map({ !"/@.:_-".contains($0) }) ?? true,
                   let m = rest(2048).prefixMatch(of: /(?i)(?:https?:\/\/|www\.)[^\s<>"`]+/) {
                    let raw = trimURL(String(m.0)), bare = raw.lowercased().hasPrefix("www.")
                    if raw.count > 4, let href = safeHref(bare ? "https://" + raw : raw) { push(.autolink(href, raw)); i += raw.count; continue }
                }
                if isAlnum(c), prev.map({ !"._%+-".contains($0) }) ?? true, let m = rest(512).prefixMatch(of: Self.email) {
                    let after = i + m.0.count
                    if after >= s.count || !(isAlnum(s[after]) || s[after] == "_" || s[after] == "@") { push(.autolink("mailto:" + m.0, String(m.0))); i = after; continue }
                }
                if c.isASCII, c.isUppercase, prev.map({ $0 != "_" && $0 != "-" }) ?? true, let m = rest(32).prefixMatch(of: /[A-Z]{2,6}-[0-9]+(?![A-Za-z0-9_])/) {
                    push(.taskKey(String(m.0))); i += m.0.count; continue
                }
            }
            if c == "@", !names.isEmpty, prev.map({ !($0.isLetter || $0.isNumber || "_.+-".contains($0)) }) ?? true {
                let hit = names.first { n in
                    let end = i + 1 + n.count
                    return end <= s.count && String(s[(i + 1)..<end]).lowercased() == n.lowercased()
                        && (end == s.count || !(s[end].isLetter || s[end].isNumber || s[end] == "_"))
                }
                if let hit { push(.mention(String(s[i..<(i + 1 + hit.count)]))); i += 1 + hit.count; continue }
            }
            buf.append(c)
            i += 1
        }
        flush()
        return out
    }

    nonisolated(unsafe) private static let email = /[A-Za-z0-9][A-Za-z0-9._%+\-]*@[A-Za-z0-9](?:[A-Za-z0-9\-]*[A-Za-z0-9])?(?:\.[A-Za-z0-9](?:[A-Za-z0-9\-]*[A-Za-z0-9])?)+/

    // MARK: blocks

    private struct Line { var text: String; var line: Int }
    private struct Bullet { var indent: Int; var ordered: Bool; var start: Int; var body: String }

    private static func isRule(_ t: String) -> Bool {
        let u = t.filter { $0 != " " && $0 != "\t" }
        guard t.prefix(while: { $0 == " " }).count <= 3, u.count >= 3, let c = u.first, "-*_".contains(c) else { return false }
        return u.allSatisfy { $0 == c }
    }

    private static func bullet(_ t: String) -> Bullet? {
        if isRule(t) { return nil }
        let indent = { (w: Substring) in w.reduce(0) { $0 + ($1 == "\t" ? 4 : 1) } }
        if let m = t.wholeMatch(of: /([ \t]*)[-*+](?:[ \t]+(.*))?/) { return Bullet(indent: indent(m.1), ordered: false, start: 1, body: String(m.2 ?? "")) }
        if let m = t.wholeMatch(of: /([ \t]*)(\d{1,9})[.)](?:[ \t]+(.*))?/) { return Bullet(indent: indent(m.1), ordered: true, start: Int(m.2) ?? 1, body: String(m.3 ?? "")) }
        return nil
    }

    private static func fence(_ t: String) -> (Character, Int)? {
        guard let m = t.wholeMatch(of: /\ {0,3}(`{3,}|~{3,})\s*[\w+#.\-]*[^`]*/), let c = m.1.first else { return nil }
        return (c, m.1.count)
    }

    private static func heading(_ t: String) -> (Int, String)? {
        guard let m = t.wholeMatch(of: /\ {0,3}(#{1,6})(?:[ \t]+(.*?))?(?:[ \t]+#+)?[ \t]*/) else { return nil }
        return (min(m.1.count, 3), String(m.2 ?? ""))
    }

    private static func quote(_ t: String) -> String? { t.wholeMatch(of: /\ {0,3}> ?(.*)/).map { String($0.1) } }

    private static func startsBlock(_ t: String) -> Bool { fence(t) != nil || isRule(t) || heading(t) != nil || quote(t) != nil || bullet(t) != nil }
    private static func isBlank(_ t: String) -> Bool { t.allSatisfy(\.isWhitespace) }

    private static func blocks(_ lines: [Line], _ names: [String], depth: Int = 0) -> [Block] {
        var out: [Block] = [], i = 0
        while i < lines.count {
            let t = lines[i].text
            if isBlank(t) { i += 1; continue }
            if let (c, n) = fence(t) {
                var body: [String] = []
                i += 1
                while i < lines.count {
                    let u = lines[i].text.trimmingCharacters(in: .whitespaces)
                    if u.count >= n, u.allSatisfy({ $0 == c }) { break }
                    body.append(lines[i].text)
                    i += 1
                }
                i += 1
                out.append(.code(body.joined(separator: "\n")))
                continue
            }
            if isRule(t) { out.append(.rule); i += 1; continue }
            if let (level, body) = heading(t) { out.append(.heading(level, inline(body.trimmingCharacters(in: .whitespaces), names: names))); i += 1; continue }
            if quote(t) != nil, depth < 8 {
                var inner: [Line] = []
                while i < lines.count, let q = quote(lines[i].text) { inner.append(Line(text: q, line: lines[i].line)); i += 1 }
                out.append(.quote(blocks(inner, names, depth: depth + 1)))
                continue
            }
            if bullet(t) != nil { i = listRegion(lines, i, names, &out); continue }
            var para: [String] = []
            while i < lines.count, !isBlank(lines[i].text), para.isEmpty || !startsBlock(lines[i].text) {
                para.append(lines[i].text.trimmingCharacters(in: .whitespaces))
                i += 1
            }
            out.append(.paragraph(inline(para.joined(separator: "\n"), names: names)))
        }
        return out
    }

    private static func listRegion(_ lines: [Line], _ start: Int, _ names: [String], _ out: inout [Block]) -> Int {
        struct Raw { var b: Bullet; var checked: Bool?; var line: Int }
        var items: [Raw] = [], i = start, gap = false
        while i < lines.count {
            let t = lines[i].text
            if isBlank(t) {
                var k = i + 1
                while k < lines.count, isBlank(lines[k].text) { k += 1 }
                if k < lines.count, bullet(lines[k].text) != nil { i = k; gap = true; continue }
                break
            }
            if var b = bullet(t) {
                var checked: Bool?
                if !b.ordered, let m = b.body.wholeMatch(of: /\[([ xX])\](?:[ \t]+(.*))?/) { checked = m.1 != " "; b.body = String(m.2 ?? "") }
                items.append(Raw(b: b, checked: checked, line: lines[i].line))
                gap = false
                i += 1
                continue
            }
            if !items.isEmpty, t.hasPrefix("  ") || t.hasPrefix("\t") || (!gap && !startsBlock(t)) {
                items[items.count - 1].b.body += "\n" + t.trimmingCharacters(in: .whitespaces)
                i += 1
                continue
            }
            break
        }
        // A tree from the indentation: each list takes its items, and deeper ones nest under the last item.
        var at = 0
        func take(_ indent: Int, top: Bool) -> List {
            var list = List(ordered: items[at].b.ordered, start: items[at].b.start)
            while at < items.count {
                let x = items[at]
                if !list.items.isEmpty, x.b.indent > indent + 1 {
                    list.items[list.items.count - 1].lists.append(take(x.b.indent, top: false))
                    continue
                }
                if !top, x.b.indent < indent { break }
                if top, !list.items.isEmpty, x.b.ordered != list.ordered { break }
                list.items.append(Item(checked: x.checked, line: x.line, children: inline(x.b.body, names: names)))
                at += 1
            }
            return list
        }
        while at < items.count { out.append(.list(take(items[at].b.indent, top: true))) }
        return i
    }

    static func parse(_ src: String, names: [String] = []) -> [Block] {
        let lines = src.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false).enumerated().map { Line(text: String($1), line: $0) }
        return blocks(lines, Array(Set(names.filter { !$0.isEmpty })).sorted { $0.count > $1.count })
    }

    /// Ticks or unticks the checkbox on a source line.
    static func toggle(_ src: String, line: Int, checked: Bool) -> String {
        var lines = src.replacingOccurrences(of: "\r\n", with: "\n").split(separator: "\n", omittingEmptySubsequences: false).map(String.init)
        guard lines.indices.contains(line) else { return src }
        lines[line] = lines[line].replacing(/^(\s*(?:>\s?)*\s*[-*+][ \t]+)\[[ xX]\]/) { "\($0.1)[\(checked ? "x" : " ")]" }
        return lines.joined(separator: "\n")
    }
}

/// Markdown as the web's `<TaskMarkdown>` shows it. Task keys that exist open the task.
struct TaskMarkdownView: View {
    let text: String
    var names: [String] = []
    var compact = false
    var type: TKType = .bodySm
    var color: Color = TK.textPrimary
    var onToggle: ((Int, Bool) -> Void)?
    /// Called before a link opens a screen of the app (Keni AI closes its sheet).
    var onOpen: (() -> Void)?
    @Environment(Engine.self) private var engine
    @Environment(Router.self) private var router

    var body: some View {
        let keys = keyed()
        VStack(alignment: .leading, spacing: compact ? 4 : 8) {
            ForEach(Array(TaskMarkdown.parse(text, names: names).enumerated()), id: \.offset) { _, b in AnyView(block(b, keys)) }
        }
        .environment(\.openURL, OpenURLAction { url in
            if url.scheme == "taskeni-in" { onOpen?(); router.go(.task(url.lastPathComponent)); return .handled }
            guard url.scheme != "mailto", AppModel.shared.server.isAppOrigin(url) else { return .systemAction }
            onOpen?()
            router.open(path: AppModel.pathAndQuery(of: url))
            return .handled
        })
    }

    /// The tasks the text names by key.
    private func keyed() -> [String: String] {
        guard text.contains(/[A-Z]{2,6}-\d/) else { return [:] }
        let named = Set(text.matches(of: /[A-Z]{2,6}-[0-9]+/).map { String($0.0) })
        var out: [String: String] = [:]
        for t in engine.state.tasks.values where named.contains(t.string("key")) && engine.state.boards[t.string("boardId")] != nil { out[t.string("key")] = t.id }
        return out
    }

    @ViewBuilder private func block(_ b: TaskMarkdown.Block, _ keys: [String: String]) -> some View {
        switch b {
        case .paragraph(let n): line(n, keys, type, color)
        case .heading(let level, let n):
            line(n, keys, TKType(size: level == 1 ? 18 : level == 2 ? 16 : 14, weight: level == 3 ? .semibold : .medium, lineHeight: 1.38, relativeTo: .headline), TK.textPrimary)
                .accessibilityAddTraits(.isHeader)
        case .list(let l): list(l, keys)
        case .quote(let inner):
            VStack(alignment: .leading, spacing: compact ? 4 : 8) {
                ForEach(Array(inner.enumerated()), id: \.offset) { _, x in nested(x, keys, color: TK.textSecondary) }
            }
            .padding(.leading, 12)
            .overlay(alignment: .leading) { Rectangle().fill(TK.borderSubtle).frame(width: 2) }
        case .code(let c):
            ScrollView(.horizontal) { Text(c).font(.system(size: 12, design: .monospaced)).foregroundStyle(TK.textPrimary).padding(.horizontal, 12).padding(.vertical, 8) }
                .background(TK.surfaceMuted, in: .rect(cornerRadius: 3))
                .overlay(RoundedRectangle(cornerRadius: 3).strokeBorder(TK.borderSubtle, lineWidth: 1))
        case .rule: Rectangle().fill(TK.borderSubtle).frame(height: 1)
        }
    }

    private func nested(_ b: TaskMarkdown.Block, _ keys: [String: String], color: Color) -> some View {
        var v = self
        v.color = color
        return AnyView(v.block(b, keys))
    }

    private func list(_ l: TaskMarkdown.List, _ keys: [String: String]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(Array(l.items.enumerated()), id: \.offset) { i, it in
                HStack(alignment: .firstTextBaseline, spacing: it.checked == nil ? 6 : 8) {
                    if let on = it.checked {
                        TKCheckbox(checked: on, size: 13, label: on ? "Mark item incomplete" : "Mark item complete") { onToggle?(it.line, !on) }
                            .disabled(onToggle == nil).alignmentGuide(.firstTextBaseline) { $0[.bottom] - 2 }
                    } else {
                        Text(l.ordered ? "\(l.start + i)." : "•").tkFont(type).foregroundStyle(color).frame(minWidth: 14, alignment: .trailing)
                    }
                    VStack(alignment: .leading, spacing: 2) {
                        line(it.children, keys, type, it.checked == true ? TK.textSecondary : color, struck: it.checked == true)
                        ForEach(Array(it.lists.enumerated()), id: \.offset) { _, x in AnyView(list(x, keys)) }
                    }
                }
            }
        }
    }

    private func line(_ n: [TaskMarkdown.Inline], _ keys: [String: String], _ t: TKType, _ color: Color, struck: Bool = false) -> some View {
        Text(Self.attributed(n, keys, t, struck: struck))
            .tkFont(t).foregroundStyle(color).tint(TK.textPrimary)
            .multilineTextAlignment(.leading).fixedSize(horizontal: false, vertical: true)
    }

    static func attributed(_ nodes: [TaskMarkdown.Inline], _ keys: [String: String], _ t: TKType, struck: Bool = false) -> AttributedString {
        var out = AttributedString()
        for n in nodes {
            var a: AttributedString
            switch n {
            case .text(let s): a = AttributedString(s)
            case .lineBreak: a = AttributedString("\n")
            case .code(let s):
                a = AttributedString(s)
                a.font = .system(size: t.size * 0.92, design: .monospaced)
                a.backgroundColor = TK.surfaceMuted
            case .strong(let c): a = attributed(c, keys, t.with(weight: .semibold)); a.font = t.with(weight: .semibold).font
            case .em(let c): a = attributed(c, keys, t); a.font = t.font.italic()
            case .strike(let c): a = attributed(c, keys, t); a.strikethroughStyle = .single
            case .link(let href, let c): a = attributed(c, keys, t); a.link = URL(string: href); a.underlineStyle = .single
            case .autolink(let href, let s): a = AttributedString(s); a.link = URL(string: href); a.underlineStyle = .single
            case .taskKey(let k):
                a = AttributedString(k)
                if let id = keys[k]?.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) {
                    a.link = URL(string: "taskeni-in://task/" + id)
                    a.font = t.with(weight: .medium).font
                }
            case .mention(let s):
                a = AttributedString(s)
                a.font = t.with(weight: .medium).font
                a.backgroundColor = TK.surfaceAccentSubtle
                a.foregroundColor = TK.textAccent
            }
            if struck { a.strikethroughStyle = .single }
            out += a
        }
        return out
    }
}
