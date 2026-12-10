import ActivityKit
import SwiftUI
import WidgetKit

@main
struct SemkiWidgetBundle: WidgetBundle {
    var body: some Widget { ShootLiveActivity() }
}

struct ShootLiveActivity: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: ShootActivityAttributes.self) { ctx in
            LockScreenView(s: ctx.state, live: isLive(ctx))
                .activityBackgroundTint(Color(red: 0.02, green: 0.10, blue: 0.09).opacity(0.72))
                .activitySystemActionForegroundColor(LiveStyle.mint)
        } dynamicIsland: { ctx in
            let s = ctx.state
            let live = isLive(ctx)
            return DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    Label(live ? "Идёт" : "Скоро", systemImage: "camera.fill")
                        .font(.caption.weight(.medium))
                        .foregroundStyle(live ? LiveStyle.mint : LiveStyle.amber)
                        .padding(.leading, 4)
                }
                DynamicIslandExpandedRegion(.trailing) {
                    Countdown(s: s, live: live)
                        .font(.title3.weight(.light))
                        .foregroundStyle(live ? LiveStyle.mint : .white)
                        .frame(maxWidth: 96, alignment: .trailing)
                        .padding(.trailing, 4)
                }
                DynamicIslandExpandedRegion(.center) {
                    Text(s.title).font(.headline).lineLimit(1)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    Details(s: s, live: live).padding(.horizontal, 4)
                }
            } compactLeading: {
                Image(systemName: "camera.fill")
                    .foregroundStyle(live ? LiveStyle.mint : LiveStyle.amber)
            } compactTrailing: {
                Countdown(s: s, live: live)
                    .font(.caption.weight(.medium))
                    .foregroundStyle(live ? LiveStyle.mint : .white)
                    .frame(maxWidth: 58)
            } minimal: {
                Image(systemName: "camera.fill").foregroundStyle(LiveStyle.mint)
            }
            .keylineTint(LiveStyle.mint)
        }
    }

    private func isLive(_ ctx: ActivityViewContext<ShootActivityAttributes>) -> Bool {
        ctx.isStale || Date() >= ctx.state.start
    }
}

