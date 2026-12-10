import ActivityKit
import Foundation
import SwiftUI

/// Съёмка в Dynamic Island и на экране блокировки (общая для приложения и расширения).
struct ShootActivityAttributes: ActivityAttributes {
    struct ContentState: Codable, Hashable {
        var start: Date
        var end: Date
        var title: String
        var place: String
        var gear: String
        var pairWarning: String
    }
    var shootID: Int
}

enum LiveStyle {
    static let mint = Color(red: 0.62, green: 0.93, blue: 0.70)
    static let amber = Color(red: 0.90, green: 0.64, blue: 0.22)

    static func hhmm(_ d: Date) -> String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "ru_RU")
        f.timeZone = TimeZone(identifier: "Europe/Moscow")
        f.dateFormat = "HH:mm"
        return f.string(from: d)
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

/// Части островка — общие для системы и для пробного показа в приложении.
struct IslandLeading: View {
    let live: Bool
    var body: some View {
        Label(live ? "Идёт" : "Скоро", systemImage: "camera.fill")
            .font(.caption.weight(.medium))
            .foregroundStyle(live ? LiveStyle.mint : LiveStyle.amber)
    }
}
