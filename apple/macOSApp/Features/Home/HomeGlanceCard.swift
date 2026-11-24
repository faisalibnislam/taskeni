import SwiftUI
import TaskeniKit

/// At a glance: how much of your assigned work is done (a gauge that opens My Tasks), and two
/// wells (Overdue, Due in 7 days) that list those tasks. "Catch Me Up" asks Keni AI in the panel.
struct HomeGlanceCard: View {
    let counts: HomeData.Counts?
    let openSet: (HomeTaskSet) -> Void
    @Environment(Router.self) private var router
    @Environment(\.dynamicTypeSize) private var typeSize

    /// The web's maths: open is every dated bucket; the total and done come from the server when
    /// it sends them (newer servers), else from today's done count.
    struct Numbers: Equatable {
        var done = 0, total = 0, open = 0, overdue = 0, soon = 0
        var fraction: Double { total > 0 ? Double(done) / Double(total) : 0 }

        init(_ c: HomeData.Counts?) {
            guard let c else { return }
            open = c.overdue + c.today + c.upcoming + c.later
            total = c.assigned ?? (open + c.doneToday)
            done = c.assignedDone ?? c.doneToday
            overdue = c.overdue
            soon = c.today + c.upcoming
        }
    }

    var body: some View {
        let n = Numbers(counts)
        VStack(alignment: .leading, spacing: 14) {
            HomeCardHeader(String(localized: "At a Glance")) {
                Button {
                    router.assistantQuestion = String(localized: "Catch me up: what changed on my boards since I last looked?")
                    router.showAssistant = true
                    router.showInspector = true
                } label: {
                    Label { Text("Catch Me Up") } icon: { KeniMark(size: 14) }
                }
                .buttonStyle(.bordered)
                .buttonBorderShape(.capsule)
                .controlSize(.small)
                .help("Ask Keni AI what changed on your boards")
                .accessibilityIdentifier("home.catchUp")
            }

            Button {
                router.openMyTasks()
            } label: {
                VStack(spacing: 8) {
                    HomeGauge(fraction: n.fraction, loading: counts == nil) {
                        VStack(spacing: 0) {
                            Text(counts == nil ? "–" : n.fraction.formatted(.percent.precision(.fractionLength(0))))
                                .font(.bigNumber(.largeTitle))
                                .monospacedDigit()
                                .foregroundStyle(Palette.ink)
                                .contentTransition(.numericText(value: n.fraction))
                            Text("\(n.done) of \(n.total) done")
                                .contentTransition(.numericText(value: Double(n.done)))
                                .font(.subheadline)
                                .foregroundStyle(Palette.secondary)
                        }
                        .dynamicTypeSize(...DynamicTypeSize.xxLarge)
                        .minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: 220)
                    HStack(spacing: 16) {
                        Label { Text("\(n.done) done") } icon: { Icon("circle-check", size: 13, relativeTo: .subheadline) }
                        Label { Text("\(n.open) open") } icon: { Icon("circle", size: 13, relativeTo: .subheadline) }
                    }
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondary)
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .help("Open My Tasks")
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Assigned to you")
            .accessibilityValue(Text("\(n.done) of \(n.total) done, \(n.open) open"))
            .accessibilityHint("Opens My Tasks")
            .accessibilityAddTraits(.isButton)
            .accessibilityIdentifier("home.gauge")

            let wells = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(spacing: 8)) : AnyLayout(HStackLayout(spacing: 8))
            wells {
                HomeGlanceWell(title: String(localized: "Overdue"), count: counts == nil ? nil : n.overdue, icon: "triangle-alert",
                               tint: n.overdue > 0 ? Palette.danger : Palette.secondary) {
                    openSet(HomeTaskSet(title: String(localized: "Overdue"), source: .overdue))
                }
                .accessibilityIdentifier("home.glance.overdue")
                HomeGlanceWell(title: String(localized: "Due in 7 Days"), count: counts == nil ? nil : n.soon, icon: "calendar-days", tint: Palette.secondary) {
                    openSet(HomeTaskSet(title: String(localized: "Due in 7 Days"), source: .soon))
                }
                .accessibilityIdentifier("home.glance.soon")
            }
        }
        .homeCard()
        .homeCardID("home.glance")
    }
}

/// A well inside At a glance: a count of tasks that lists them.
private struct HomeGlanceWell: View {
    let title: String
    let count: Int?
    let icon: String
    let tint: Color
    let action: () -> Void
    @State private var hovering = false

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 2) {
                Label { Text(title) } icon: { Icon(icon, size: 13, relativeTo: .subheadline) }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(tint)
                    .lineLimit(1)
                Text(count.map { $0 == 1 ? String(localized: "1 task") : String(localized: "\($0) tasks") } ?? "–")
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(hovering ? Palette.sunken : Palette.raised, in: ConcentricRectangle())
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .onHover { hovering = $0 }
        .accessibilityElement(children: .combine)
        .accessibilityHint("Shows these tasks")
    }
}

/// A 220° arc gauge opening at the bottom: the track, then the done share in ink, with a label in
/// the middle. The first value appears without motion; changes after it move.
struct HomeGauge<Center: View>: View {
    let fraction: Double
    var loading = false
    @ViewBuilder var center: Center
    @State private var settled = false

    var body: some View {
        let shown = loading ? 0 : min(max(fraction, 0), 1)
        ZStack {
            HomeArc(fraction: 1).stroke(Palette.track, style: StrokeStyle(lineWidth: 12, lineCap: .round))
            HomeArc(fraction: shown).stroke(Palette.accent, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                .opacity(shown > 0 ? 1 : 0)
            center.offset(y: 8)
        }
        .aspectRatio(1.45, contentMode: .fit)
        // Reduce Motion: a short ease instead of the sweep (Motion).
        .motion(settled ? Motion.move : nil, value: shown)
        .task {
            try? await Task.sleep(for: .milliseconds(600))
            settled = true
        }
        .redacted(reason: loading ? .placeholder : [])
    }
}

private struct HomeArc: Shape {
    var fraction: Double
    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let radius = max(1, min((rect.width - 12) / 2, (rect.height - 12) / 1.342))
        let center = CGPoint(x: rect.midX, y: rect.minY + 6 + radius)
        var p = Path()
        p.addArc(center: center, radius: radius, startAngle: .degrees(160), endAngle: .degrees(160 + 220 * fraction), clockwise: false)
        return p
    }
}
