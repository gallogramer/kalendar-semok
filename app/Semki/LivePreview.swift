import SwiftUI

/// Только для снимков экрана (-livePreview YES): как съёмка выглядит на экране блокировки.
struct LivePreview: View {
    let soon = ShootActivityAttributes.ContentState(
        start: Date().addingTimeInterval(38 * 60 + 12), end: Date().addingTimeInterval(158 * 60),
        title: "Love story · Катя и Миша", place: "Нескучный сад", gear: "", pairWarning: "")
    let now = ShootActivityAttributes.ContentState(
        start: Date().addingTimeInterval(-40 * 60), end: Date().addingTimeInterval(80 * 60),
        title: "Клип · Хаски", place: "Хлебозавод", gear: "", pairWarning: "на 4 паре")
    var body: some View {
        ZStack {
            Theme.background
            VStack(spacing: 18) {
                caption("Экран блокировки — до начала")
                card(LockScreenView(s: soon, live: false))
                caption("Экран блокировки — во время съёмки")
                card(LockScreenView(s: now, live: true))
            }
            .foregroundStyle(.white)
        }
        .preferredColorScheme(.dark)
    }

    private func card(_ v: LockScreenView) -> some View {
        v.frame(width: 370)
            .background(Color(red: 0.02, green: 0.10, blue: 0.09).opacity(0.72), in: .rect(cornerRadius: 26))
    }

    private func caption(_ t: String) -> some View {
        Text(t).font(.footnote).foregroundStyle(.secondary).frame(width: 370, alignment: .leading)
    }
}
