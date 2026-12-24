import SwiftUI
import UIKit

/// A multi-line field that knows where the caret is (for @mentions), takes pasted pictures, and
/// answers ⌘↩ and Return. Grows with its text from `minLines`; the look comes from `TaskTextArea`.
struct TaskTextView: UIViewRepresentable {
    @Binding var text: String
    @Binding var focused: Bool
    var caret: Binding<Int>?
    var size: CGFloat = 16
    var minLines = 2
    var maxLines = 12
    var label = ""
    /// Return submits; Shift+Return on a keyboard starts a new line (Keni AI).
    var returnSubmits = false
    var onSubmit: (() -> Void)?
    var onPasteImages: (([UIImage]) -> Void)?

    static func font(_ size: CGFloat) -> UIFont {
        UIFontMetrics(forTextStyle: .body).scaledFont(for: UIFont(name: "Geist-Regular", size: size) ?? .systemFont(ofSize: size))
    }

    func makeCoordinator() -> Coordinator { Coordinator(self) }

    func makeUIView(context: Context) -> Field {
        let v = Field()
        v.delegate = context.coordinator
        v.backgroundColor = .clear
        v.textContainerInset = .zero
        v.textContainer.lineFragmentPadding = 0
        v.adjustsFontForContentSizeCategory = true
        v.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        v.setContentHuggingPriority(.defaultLow, for: .horizontal)
        return v
    }

    func updateUIView(_ v: Field, context: Context) {
        context.coordinator.parent = self
        v.owner = context.coordinator
        v.accessibilityLabel = label
        v.accessibilityIdentifier = label
        v.font = Self.font(size)
        v.textColor = UIColor(TK.textPrimary)
        v.tintColor = UIColor(TK.textPrimary)
        v.returnKeyType = returnSubmits ? .send : .default
        if v.text != text {
            v.text = text
            if let c = caret?.wrappedValue { v.selectedRange = NSRange(location: min(c, (text as NSString).length), length: 0) }
        }
        if focused && !v.isFirstResponder {
            DispatchQueue.main.async { if v.window != nil { v.becomeFirstResponder() } }
        } else if !focused && v.isFirstResponder {
            DispatchQueue.main.async { v.resignFirstResponder() }
        }
    }

    func sizeThatFits(_ proposal: ProposedViewSize, uiView v: Field, context: Context) -> CGSize? {
        guard let w = proposal.width, w.isFinite, w > 0 else { return nil }
        let line = Self.font(size).lineHeight
        let fit = v.sizeThatFits(CGSize(width: w, height: .greatestFiniteMagnitude)).height
        let h = min(max(fit, line * CGFloat(minLines)), line * CGFloat(maxLines))
        v.isScrollEnabled = fit > h + 1
        return CGSize(width: w, height: ceil(h))
    }

    final class Field: UITextView {
        weak var owner: Coordinator?

        override var keyCommands: [UIKeyCommand]? {
            guard let p = owner?.parent, p.onSubmit != nil else { return super.keyCommands }
            var k = [UIKeyCommand(input: "\r", modifierFlags: .command, action: #selector(submit))]
            if p.returnSubmits { k.append(UIKeyCommand(input: "\r", modifierFlags: .shift, action: #selector(newLine))) }
            k.forEach { $0.wantsPriorityOverSystemBehavior = true }
            return k
        }

        @objc private func submit() { owner?.parent.onSubmit?() }
        @objc private func newLine() { insertText("\u{2028}") }

        override func canPerformAction(_ action: Selector, withSender sender: Any?) -> Bool {
            if action == #selector(paste(_:)), owner?.parent.onPasteImages != nil, UIPasteboard.general.hasImages { return true }
            return super.canPerformAction(action, withSender: sender)
        }

        override func paste(_ sender: Any?) {
            if let take = owner?.parent.onPasteImages, !UIPasteboard.general.hasStrings, let images = UIPasteboard.general.images, !images.isEmpty {
                take(images)
            } else {
                super.paste(sender)
            }
        }
    }

    final class Coordinator: NSObject, UITextViewDelegate {
        var parent: TaskTextView
        init(_ parent: TaskTextView) { self.parent = parent }

        func textView(_ v: UITextView, shouldChangeTextIn range: NSRange, replacementText t: String) -> Bool {
            if parent.returnSubmits && t == "\n" { parent.onSubmit?(); return false }
            if t == "\u{2028}" { v.replace(v.selectedTextRange ?? UITextRange(), withText: "\n"); return false }
            return true
        }

        func textViewDidChange(_ v: UITextView) {
            parent.caret?.wrappedValue = v.selectedRange.location
            parent.text = v.text
        }

        func textViewDidChangeSelection(_ v: UITextView) {
            guard v.isFirstResponder, let caret = parent.caret, caret.wrappedValue != v.selectedRange.location else { return }
            let at = v.selectedRange.location
            DispatchQueue.main.async { caret.wrappedValue = at }
        }

        func textViewDidBeginEditing(_ v: UITextView) { if !parent.focused { DispatchQueue.main.async { self.parent.focused = true } } }
        func textViewDidEndEditing(_ v: UITextView) { if parent.focused { DispatchQueue.main.async { self.parent.focused = false } } }
    }
}

/// `DS.Textarea` around `TaskTextView`: label, field shell, hint.
struct TaskTextArea: View {
    var label: String?
    let placeholder: String
    @Binding var text: String
    @Binding var focused: Bool
    var caret: Binding<Int>?
    var rows = 3
    var hint: String?
    var accessibility: String?
    var returnSubmits = false
    var onSubmit: (() -> Void)?
    var onPasteImages: (([UIImage]) -> Void)?

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let label { Text(label).tkFont(.label).foregroundStyle(TK.textSecondary).padding(.bottom, 8) }
            TaskTextView(text: $text, focused: $focused, caret: caret, minLines: rows, label: accessibility ?? label ?? placeholder,
                         returnSubmits: returnSubmits, onSubmit: onSubmit, onPasteImages: onPasteImages)
                .overlay(alignment: .topLeading) {
                    if text.isEmpty {
                        Text(placeholder).font(Font(TaskTextView.font(16))).foregroundStyle(TK.textPlaceholder)
                            .allowsHitTesting(false).accessibilityHidden(true)
                    }
                }
                .padding(.vertical, 12)
                .modifier(TKFieldBox(focused: focused, radius: 6, padX: 12))
                .onTapGesture { focused = true }
            if let hint { TKFieldMessage(hint) }
        }
    }
}

/// Text while it's being typed after an @: where it starts and what's typed so far.
struct TaskMention: Equatable {
    var start: Int
    var query: String

    /// The @word the caret is in, if any (CommentComposer `sync`).
    static func at(_ text: String, caret: Int) -> TaskMention? {
        let ns = text as NSString
        guard caret <= ns.length else { return nil }
        let before = ns.substring(to: caret)
        guard let m = before.firstMatch(of: /(?:^|[\s(])@([\p{L}\p{N}._\-]{0,24})$/) else { return nil }
        return TaskMention(start: caret - (String(m.1) as NSString).length - 1, query: String(m.1))
    }

    /// People whose name matches: words that start with it first, then those containing it.
    static func matches(_ people: [Doc], _ query: String) -> [Doc] {
        let q = query.lowercased()
        let starts = { (u: Doc) in u.string("name").lowercased().split(separator: " ").contains { $0.hasPrefix(q) } }
        return Array((people.filter(starts) + people.filter { !starts($0) && $0.string("name").lowercased().contains(q) }).prefix(6))
    }

    /// The text with the person's first name in place of what was typed, and the caret after it.
    func inserting(_ person: Doc, into text: String, caret: Int) -> (text: String, caret: Int) {
        let first = person.string("name").split(separator: " ").first.map(String.init) ?? ""
        let ns = text as NSString
        guard start <= caret, caret <= ns.length else { return (text, caret) }
        return (ns.substring(to: start) + "@" + first + " " + ns.substring(from: caret), start + (first as NSString).length + 2)
    }
}
