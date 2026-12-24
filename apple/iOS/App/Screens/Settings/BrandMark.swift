import SwiftUI
import TaskeniKit

/// The coloured marks of the integrations and agents (features/settings/BrandIcon.jsx): GitHub, Claude and
/// Cursor from Simple Icons (CC0 1.0), Slack's four-colour mark, and icons for Taskeni's own features.
struct BrandMark: View {
    enum Kind: String, CaseIterable { case github, claude, claudeCode, cursor, chatgpt, slack, agents, rest, webhooks, calendar }

    let kind: Kind
    var size: CGFloat = 32
    init(_ kind: Kind, size: CGFloat = 32) { self.kind = kind; self.size = size }

    var body: some View {
        let glyph = (size * 0.56).rounded()
        let shape = RoundedRectangle(cornerRadius: (size * 0.26).rounded())
        Group {
            switch kind {
            case .github, .claude, .claudeCode, .cursor, .slack: BrandArt(kind: kind).frame(width: glyph, height: glyph)
            case .chatgpt: TKIcon("message-square", size: glyph)
            case .agents: TKIcon("zap", size: glyph)
            case .webhooks: TKIcon("link", size: glyph)
            case .calendar: TKIcon("calendar", size: glyph)
            case .rest: Text(verbatim: "{ }").font(.system(size: (size * 0.46).rounded(), weight: .semibold, design: .monospaced)).tracking(-0.6)
            }
        }
        .foregroundStyle(kind == .claudeCode ? Color(hex: 0xD97757) : .white)
        .frame(width: size, height: size)
        .background(tile, in: shape)
        .overlay(shape.strokeBorder(kind == .slack ? Color.black.opacity(0.1) : .white.opacity(0.08), lineWidth: 1))
        .accessibilityHidden(true)
    }

    private var tile: Color {
        switch kind {
        case .github: Color(hex: 0x181717)
        case .claude: Color(hex: 0xD97757)
        case .claudeCode: Color(hex: 0x1F1E1D)
        case .cursor: Color(hex: 0x000000)
        case .chatgpt: Color(hex: 0x10A37F)
        case .slack: Color(hex: 0xFFFFFF)
        case .agents: Color(hex: 0x6D5BD0)
        case .rest: Color(hex: 0x2563EB)
        case .webhooks: Color(hex: 0xE8590C)
        case .calendar: Color(hex: 0x0F9D58)
        }
    }
}

/// Filled logo artwork, drawn in the current colour (Slack keeps its own).
private struct BrandArt: View {
    let kind: BrandMark.Kind

    var body: some View {
        Canvas { context, size in
            guard let art = Self.art[kind] else { return }
            context.scaleBy(x: size.width / 24, y: size.height / 24)
            for e in art.elements {
                let shading: GraphicsContext.Shading = if case .color(let r, let g, let b, _) = e.fill { .color(Color(.sRGB, red: r, green: g, blue: b)) } else { .foreground }
                context.fill(Path(e.path), with: shading)
            }
        }
    }

    private static let art: [BrandMark.Kind: SVGIcon] = {
        let one = { (d: String) in try? SVGIcon(markup: "<path fill=\"currentColor\" stroke=\"none\" d=\"\(d)\" />") }
        var out: [BrandMark.Kind: SVGIcon] = [:]
        out[.github] = one(github)
        out[.claude] = one(claude)
        out[.claudeCode] = out[.claude]
        out[.cursor] = one(cursor)
        // Slack's artwork is on a 122.8 grid.
        out[.slack] = try? SVGIcon(markup: "<g transform=\"scale(0.19544)\">" + slack.map { "<path fill=\"\($0.0)\" stroke=\"none\" d=\"\($0.1)\" />" }.joined() + "</g>")
        return out
    }()

    private static let github = "M12 .297c-6.63 0-12 5.373-12 12 0 5.303 3.438 9.8 8.205 11.385.6.113.82-.258.82-.577 0-.285-.01-1.04-.015-2.04-3.338.724-4.042-1.61-4.042-1.61C4.422 18.07 3.633 17.7 3.633 17.7c-1.087-.744.084-.729.084-.729 1.205.084 1.838 1.236 1.838 1.236 1.07 1.835 2.809 1.305 3.495.998.108-.776.417-1.305.76-1.605-2.665-.3-5.466-1.332-5.466-5.93 0-1.31.465-2.38 1.235-3.22-.135-.303-.54-1.523.105-3.176 0 0 1.005-.322 3.3 1.23.96-.267 1.98-.399 3-.405 1.02.006 2.04.138 3 .405 2.28-1.552 3.285-1.23 3.285-1.23.645 1.653.24 2.873.12 3.176.765.84 1.23 1.91 1.23 3.22 0 4.61-2.805 5.625-5.475 5.92.42.36.81 1.096.81 2.22 0 1.606-.015 2.896-.015 3.286 0 .315.21.69.825.57C20.565 22.092 24 17.592 24 12.297c0-6.627-5.373-12-12-12"
    private static let claude = "m4.7144 15.9555 4.7174-2.6471.079-.2307-.079-.1275h-.2307l-.7893-.0486-2.6956-.0729-2.3375-.0971-2.2646-.1214-.5707-.1215-.5343-.7042.0546-.3522.4797-.3218.686.0608 1.5179.1032 2.2767.1578 1.6514.0972 2.4468.255h.3886l.0546-.1579-.1336-.0971-.1032-.0972L6.973 9.8356l-2.55-1.6879-1.3356-.9714-.7225-.4918-.3643-.4614-.1578-1.0078.6557-.7225.8803.0607.2246.0607.8925.686 1.9064 1.4754 2.4893 1.8336.3643.3035.1457-.1032.0182-.0728-.164-.2733-1.3539-2.4467-1.445-2.4893-.6435-1.032-.17-.6194c-.0607-.255-.1032-.4674-.1032-.7285L6.287.1335 6.6997 0l.9957.1336.419.3642.6192 1.4147 1.0018 2.2282 1.5543 3.0296.4553.8985.2429.8318.091.255h.1579v-.1457l.1275-1.706.2368-2.0947.2307-2.6957.0789-.7589.3764-.9107.7468-.4918.5828.2793.4797.686-.0668.4433-.2853 1.8517-.5586 2.9021-.3643 1.9429h.2125l.2429-.2429.9835-1.3053 1.6514-2.0643.7286-.8196.85-.9046.5464-.4311h1.0321l.759 1.1293-.34 1.1657-1.0625 1.3478-.8804 1.1414-1.2628 1.7-.7893 1.36.0729.1093.1882-.0183 2.8535-.607 1.5421-.2794 1.8396-.3157.8318.3886.091.3946-.3278.8075-1.967.4857-2.3072.4614-3.4364.8136-.0425.0304.0486.0607 1.5482.1457.6618.0364h1.621l3.0175.2247.7892.522.4736.6376-.079.4857-1.2142.6193-1.6393-.3886-3.825-.9107-1.3113-.3279h-.1822v.1093l1.0929 1.0686 2.0035 1.8092 2.5075 2.3314.1275.5768-.3218.4554-.34-.0486-2.2039-1.6575-.85-.7468-1.9246-1.621h-.1275v.17l.4432.6496 2.3436 3.5214.1214 1.0807-.17.3521-.6071.2125-.6679-.1214-1.3721-1.9246L14.38 17.959l-1.1414-1.9428-.1397.079-.674 7.2552-.3156.3703-.7286.2793-.6071-.4614-.3218-.7468.3218-1.4753.3886-1.9246.3157-1.53.2853-1.9004.17-.6314-.0121-.0425-.1397.0182-1.4328 1.9672-2.1796 2.9446-1.7243 1.8456-.4128.164-.7164-.3704.0667-.6618.4008-.5889 2.386-3.0357 1.4389-1.882.929-1.0868-.0062-.1579h-.0546l-6.3385 4.1164-1.1293.1457-.4857-.4554.0608-.7467.2307-.2429 1.9064-1.3114Z"
    private static let cursor = "M11.503.131 1.891 5.678a.84.84 0 0 0-.42.726v11.188c0 .3.162.575.42.724l9.609 5.55a1 1 0 0 0 .998 0l9.61-5.55a.84.84 0 0 0 .42-.724V6.404a.84.84 0 0 0-.42-.726L12.497.131a1.01 1.01 0 0 0-.996 0M2.657 6.338h18.55c.263 0 .43.287.297.515L12.23 22.918c-.062.107-.229.064-.229-.06V12.335a.59.59 0 0 0-.295-.51l-9.11-5.257c-.109-.063-.064-.23.061-.23"
    private static let slack: [(String, String)] = [
        ("#E01E5A", "M25.8 77.6c0 7.1-5.8 12.9-12.9 12.9S0 84.7 0 77.6s5.8-12.9 12.9-12.9h12.9v12.9zm6.5 0c0-7.1 5.8-12.9 12.9-12.9s12.9 5.8 12.9 12.9v32.3c0 7.1-5.8 12.9-12.9 12.9s-12.9-5.8-12.9-12.9V77.6z"),
        ("#36C5F0", "M45.2 25.8c-7.1 0-12.9-5.8-12.9-12.9S38.1 0 45.2 0s12.9 5.8 12.9 12.9v12.9H45.2zm0 6.5c7.1 0 12.9 5.8 12.9 12.9s-5.8 12.9-12.9 12.9H12.9C5.8 58.1 0 52.3 0 45.2s5.8-12.9 12.9-12.9h32.3z"),
        ("#2EB67D", "M97 45.2c0-7.1 5.8-12.9 12.9-12.9s12.9 5.8 12.9 12.9-5.8 12.9-12.9 12.9H97V45.2zm-6.5 0c0 7.1-5.8 12.9-12.9 12.9s-12.9-5.8-12.9-12.9V12.9C64.7 5.8 70.5 0 77.6 0s12.9 5.8 12.9 12.9v32.3z"),
        ("#ECB22E", "M77.6 97c7.1 0 12.9 5.8 12.9 12.9s-5.8 12.9-12.9 12.9-12.9-5.8-12.9-12.9V97h12.9zm0-6.5c-7.1 0-12.9-5.8-12.9-12.9s5.8-12.9 12.9-12.9h32.3c7.1 0 12.9 5.8 12.9 12.9s-5.8 12.9-12.9 12.9H77.6z"),
    ]
}
