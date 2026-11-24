import SwiftUI
import TaskeniKit

/// At a glance: how much of your assigned work is done (a gauge), what's done and open, and two
/// wells (Overdue, Due in 7 days) that open those tasks. "Catch Me Up" asks Keni AI.
struct HomeGlanceCard: View {
    let counts: HomeData.Counts?
    let openSet: (HomeTaskSet) -> Void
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
        VStack(alignment: .leading, spacing: 16) {
            CardHeader(String(localized: "At a Glance")) {
                KeniActionButton("Catch Me Up") {
                    let router = AppState.shared.router
                    router.assistantQuestion = String(localized: "Catch me up: what changed on my boards since I last looked?")
                    router.showAssistant = true
                }
                .accessibilityIdentifier("home.catchUp")
            }

            Button {
                AppState.shared.router.openMyTasks()
            } label: {
                VStack(spacing: 10) {
                    HomeGauge(fraction: n.fraction, loading: counts == nil) {
                        VStack(spacing: 0) {
                            Text(counts == nil ? "–" : n.fraction.formatted(.percent.precision(.fractionLength(0))))
                                .font(.bigNumber(.largeTitle))
                                .monospacedDigit()
                                .foregroundStyle(Palette.ink)
                                .contentTransition(.numericText(value: n.fraction))
                            Text("\(n.done) of \(n.total) done")
                                .font(.footnote)
                                .foregroundStyle(Palette.secondary)
                        }
                        // The middle of the arc has fixed room; the counts below carry the same
                        // numbers at every size.
                        .dynamicTypeSize(...DynamicTypeSize.xxxLarge)
                        .minimumScaleFactor(0.6)
                    }
                    .frame(maxWidth: 240)
                    // Side by side; stacked at accessibility sizes, where two won't fit a line.
                    let legend = typeSize.isAccessibilitySize ? AnyLayout(VStackLayout(alignment: .leading, spacing: 6)) : AnyLayout(HStackLayout(spacing: 20))
                    legend {
                        Label { Text("\(n.done) done") } icon: { Icon("circle-check", size: 15, relativeTo: .subheadline) }
                        Label { Text("\(n.open) open") } icon: { Icon("circle", size: 15, relativeTo: .subheadline) }
                    }
                    .font(.subheadline)
                    .foregroundStyle(Palette.secondary)
                }
                .frame(maxWidth: .infinity)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Assigned to you")
            .accessibilityValue(Text("\(n.done) of \(n.total) done, \(n.open) open"))
            .accessibilityHint("Opens My Tasks")
            .accessibilityIdentifier("home.gauge")

            if typeSize.isAccessibilitySize {
                VStack(spacing: 12) { wellViews(n) }
            } else {
                HStack(spacing: 12) { wellViews(n) }
            }
        }
        .card()
        .homeCardID("home.glance")
    }

    @ViewBuilder private func wellViews(_ n: Numbers) -> some View {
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

/// A well inside At a glance: a count of tasks that opens them.
private struct HomeGlanceWell: View {
    let title: String
    let count: Int?
    let icon: String
    let tint: Color
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 4) {
                Label { Text(title) } icon: { Icon(icon, size: 15, relativeTo: .subheadline) }
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(tint)
                Text(count.map { $0 == 1 ? String(localized: "1 task") : String(localized: "\($0) tasks") } ?? "–")
                    .font(.title3.weight(.semibold))
                    .monospacedDigit()
                    .foregroundStyle(Palette.ink)
            }
            .frame(maxWidth: .infinity, minHeight: Metrics.touch, alignment: .leading)
            .padding(12)
            .background(Palette.raised, in: ConcentricRectangle())
            .contentShape(ConcentricRectangle())
        }
        .buttonStyle(.plain)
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

    private static var sweep: Double { 220.0 / 360.0 }

    var body: some View {
        let shown = loading ? 0 : min(max(fraction, 0), 1)
        ZStack {
            arc(to: 1).stroke(Palette.track, style: StrokeStyle(lineWidth: 14, lineCap: .round))
            arc(to: shown).stroke(Palette.accent, style: StrokeStyle(lineWidth: 14, lineCap: .round))
                .opacity(shown > 0 ? 1 : 0)
            center.offset(y: 10)
        }
        .aspectRatio(1.45, contentMode: .fit)
        .animation(settled ? Motion.move : nil, value: shown)
        .task {
            try? await Task.sleep(for: .milliseconds(600))
            settled = true
        }
        .redacted(reason: loading ? .placeholder : [])
    }

    /// The arc from the lower left round to `to` of its sweep.
    private func arc(to: Double) -> some Shape {
        HomeArc(fraction: to)
    }
}

private struct HomeArc: Shape {
    var fraction: Double
    var animatableData: Double {
        get { fraction }
        set { fraction = newValue }
    }

    func path(in rect: CGRect) -> Path {
        let radius = max(1, min((rect.width - 14) / 2, (rect.height - 14) / 1.342))
        let center = CGPoint(x: rect.midX, y: rect.minY + 7 + radius)
        let start = Angle.degrees(160)
        let end = Angle.degrees(160 + 220 * fraction)
        var p = Path()
        p.addArc(center: center, radius: radius, startAngle: start, endAngle: end, clockwise: false)
        return p
    }
}
