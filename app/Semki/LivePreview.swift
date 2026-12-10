import SwiftUI

/// Только для снимков экрана (-livePreview YES): как съёмка выглядит в Dynamic Island и на экране блокировки.
struct LivePreview: View {
    let s = ShootActivityAttributes.ContentState(
        start: Date().addingTimeInterval(38 * 60 + 12), end: Date().addingTimeInterval(158 * 60),
        title: "Love story · Катя и Миша", place: "Нескучный сад",
        gear: "50 мм · 85 мм · Отражатель", pairWarning: "")
    var body: some View {
        ZStack {
            Theme.background
            VStack(spacing: 22) {
                caption("Свёрнутый островок")
                HStack(spacing: 0) {
                    Image(systemName: "camera.fill").foregroundStyle(LiveStyle.amber)
                    Spacer()
                    Countdown(s: s, live: false).font(.caption.weight(.medium)).foregroundStyle(.white).frame(maxWidth: 58)
                }
                .padding(.horizontal, 14)
                .frame(width: 250, height: 37)
                .background(.black, in: .capsule)

                caption("Развёрнутый островок (долгое нажатие)")
                VStack(spacing: 8) {
                    HStack {
                        IslandLeading(live: false)
                        Spacer()
                        Countdown(s: s, live: false).font(.title3.weight(.light)).frame(maxWidth: 96, alignment: .trailing)
                    }
                    Text(s.title).font(.headline).lineLimit(1)
                    Details(s: s, live: false)
                }
                .padding(.horizontal, 22).padding(.vertical, 18)
                .frame(width: 370)
                .background(.black, in: .rect(cornerRadius: 44))

                caption("Экран блокировки")
                LockScreenView(s: s, live: false)
                    .frame(width: 370)
                    .background(Color(red: 0.02, green: 0.10, blue: 0.09).opacity(0.72), in: .rect(cornerRadius: 26))

                Text(UserDefaults.standard.string(forKey: "liveStatus") ?? "")
                    .font(.caption2).foregroundStyle(.tertiary)
            }
            .foregroundStyle(.white)
        }
        .preferredColorScheme(.dark)
    }

    private func caption(_ t: String) -> some View {
        Text(t).font(.footnote).foregroundStyle(.secondary).frame(width: 370, alignment: .leading)
    }
}
