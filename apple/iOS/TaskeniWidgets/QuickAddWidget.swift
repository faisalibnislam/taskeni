import AppIntents
import SwiftUI
import TaskeniKit
import WidgetKit

/// Home Screen button that opens the quick-add sheet.
struct QuickAddWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind: "QuickAdd", provider: QuickAddProvider()) { _ in
            VStack(alignment: .leading) {
                Image("Mark").resizable().frame(width: 22, height: 22).accessibilityHidden(true)
                Spacer()
                Label("Quick add", systemImage: "plus.circle.fill")
                    .font(.headline)
                Text("tomorrow !high #label").font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .widgetURL(DeepLink.quickAdd.url)
            .containerBackground(Color(red: 0xFB / 255, green: 0xE7 / 255, blue: 0x7C / 255), for: .widget)
            .foregroundStyle(Color(red: 0x1B / 255, green: 0x1A / 255, blue: 0x14 / 255))
            .accessibilityLabel("Quick add a Taskeni task")
        }
        .configurationDisplayName("Quick Add")
        .description("Add a task in one tap.")
        .supportedFamilies([.systemSmall, .accessoryCircular])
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
                Label("Quick Add", systemImage: "plus.circle")
            }
        }
        .displayName("Taskeni Quick Add")
        .description("Opens Taskeni's quick-add sheet.")
    }
}
