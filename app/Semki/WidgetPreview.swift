import SwiftUI
import WidgetKit

/// Только для снимков экрана (-widgetPreview YES): виджеты на пробных данных в размерах iPhone 17 Pro.
struct WidgetPreview: View {
    @EnvironmentObject var store: Store
    var body: some View {
        let now = Date()
        let cal = CalendarResponse(shoots: store.shoots, pairs: [:], bells: store.bells, week: store.week)
        let snap = WidgetSnapshot.at(now, cal)
        ZStack {
            Theme.background
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    cap("Экран блокировки")
                    HStack(spacing: 14) {
                        LockRectView(snap: snap, now: now).frame(width: 172, height: 76).lockBox()
                        LockCircleView(snap: snap, now: now).frame(width: 76, height: 76).lockBox(circle: true)
                        NewShootCircleView().frame(width: 76, height: 76)
                    }
                    cap("Главный экран")
                    HStack(spacing: 18) {
                        home(NextSmallView(snap: snap, now: now), w: 170, h: 170)
                        home(NewShootSmallView(), w: 170, h: 170)
                    }
                    home(NextMediumView(snap: snap, now: now), w: 358, h: 170)
                    home(DayView(snap: snap, now: now, large: false), w: 358, h: 170)
                    home(DayView(snap: snap, now: now, large: true), w: 358, h: 380)
                }
                .padding(.horizontal, 18)
                .padding(.top, 50)
                .padding(.bottom, 40)
            }
        }
        .preferredColorScheme(.dark)
        .foregroundStyle(.white)
    }

    private func cap(_ t: String) -> some View { Text(t).font(.footnote).foregroundStyle(.secondary) }

    private var glass: Bool { UserDefaults.standard.bool(forKey: "widgetGlass") }

    @ViewBuilder
    private func home<V: View>(_ v: V, w: CGFloat, h: CGFloat) -> some View {
        if glass {
            v.environment(\.wGlass, true)
                .padding(16)
                .frame(width: w, height: h)
                .glassEffect(.clear, in: .rect(cornerRadius: 24))
        } else {
            v.padding(16)
                .frame(width: w, height: h)
                .background(WStyle.background)
                .clipShape(.rect(cornerRadius: 24))
        }
    }
}

private extension View {
    func lockBox(circle: Bool = false) -> some View {
        self.padding(circle ? 0 : 6)
            .background(.white.opacity(0.06), in: .rect(cornerRadius: circle ? 38 : 12))
    }
}
