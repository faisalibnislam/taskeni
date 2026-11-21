import SwiftUI
import UIKit

// The web's display pieces (src/ds/feedback, metadata, people): spinner, skeleton, empty state,
// tags, due-date badge, section titles.

/// DS.Spinner: the Lucide loader-circle, turning once every 400ms.
struct TKSpinner: View {
    var size: CGFloat = 16
    @State private var turning = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        // The endless turn is scoped to the rotation: started from `withAnimation` in `onAppear`, it
        // also swept along whatever else moved in that moment (a sheet settling), forever.
        TKIcon("loader-circle", size: size, weight: 1.75)
            .animation(reduce ? nil : .linear(duration: 0.4).repeatForever(autoreverses: false)) {
                $0.rotationEffect(.degrees(turning ? 360 : 0))
            }
            .onAppear { if !reduce { turning = true } }
            // Reduce Motion turned on mid-spin stops it (unanimated, so the endless turn ends), and
            // turned off starts it.
            .onChange(of: reduce) { _, still in turning = !still }
            .accessibilityLabel("Loading")
    }
}

/// DS.Skeleton: a muted block that pulses.
struct TKSkeleton: View {
    var width: CGFloat? = nil
    var height: CGFloat = 12
    var radius: CGFloat = TK.R.xs
    @State private var dim = false
    @Environment(\.accessibilityReduceMotion) private var reduce

    var body: some View {
        RoundedRectangle(cornerRadius: radius, style: .continuous)
            .fill(TK.muted)
            .frame(width: width, height: height)
            // Scoped to the opacity, as in TKSpinner.
            .animation(reduce ? nil : .easeInOut(duration: 0.8).repeatForever()) { $0.opacity(dim ? 0.55 : 1) }
            .onAppear { if !reduce { dim = true } }
            .onChange(of: reduce) { _, still in dim = !still }
            .accessibilityHidden(true)
    }
}

/// DS.EmptyState: a thin glyph in a muted tile, a light heading, a line, an optional action.
struct TKEmptyState: View {
    var icon = "inbox"
    let title: String
    var message: String? = nil
    var actionTitle: String? = nil
    var action: (() -> Void)? = nil

    var body: some View {
        VStack(spacing: 4) {
            TKIcon(icon, size: 22, weight: 1.25)
                .foregroundStyle(TK.sage500)
                .frame(width: 48, height: 48)
                .background(TK.muted, in: RoundedRectangle(cornerRadius: TK.R.xxl, style: .continuous))
                .padding(.bottom, 12)
            Text(title).font(TK.Font.h4).foregroundStyle(TK.ink).multilineTextAlignment(.center)
            if let message {
                Text(message).font(TK.Font.bodySm).foregroundStyle(TK.ink2).multilineTextAlignment(.center).frame(maxWidth: 320)
            }
            if let actionTitle, let action {
                TKButton(actionTitle, variant: .primary, action: action).padding(.top, 16)
            }
        }
        .padding(.vertical, 36)
        .padding(.horizontal, 20)
        .frame(maxWidth: .infinity)
        .accessibilityElement(children: .combine)
    }
}

/// A panel's title ("People", "Standup"): the headline style, sentence case.
struct TKSectionTitle: View {
    let text: String
    var body: some View {
        Text(text)
            .font(TK.Font.headline)
            .foregroundStyle(TK.ink)
            .accessibilityAddTraits(.isHeader)
    }
}

/// A card's head: title, a note under it, and controls on the right (wrapping under on narrow screens).
struct TKCardHead<Trailing: View>: View {
    let title: String
    var note: String? = nil
    /// A longer explanation behind an ⓘ beside the title (the web's DS.InfoTip).
    var info: String? = nil
    @ViewBuilder var trailing: () -> Trailing
    @Environment(\.horizontalSizeClass) private var hSize

    var body: some View {
        Group {
            // iPhone: controls get their own full-width row under the title.
            if hSize == .compact {
                VStack(alignment: .leading, spacing: 12) { text; trailing() }
            } else {
                ViewThatFits(in: .horizontal) {
                    HStack(alignment: .top, spacing: 12) { text; Spacer(minLength: 8); trailing() }
                    VStack(alignment: .leading, spacing: 12) { text; trailing() }
                }
            }
        }
        .padding(.bottom, 12)
    }

    private var text: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                TKSectionTitle(text: title)
                if let info { TKInfoTip(text: info) }
            }
            if let note { Text(note).font(TK.Font.meta).foregroundStyle(TK.ink3).fixedSize(horizontal: false, vertical: true) }
        }
    }
}

extension TKCardHead where Trailing == EmptyView {
    init(title: String, note: String? = nil, info: String? = nil) { self.init(title: title, note: note, info: info) { EmptyView() } }
}

/// A quiet ⓘ that shows a short explanation in a dark rounded card when tapped (the web's DS.InfoTip).
/// The card is presented over the whole window (so no card, list or sheet clips it) and placed
/// from the ⓘ's own view when it opens: under it, or above it when there's no room, kept 16pt
/// inside the edges. A tap anywhere (or VoiceOver's escape) closes it.
struct TKInfoTip: View {
    let text: String
    @State private var shown = false

    var body: some View {
        Button {
            shown.toggle()
        } label: {
            TKIcon("info", size: 14)
                .foregroundStyle(TK.ink3)
                .frame(width: 44, height: 44)
                .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .frame(width: 18, height: 18)
        .background { TKTipAnchor(text: text, isPresented: $shown) }
        .accessibilityLabel("More info")
        .accessibilityHint(text)
    }
}

/// The tooltip card (DS.InfoTip's): inverse fill, the web's tooltip corner, popover shadow.
private struct TKTipCard: View {
    let text: String
    let width: CGFloat

    var body: some View {
        Text(text)
            .font(TK.Font.bodySm)
            .foregroundStyle(TK.page)
            .fixedSize(horizontal: false, vertical: true)
            .frame(width: max(0, width - 32), alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
            .tkShadow(.popover, fill: TK.inverse, radius: TK.R.tooltip)
            .accessibilityAddTraits(.isStaticText)
    }
}

/// An empty view behind the ⓘ: the tip is placed from it, in its own window's coordinates, only
/// while the tip is open (nothing follows the ⓘ as the page scrolls).
private struct TKTipAnchor: UIViewRepresentable {
    let text: String
    @Binding var isPresented: Bool

    final class Coordinator {
        weak var tip: TKTipController?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> UIView {
        let view = UIView()
        view.isUserInteractionEnabled = false
        view.isAccessibilityElement = false
        return view
    }

    func updateUIView(_ view: UIView, context: Context) {
        let coordinator = context.coordinator
        if isPresented, coordinator.tip == nil {
            guard var host = sequence(first: view as UIResponder, next: { $0.next }).first(where: { $0 is UIViewController }) as? UIViewController
            else { return }
            while let shown = host.presentedViewController, !shown.isBeingDismissed { host = shown }
            let binding = $isPresented
            let tip = TKTipController(text: text, anchor: view) { binding.wrappedValue = false }
            coordinator.tip = tip
            // Not during the view update, and only if the tip is still wanted by then (closed in the
            // meantime, it would otherwise flash up, or stay up with nothing left to close it).
            Task { @MainActor in
                guard coordinator.tip === tip, !tip.isClosing else { return }
                host.present(tip, animated: false)
            }
        } else if !isPresented, let tip = coordinator.tip {
            coordinator.tip = nil
            tip.close()
        }
    }

    static func dismantleUIView(_ view: UIView, coordinator: Coordinator) {
        coordinator.tip?.close()
    }
}

/// Presents the card over the window, without the system's chrome (a popover would add its own
/// corners, shadow and arrow). It opens out of the ⓘ (a fade and a small scale toward it, on a
/// critically damped spring) and fades away from wherever it is when closed, so closing it mid-open
/// doesn't jump. With Reduce Motion it only fades.
private final class TKTipController: UIViewController {
    private let text: String
    private weak var anchor: UIView?
    private let onClose: () -> Void
    private var host: UIHostingController<TKTipCard>?
    private var closing = false
    var isClosing: Bool { closing }

    init(text: String, anchor: UIView, onClose: @escaping () -> Void) {
        self.text = text
        self.anchor = anchor
        self.onClose = onClose
        super.init(nibName: nil, bundle: nil)
        modalPresentationStyle = .overFullScreen
    }

    @available(*, unavailable) required init?(coder: NSCoder) { fatalError() }

    override func viewDidLoad() {
        super.viewDidLoad()
        view.backgroundColor = .clear
        view.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(tapped)))
    }

    override func viewDidLayoutSubviews() {
        super.viewDidLayoutSubviews()
        let bounds = view.bounds
        let width = min(280, bounds.width - 32)
        let host = self.host ?? makeHost(width: width)
        host.rootView = TKTipCard(text: text, width: width)
        let size = host.sizeThatFits(in: CGSize(width: width, height: .greatestFiniteMagnitude))
        let anchorRect = anchor.map { $0.convert($0.bounds, to: view) } ?? CGRect(x: bounds.midX, y: bounds.midY, width: 0, height: 0)
        let x = min(max(anchorRect.midX - size.width / 2, 16), bounds.maxX - 16 - size.width)
        let below = anchorRect.maxY + 8
        let y = below + size.height > bounds.maxY - 16 ? anchorRect.minY - 8 - size.height : below
        // Bounds and centre rather than the frame, which is undefined while a transform runs.
        host.view.bounds = CGRect(origin: .zero, size: size)
        host.view.center = CGPoint(x: x + size.width / 2, y: y + size.height / 2)
        // The point the card grows from: the ⓘ, relative to the card's centre.
        origin = CGPoint(x: min(max(anchorRect.midX, x), x + size.width) - host.view.center.x,
                         y: (y > anchorRect.midY ? y : y + size.height) - host.view.center.y)
    }

    /// Where the card grows from, relative to its centre (set in layout).
    private var origin = CGPoint.zero

    /// The card shrunk to `scale` about `origin` (the ⓘ's side).
    private func shrunk(_ scale: CGFloat) -> CGAffineTransform {
        CGAffineTransform(translationX: origin.x * (1 - scale), y: origin.y * (1 - scale)).scaledBy(x: scale, y: scale)
    }

    private func makeHost(width: CGFloat) -> UIHostingController<TKTipCard> {
        let host = UIHostingController(rootView: TKTipCard(text: text, width: width))
        host.view.backgroundColor = .clear
        host.view.alpha = 0
        host.view.accessibilityViewIsModal = true
        addChild(host)
        view.addSubview(host.view)
        host.didMove(toParent: self)
        self.host = host
        return host
    }

    override func viewDidAppear(_ animated: Bool) {
        super.viewDidAppear(animated)
        // Closed before it finished appearing (the ⓘ went away).
        if closing { presentingViewController?.dismiss(animated: false); return }
        guard let card = host?.view else { return }
        let still = UIAccessibility.isReduceMotionEnabled
        if !still { card.transform = shrunk(0.94) }
        // TK.Motion.spring's feel (0.32, no bounce); the fade alone with Reduce Motion.
        UIView.animate(springDuration: still ? 0.14 : 0.32, bounce: 0, options: [.allowUserInteraction, .beginFromCurrentState]) {
            card.alpha = 1
            card.transform = .identity
        }
        UIAccessibility.post(notification: .screenChanged, argument: card)
    }

    @objc private func tapped() { close() }

    override func accessibilityPerformEscape() -> Bool {
        close()
        return true
    }

    /// Fades out, dismisses, and tells the ⓘ. Safe to call more than once.
    func close() {
        guard !closing else { return }
        closing = true
        onClose()
        // From wherever the opening got to (TK.Motion.fadeOut's length), with a slight shrink back
        // toward the ⓘ unless Reduce Motion is on.
        let still = UIAccessibility.isReduceMotionEnabled
        UIView.animate(withDuration: 0.14, delay: 0, options: [.curveEaseOut, .beginFromCurrentState]) {
            self.host?.view.alpha = 0
            if !still { self.host?.view.transform = self.shrunk(0.97) }
        } completion: { _ in
            self.presentingViewController?.dismiss(animated: false)
        }
    }
}

extension View {
    /// No longer needed: an info tip presents its own card. Kept so existing call sites build.
    func tkTipLayer() -> some View { self }
}

/// DS.Tag: a small tinted chip.
struct TKTag: View {
    let text: String
    var fill: Color = TK.muted
    var ink: Color = TK.ink
    var icon: String? = nil

    var body: some View {
        HStack(spacing: 4) {
            if let icon { TKIcon(icon, size: 12) }
            Text(text).lineLimit(1)
        }
        .font(TK.Font.labelSm)
        .environment(\.tkIconWeight, 1.75)
        .foregroundStyle(ink)
        .padding(.horizontal, 8)
        .frame(minHeight: 20)
        .background(fill, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
    }
}

/// DS.DueDateBadge: overdue (danger), today (accent), soon (amber), later and done (quiet).
struct TKDueBadge: View {
    let due: String
    let today: String
    var done = false
    var small = true

    var body: some View {
        let d = DueText.days(from: today, to: due) ?? 0
        let (status, label): (String, String) = {
            if done { return ("done", AClock.short(due)) }
            if d < 0 { return ("overdue", -d == 1 ? "1 day late" : "\(-d) days late") }
            if d == 0 { return ("today", "Today") }
            if d == 1 { return ("soon", "Tomorrow") }
            if d <= 7 { return ("soon", "In \(d) days") }
            return ("later", AClock.short(due))
        }()
        let (bg, fg): (Color, Color) = {
            switch status {
            case "overdue": return (TK.dangerSubtle, TK.danger)
            case "today": return (TK.accentSubtle, TK.ink)
            case "soon": return (TK.warningSubtle, TK.warning)
            case "done": return (TK.successSubtle, TK.success)
            default: return (.clear, TK.ink3)
            }
        }()
        HStack(spacing: 4) {
            TKIcon(status == "done" ? "circle-check" : "calendar", size: small ? 12 : 13)
            Text(label).lineLimit(1)
        }
        .font(small ? TK.Font.caption : TK.Font.label)
        .environment(\.tkIconWeight, 1.75)
        .foregroundStyle(fg)
        .padding(.horizontal, status == "later" ? 0 : 7)
        .frame(minHeight: small ? 18 : 22)
        .background(bg, in: RoundedRectangle(cornerRadius: TK.R.md, style: .continuous))
        .fixedSize()
        .accessibilityLabel("Due \(label)")
    }
}

/// A thin horizontal bar (By board, time vs estimate): track in the page colour, fill in `color`.
struct TKBar: View {
    let fraction: Double
    var color: Color = TK.data[1]
    var marker: Double? = nil

    var body: some View {
        GeometryReader { g in
            ZStack(alignment: .leading) {
                Capsule().fill(TK.page)
                Capsule().fill(color).frame(width: max(0, min(1, fraction)) * g.size.width)
                if let marker {
                    RoundedRectangle(cornerRadius: 1).fill(TK.ink).frame(width: 2, height: 14).offset(x: marker * g.size.width - 1)
                }
            }
        }
        .frame(height: 8)
        .accessibilityHidden(true)
    }
}
