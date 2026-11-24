import SwiftUI

/// A borderless icon-only button with a hit area of at least 22 × 22 pt, however small its glyph
/// (HIG, accessibility.md: controls need room to click). It dims while pressed and when disabled
/// and keeps the caller's foreground style. Use `.buttonStyle(.icon)`; give the button a `.help`
/// tooltip and an accessibility label.
struct IconButtonStyle: ButtonStyle {
    static let minimumSide: CGFloat = 22

    func makeBody(configuration: Configuration) -> some View {
        IconButtonBody(configuration: configuration)
    }

    private struct IconButtonBody: View {
        let configuration: Configuration
        @Environment(\.isEnabled) private var isEnabled

        var body: some View {
            configuration.label
                .frame(minWidth: IconButtonStyle.minimumSide, minHeight: IconButtonStyle.minimumSide)
                .contentShape(Rectangle())
                .opacity(isEnabled ? (configuration.isPressed ? 0.55 : 1) : 0.35)
        }
    }
}

extension ButtonStyle where Self == IconButtonStyle {
    /// A borderless icon button with at least a 22 × 22 pt hit area.
    static var icon: IconButtonStyle { IconButtonStyle() }
}

extension View {
    /// Pads a small icon to the 22 × 22 pt minimum hit area, for labels of controls that can't
    /// take `IconButtonStyle` (a `Menu` with `.menuStyle(.button)`).
    func iconHitArea() -> some View {
        frame(minWidth: IconButtonStyle.minimumSide, minHeight: IconButtonStyle.minimumSide)
            .contentShape(Rectangle())
    }
}
