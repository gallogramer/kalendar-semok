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

/// До начала — обратный отсчёт до старта, во время съёмки — сколько осталось.
struct Countdown: View {
    let s: ShootActivityAttributes.ContentState
    let live: Bool
    var body: some View {
        let now = Date()
        let target = live ? s.end : s.start
        Text(timerInterval: min(now, target)...target, countsDown: true)
            .monospacedDigit()
            .multilineTextAlignment(.trailing)
    }
}

struct Details: View {
    let s: ShootActivityAttributes.ContentState
    let live: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Text("\(LiveStyle.hhmm(s.start))–\(LiveStyle.hhmm(s.end))").monospacedDigit()
                if !s.place.isEmpty {
                    Label(s.place, systemImage: "mappin").lineLimit(1)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            if !s.gear.isEmpty {
                Label(s.gear, systemImage: "bag").font(.caption).foregroundStyle(.secondary).lineLimit(1)
            }
            if !s.pairWarning.isEmpty {
                Label(s.pairWarning, systemImage: "graduationcap.fill").font(.caption).foregroundStyle(LiveStyle.amber)
            }
            ProgressView(timerInterval: s.start...s.end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                .tint(live ? LiveStyle.mint : .white.opacity(0.3))
        }
    }
}

struct LockScreenView: View {
    let s: ShootActivityAttributes.ContentState
    let live: Bool
    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(live ? "Идёт съёмка" : "Следующая съёмка")
                    .font(.caption.weight(.medium))
                    .foregroundStyle(.black.opacity(0.85))
                    .padding(.horizontal, 10).padding(.vertical, 4)
                    .background(live ? LiveStyle.mint : .white.opacity(0.85), in: .capsule)
                Spacer()
                Image(systemName: "camera.fill").foregroundStyle(LiveStyle.mint)
            }
            HStack(alignment: .firstTextBaseline) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(s.title).font(.headline).lineLimit(1)
                }
                Spacer()
                Countdown(s: s, live: live).font(.system(size: 34, weight: .light))
            }
            Details(s: s, live: live)
        }
        .padding(16)
    }
}
