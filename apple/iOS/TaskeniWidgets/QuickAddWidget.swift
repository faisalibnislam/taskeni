import AppIntents
import SwiftUI
import TaskeniKit
import WidgetKit

/// Home Screen / Lock Screen button that opens the quick-add sheet.
struct QuickAddWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QuickAdd", provider: QuickAddProvider()) { _ in
            QuickAddView()
        }
        .configurationDisplayName("Quick add")
        .description("Add a task in one tap.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

struct QuickAddView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode

    private static let yellow = Color(red: 0xFB / 255, green: 0xE7 / 255, blue: 0x7C / 255)
    private static let ink = Color(red: 0x1B / 255, green: 0x1A / 255, blue: 0x14 / 255)

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                Image(systemName: "plus")
                    .font(.title2.weight(.semibold))
                    .widgetAccentable()
            }
            .widgetURL(DeepLink.quickAdd.url)
            .containerBackground(.clear, for: .widget)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Quick add")
        default:
            // The yellow card only in full colour; tinted / clear / vibrant modes get the system
            // background and colour the content themselves.
            let fullColor = renderingMode == .fullColor
            VStack(alignment: .leading) {
                Image("Mark")
                    .resizable()
                    .widgetAccentedRenderingMode(.accentedDesaturated)
                    .frame(width: 22, height: 22)
                    .accessibilityHidden(true)
                Spacer()
                Label("Quick add", systemImage: "plus.circle.fill")
                    .font(.headline)
                    .widgetAccentable()
                Text("tomorrow !high #label").font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetURL(DeepLink.quickAdd.url)
            .containerBackground(fullColor ? Self.yellow : .clear, for: .widget)
            .foregroundStyle(fullColor ? Self.ink : .primary)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel("Quick add a Taskeni task")
        }
    }
}

struct QuickAddProvider: TimelineProvider {
    struct Entry: TimelineEntry { var date = Date() }
    func placeholder(in context: Context) -> Entry { Entry() }
    func getSnapshot(in context: Context, completion: @escaping @Sendable (Entry) -> Void) { completion(Entry()) }
    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [Entry()], policy: .never))
    }
}

/// Control Center / Lock Screen / Action button control (iOS 18).
struct QuickAddControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "app.taskeni.ios.quickadd") {
            ControlWidgetButton(action: OpenQuickAddIntent()) {
                Label("Quick add", systemImage: "plus.circle")
            }
        }
        .displayName("Taskeni quick add")
        .description("Open Taskeni's quick-add sheet.")
    }
}
