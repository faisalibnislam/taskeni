import AppIntents
import SwiftUI
import TaskeniKit
import WidgetKit

/// Home Screen / Lock Screen button that opens the quick-add sheet.
struct QuickAddWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QuickAdd", provider: WidgetQuickAddProvider()) { _ in
            WidgetQuickAddView()
        }
        .configurationDisplayName("Quick Add")
        .description("Add a task in one tap.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
    }
}

struct WidgetQuickAddView: View {
    @Environment(\.widgetFamily) private var family
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
        switch family {
        case .accessoryCircular:
            ZStack {
                AccessoryWidgetBackground()
                WidgetIcon("plus", size: 26, weight: 2.25)
                    .widgetAccentable()
            }
            .widgetURL(DeepLink.quickAdd.url)
            .containerBackground(.clear, for: .widget)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("New Taskeni Task"))
        default:
            // Keni yellow with fixed dark ink in full colour; the tinted, clear and vibrant modes
            // get the system's background and colour the content themselves.
            let fullColor = renderingMode == .fullColor
            VStack(alignment: .leading, spacing: 0) {
                WidgetIcon("plus", size: 24, weight: 2.25)
                    .foregroundStyle(fullColor ? Palette.keni : Palette.ink)
                    .frame(width: 44, height: 44)
                    .background(fullColor ? Palette.inkFixed : Palette.ink.opacity(0.15), in: Circle())
                    .widgetAccentable()
                Spacer(minLength: 8)
                Text("New Task")
                    .font(.headline)
                    .padding(.bottom, 2)
                    .foregroundStyle(fullColor ? Palette.inkFixed : Palette.ink)
                Text("tomorrow !high #label")
                    .font(.caption)
                    .foregroundStyle(fullColor ? Palette.inkFixed.opacity(0.72) : Palette.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
            .widgetURL(DeepLink.quickAdd.url)
            .containerBackground(fullColor ? Palette.keni : Palette.surface, for: .widget)
            .accessibilityElement(children: .ignore)
            .accessibilityLabel(Text("New Taskeni Task"))
            .accessibilityHint(Text("Opens Quick Add. Type a task with dates, priority and labels."))
        }
    }
}

struct WidgetQuickAddProvider: TimelineProvider {
    struct Entry: TimelineEntry { var date = Date() }
    func placeholder(in context: Context) -> Entry { Entry() }
    func getSnapshot(in context: Context, completion: @escaping @Sendable (Entry) -> Void) { completion(Entry()) }
    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<Entry>) -> Void) {
        completion(Timeline(entries: [Entry()], policy: .never))
    }
}

/// Control Center / Lock Screen / Action button control. Controls draw SF Symbols only.
struct QuickAddControl: ControlWidget {
    var body: some ControlWidgetConfiguration {
        StaticControlConfiguration(kind: "app.taskeni.ios.quickadd") {
            ControlWidgetButton(action: OpenQuickAddIntent()) {
                Label("New Task", systemImage: "plus.circle")
            }
        }
        .displayName("Taskeni Quick Add")
        .description("Open Taskeni's Quick Add sheet.")
    }
}
