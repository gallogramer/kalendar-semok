import Foundation

struct Shoot: Codable, Identifiable, Hashable {
    var id: Int
    var date: String          // 2026-12-14
    var start: String?        // 14:00
    var end: String?
    var title: String
    var kind: String
    var place: String
    var client: String
    var gear: [String]
    var note: String
    var color: String?

    var day: Date { DateUtil.day(date) }
    var startMin: Int? { start.flatMap(DateUtil.minutes) }
    var endMin: Int? {
        if let e = end.flatMap(DateUtil.minutes) { return e }
        if let s = startMin { return s + 120 }
        return nil
    }
}

struct ShootDraft: Codable {
    var date: String
    var start: String?
    var end: String?
    var title: String
    var kind: String = ""
    var place: String = ""
    var client: String = ""
    var gear: [String] = []
    var note: String = ""
    var color: String = ""
}

struct Pair: Codable, Hashable {
    var n: Int
    var start: String
    var end: String
    var startMin: Int { DateUtil.minutes(start) ?? 0 }
    var endMin: Int { DateUtil.minutes(end) ?? 0 }
}

struct CalendarResponse: Codable {
    var shoots: [Shoot]
    var pairs: [String: [Pair]]
    var bells: [[String]]
    var week: [String: [Int]]
}

struct ScheduleBody: Codable {
    var bells: [[String]]
    var week: [String: [Int]]
}

enum DateUtil {
    static let cal: Calendar = {
        var c = Calendar(identifier: .gregorian)
        c.locale = Locale(identifier: "ru_RU")
        c.timeZone = TimeZone(identifier: "Europe/Moscow")!
        c.firstWeekday = 2
        return c
    }()

    static let iso: DateFormatter = {
        let f = DateFormatter()
        f.calendar = cal
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = cal.timeZone
        f.dateFormat = "yyyy-MM-dd"
        return f
    }()

    static func fmt(_ pattern: String, _ d: Date) -> String {
        let f = DateFormatter()
        f.calendar = cal
        f.locale = Locale(identifier: "ru_RU")
        f.timeZone = cal.timeZone
        f.dateFormat = pattern
        return f.string(from: d)
    }

    static func day(_ s: String) -> Date { iso.date(from: s) ?? Date() }
    static func key(_ d: Date) -> String { iso.string(from: d) }
    static func today() -> Date { cal.startOfDay(for: Date()) }
    static func add(_ days: Int, to d: Date) -> Date { cal.date(byAdding: .day, value: days, to: d)! }

    static func minutes(_ s: String) -> Int? {
        let p = s.split(separator: ":")
        guard p.count >= 2, let h = Int(p[0]), let m = Int(p[1]) else { return nil }
        return h * 60 + m
    }

    static func hhmm(_ m: Int) -> String { String(format: "%02d:%02d", m / 60, m % 60) }

    static func weekStart(_ d: Date) -> Date {
        cal.dateInterval(of: .weekOfYear, for: d)?.start ?? d
    }

    static func monthGrid(_ d: Date) -> [Date] {
        let first = cal.dateInterval(of: .month, for: d)!.start
        let start = weekStart(first)
        return (0..<42).map { add($0, to: start) }
    }

    static func isSameDay(_ a: Date, _ b: Date) -> Bool { cal.isDate(a, inSameDayAs: b) }
    static func isToday(_ d: Date) -> Bool { cal.isDateInToday(d) }
    static func nowMinutes() -> Int {
        let c = cal.dateComponents([.hour, .minute], from: Date())
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }
}

let shootKinds = ["Портрет", "Репортаж", "Клип", "Интервью", "Свадьба", "Предметка", "Видео", "Контент", "Мероприятие"]
let gearPresets = ["35 мм", "50 мм", "85 мм", "24–70", "70–200", "Свет", "Софтбокс", "Стаб", "Петлички", "Рекордер", "Дрон", "Штатив", "Доп. акб", "Карты"]
