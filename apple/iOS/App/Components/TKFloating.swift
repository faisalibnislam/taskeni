import SwiftUI

/// The web's floating panels (src/ds/overlays/Floating.jsx, Popover.jsx, InfoTip.jsx): a flat card next to
/// its control, over everything else. It opens below the control, or above when there's more room there,
/// and stays 8 from the edges, clear of the safe areas and the keyboard.
extension View {
    /// `DS.Popover`: 12 padding, radius 6. `align`: which edge of the control the panel lines up with.
    func tkPopover<C: View>(isPresented: Binding<Bool>, width: CGFloat? = 260, align: HorizontalAlignment = .leading, padding: CGFloat = 12,
                            @ViewBuilder content: @escaping () -> C) -> some View {
        modifier(TKFloating(isPresented: isPresented, spec: .init(width: width, align: align)) { content().padding(padding) })
    }

    /// `DS.InfoTip`: a short explanation on a dark card, centred under its control. A tap closes it.
    func tkTip(isPresented: Binding<Bool>, _ text: String) -> some View {
        modifier(TKFloating(isPresented: isPresented, spec: .init(width: nil, align: .center, gap: 8, tip: true)) {
            Text(text).tkFont(.meta).foregroundStyle(TK.textInverse).fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, 12).padding(.vertical, 8)
        })
    }
}

/// Where a floating panel goes. Everything is in the window's coordinates.
struct TKFloatingSpec {
    var width: CGFloat?
    var align: HorizontalAlignment = .leading
    var gap: CGFloat = 6
    var tip = false

    static let margin: CGFloat = 8
    static let tipWidth: CGFloat = 260

    /// `natural`: the size the content wants. `bounds`: the window without its safe areas and keyboard.
    func place(anchor: CGRect, natural: CGSize, in bounds: CGRect) -> CGRect {
        let m = Self.margin
        let below = bounds.maxY - anchor.maxY - gap - m, above = anchor.minY - bounds.minY - gap - m
        let up = natural.height > below && above > below
        let h = min(natural.height, max(80, up ? above : below)), w = min(natural.width, bounds.width - 2 * m)
        let x: CGFloat = switch align {
        case .trailing: anchor.maxX - w
        case .center: anchor.midX - w / 2
        default: anchor.minX
        }
        return CGRect(x: max(bounds.minX + m, min(x, bounds.maxX - m - w)).rounded(), y: (up ? anchor.minY - gap - h : anchor.maxY + gap).rounded(), width: w, height: h)
    }
}

/// Shows the panel in a clear cover over the whole window, so no sheet or scroll area can clip it.
private struct TKFloating<Panel: View>: ViewModifier {
    @Binding var isPresented: Bool
    let spec: TKFloatingSpec
    @ViewBuilder let panel: () -> Panel
    @State private var anchor = CGRect.zero
    @State private var shown = false
    @Environment(\.colorScheme) private var scheme

    func body(content: Content) -> some View {
        content
            .onGeometryChange(for: CGRect.self) { $0.frame(in: .global) } action: { anchor = $0 }
            .onChange(of: isPresented, initial: true) { _, now in
                // The cover itself comes and goes at once; the card fades in.
                var t = Transaction()
                t.disablesAnimations = true
                withTransaction(t) { shown = now }
            }
            .onChange(of: shown) { _, now in if !now && isPresented { isPresented = false } }
            .fullScreenCover(isPresented: $shown) {
                TKFloatingCard(anchor: anchor, spec: spec, close: { isPresented = false }, panel: panel)
                    .presentationBackground(.clear)
                    // A cover keeps the theme it opened with: follow the page, when the theme is changed from this very panel.
                    .environment(\.colorScheme, scheme)
                    .preferredColorScheme(scheme)
            }
    }
}

private struct TKFloatingCard<Panel: View>: View {
    let anchor: CGRect
    let spec: TKFloatingSpec
    let close: () -> Void
    @ViewBuilder let panel: () -> Panel
    @State private var natural = CGSize.zero
    @State private var visible = false

    var body: some View {
        GeometryReader { geo in
            let bounds = geo.frame(in: .global)
            let box = spec.place(anchor: anchor, natural: natural, in: bounds)
            let radius: CGFloat = spec.tip ? 5 : 6
            ZStack(alignment: .topLeading) {
                Color.clear.contentShape(.rect).ignoresSafeArea().onTapGesture(perform: close)
                    .accessibilityElement().accessibilityLabel(Text("Close")).accessibilityAddTraits(.isButton)
                    .accessibilityAction(.default, close)
                ScrollView {
                    panel()
                        .frame(width: spec.width.map { min($0, bounds.width - 2 * TKFloatingSpec.margin) })
                        .frame(maxWidth: spec.width == nil ? TKFloatingSpec.tipWidth : nil)
                        .fixedSize(horizontal: false, vertical: true)
                        .onGeometryChange(for: CGSize.self) { $0.size } action: { natural = $0 }
                }
                .scrollBounceBehavior(.basedOnSize)
                .frame(width: natural == .zero ? TKFloatingSpec.tipWidth : box.width, height: natural == .zero ? 80 : box.height)
                .background(spec.tip ? TK.surfaceInverse : TK.surfaceDefault)
                .clipShape(.rect(cornerRadius: radius))
                .overlay(RoundedRectangle(cornerRadius: radius).strokeBorder(spec.tip ? .clear : TK.borderSubtle, lineWidth: 1).allowsHitTesting(false))
                .tkShadow(.popover)
                .onTapGesture { if spec.tip { close() } }
                .accessibilityElement(children: .contain).accessibilityAddTraits(.isModal)
                .accessibilityAction(.escape, close)
                .offset(x: box.minX - bounds.minX, y: box.minY - bounds.minY)
                .opacity(visible && natural != .zero ? 1 : 0)
            }
        }
        .onAppear { withAnimation(TKMotion.fast) { visible = true } }
    }
}
