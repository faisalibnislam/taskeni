import SwiftUI

/// The web's `DS.Input` (src/ds/forms/Input.jsx): a label (type-label, text-secondary, 8 below),
/// the field shell (md 36 / lg 44 tall, 1 px border, radius 5/6, shadow-xs, focus ring) and an
/// optional hint or error under it.
struct TKInput: View {
    enum Size { case md, lg }
    enum Kind { case text, email, password, code, codeOrBackup, name }

    let label: String?
    let placeholder: String
    @Binding var text: String
    var kind: Kind = .text
    var size: Size = .lg
    var hint: String?
    var error: String?
    var icon: String?
    var onSubmit: (() -> Void)?
    /// A password being chosen (sign-up, reset): Passwords suggests a strong one.
    var isNewPassword = false

    @FocusState private var focused: Bool
    @Environment(\.isEnabled) private var isEnabled

    init(_ label: String?, placeholder: String, text: Binding<String>, kind: Kind = .text, size: Size = .lg,
         hint: String? = nil, error: String? = nil, icon: String? = nil, onSubmit: (() -> Void)? = nil, isNewPassword: Bool = false) {
        self.label = label
        self.placeholder = placeholder
        _text = text
        self.kind = kind
        self.size = size
        self.hint = hint
        self.error = error
        self.icon = icon
        self.onSubmit = onSubmit
        self.isNewPassword = isNewPassword
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 0) {
            if let label {
                Text(label)
                    .tkFont(.label)
                    .foregroundStyle(TK.textSecondary)
                    .padding(.bottom, 8)
            }
            HStack(spacing: 8) {
                if let icon { TKIcon(icon, size: size == .lg ? 18 : 16).foregroundStyle(TK.textTertiary) }
                field
                    .focused($focused)
                    .onSubmit { onSubmit?() }
                    .tkFont(.control(16, .regular)) // 16 on touch screens, like the web's coarse-pointer rule
                    .foregroundStyle(isEnabled ? TK.textPrimary : TK.textDisabled)
                    .tint(TK.textPrimary)
            }
            .padding(.horizontal, size == .lg ? 14 : 12)
            .frame(minHeight: 44)
            .background(isEnabled ? TK.surfaceDefault : TK.surfaceMuted, in: .rect(cornerRadius: radius))
            .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(borderColor, lineWidth: 1))
            .overlay(RoundedRectangle(cornerRadius: radius + 3).stroke(focused ? (error == nil ? TK.focusRing : TK.borderDanger.opacity(0.45)) : .clear, lineWidth: 3).padding(-2.5))
            .tkShadow(.xs)
            .contentShape(.rect)
            .onTapGesture { focused = true }
            if let message = error ?? hint {
                Text(message)
                    .tkFont(.meta)
                    .foregroundStyle(error == nil ? TK.textTertiary : TK.textDanger)
                    .padding(.top, 6)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .accessibilityElement(children: .contain)
    }

    private var radius: CGFloat { size == .lg ? 6 : 5 }
    private var borderColor: Color { error != nil ? TK.borderDanger : focused ? TK.accent : TK.borderDefault }

    @ViewBuilder private var field: some View {
        let prompt = Text(placeholder).foregroundStyle(TK.textPlaceholder)
        switch kind {
        case .password:
            SecureField(label ?? placeholder, text: $text, prompt: prompt)
                .textContentType(isNewPassword ? .newPassword : .password)
        case .email:
            TextField(label ?? placeholder, text: $text, prompt: prompt)
                .keyboardType(.emailAddress)
                .textContentType(.username)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        case .code:
            TextField(label ?? placeholder, text: $text, prompt: prompt)
                .keyboardType(.numberPad)
                .textContentType(.oneTimeCode)
        case .codeOrBackup:
            TextField(label ?? placeholder, text: $text, prompt: prompt)
                .keyboardType(.asciiCapable)
                .textContentType(.oneTimeCode)
                .textInputAutocapitalization(.never)
                .autocorrectionDisabled()
        case .name:
            TextField(label ?? placeholder, text: $text, prompt: prompt)
                .textContentType(.name)
                .textInputAutocapitalization(.words)
        case .text:
            TextField(label ?? placeholder, text: $text, prompt: prompt)
        }
    }
}
