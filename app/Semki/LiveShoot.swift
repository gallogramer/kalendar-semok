import ActivityKit
import Foundation

/// Ведёт «живую» съёмку в Dynamic Island: ближайшая съёмка за 3 часа до начала и до её конца.
/// Без пуш-сервера Apple: обновляется, когда открываешь приложение, а таймер тикает сам.
@MainActor
enum LiveShoot {
    static func sync(_ shoots: [Shoot], pairsOn: (Date) -> [Pair]) async {
        guard ActivityAuthorizationInfo().areActivitiesEnabled else {
            UserDefaults.standard.set("живые активности выключены", forKey: "liveStatus"); return
        }
        let now = Date()
        let hours = Double(Prefs.int("islandHours", 3))
        if !Prefs.flag("island") {
            for act in Activity<ShootActivityAttributes>.activities { await act.end(nil, dismissalPolicy: .immediate) }
            return
        }
        let cal = DateUtil.cal
        func at(_ s: Shoot, _ m: Int) -> Date {
            var c = cal.dateComponents([.year, .month, .day], from: s.day)
            c.hour = m / 60; c.minute = m % 60
            return cal.date(from: c) ?? s.day
        }
        let cand = shoots.compactMap { s -> (Shoot, Date, Date)? in
            guard let a = s.startMin else { return nil }
            return (s, at(s, a), at(s, s.endMin ?? a + 120))
        }
        .filter { $0.2 > now && $0.1.timeIntervalSince(now) < hours * 3600 }
        .sorted { $0.1 < $1.1 }
        .first

        for act in Activity<ShootActivityAttributes>.activities where act.attributes.shootID != cand?.0.id {
            await act.end(nil, dismissalPolicy: .immediate)
        }
        guard let c = cand else { return }
        let (s, st, en) = c
        let a = s.startMin ?? 0, b = s.endMin ?? a + 120
        let clash = pairsOn(s.day).filter { a < $0.endMin && $0.startMin < b }
        let state = ShootActivityAttributes.ContentState(
            start: st, end: en, title: s.title, place: s.place,
            gear: s.gear.joined(separator: " · "),
            pairWarning: clash.isEmpty ? "" : "на " + clash.map { "\($0.n)" }.joined(separator: ", ") + " паре")
        // stale в момент старта: система сама перерисует «Скоро» → «Идёт»
        let content = ActivityContent(state: state, staleDate: now < st ? st : en)
        if let act = Activity<ShootActivityAttributes>.activities.first(where: { $0.attributes.shootID == s.id }) {
            await act.update(content)
        } else {
            do {
                _ = try Activity.request(attributes: ShootActivityAttributes(shootID: s.id), content: content)
                UserDefaults.standard.set("живая съёмка запущена: \(s.title)", forKey: "liveStatus")
            } catch {
                UserDefaults.standard.set("живая съёмка не запустилась: \(error.localizedDescription)", forKey: "liveStatus")
            }
        }
    }
}
