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
/// Системный таймер растягивается на всю ширину, поэтому выравнивание задаём явно.
struct Countdown: View {
    let s: ShootActivityAttributes.ContentState
    let live: Bool
    var body: some View {
        let now = Date()
        let target = live ? s.end : s.start
        Text(timerInterval: min(now, target)...target, countsDown: true)
            .monospacedDigit()
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, alignment: .center)
    }
}

/// Карточка на экране блокировки: всё по центру, без списка техники.
struct LockScreenView: View {
    let s: ShootActivityAttributes.ContentState
    let live: Bool
    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: "camera.fill")
                Text(live ? "Идёт съёмка" : "Следующая съёмка")
            }
            .font(.caption.weight(.medium))
            .foregroundStyle(.black.opacity(0.85))
            .padding(.horizontal, 12).padding(.vertical, 4)
            .background(live ? LiveStyle.mint : .white.opacity(0.85), in: .capsule)

            Countdown(s: s, live: live)
                .font(.system(size: 46, weight: .thin))
                .foregroundStyle(live ? LiveStyle.mint : .white)

            Text(s.title)
                .font(.headline)
                .lineLimit(1)
                .frame(maxWidth: .infinity, alignment: .center)

            HStack(spacing: 10) {
                Text("\(LiveStyle.hhmm(s.start))–\(LiveStyle.hhmm(s.end))").monospacedDigit()
                if !s.place.isEmpty {
                    Label(s.place, systemImage: "mappin").lineLimit(1)
                }
            }
            .font(.caption)
            .foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .center)

            if !s.pairWarning.isEmpty {
                Label(s.pairWarning, systemImage: "graduationcap.fill")
                    .font(.caption).foregroundStyle(LiveStyle.amber)
                    .frame(maxWidth: .infinity, alignment: .center)
            }

            ProgressView(timerInterval: s.start...s.end, countsDown: false) { EmptyView() } currentValueLabel: { EmptyView() }
                .tint(live ? LiveStyle.mint : .white.opacity(0.3))
                .padding(.horizontal, 8)
                .padding(.top, 2)
        }
        .multilineTextAlignment(.center)
        .frame(maxWidth: .infinity)
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
    }
}
