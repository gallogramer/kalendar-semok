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
