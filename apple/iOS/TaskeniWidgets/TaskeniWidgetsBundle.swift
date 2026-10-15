import SwiftUI
import WidgetKit

@main
struct TaskeniWidgetsBundle: WidgetBundle {
    var body: some Widget {
        DueTodayWidget()
        DueCountsWidget()
        QuickAddWidget()
        QuickAddControl()
        TimerLiveActivity()
    }
}
