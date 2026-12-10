import ActivityKit
import SwiftUI
import WidgetKit

@main
struct SemkiWidgetBundle: WidgetBundle {
    var body: some Widget {
        ShootLiveActivity()
        NextShootWidget()
        DayWidget()
        LockShootWidget()
        NewShootWidget()
    }
}

struct ShootLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ShootActivityAttributes.self) { ctx in
            LockScreenView(s: ctx.state, live: isLive(ctx))
                .activityBackgroundTint(Color(red: 0.02, green: 0.10, blue: 0.09).opacity(0.72))
                .activitySystemActionForegroundColor(LiveStyle.mint)
        } dynamicIsland: { _ in
            // Съёмка живёт только на экране блокировки: островок система требует описать,
            // но оставляем его пустым — он выглядит как обычно.
            DynamicIsland {
                DynamicIslandExpandedRegion(.center) { EmptyView() }
            } compactLeading: {
                EmptyView()
            } compactTrailing: {
                EmptyView()
            } minimal: {
                EmptyView()
            }
        }
    }

    private func isLive(_ ctx: ActivityViewContext<ShootActivityAttributes>) -> Bool {
        ctx.isStale || Date() >= ctx.state.start
    }
}

