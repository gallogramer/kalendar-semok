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
    var deadline: String? = nil      // 2026-12-20 — сдать материал
    var editDate: String? = nil      // день монтажа
    var editStart: String? = nil     // 11:00
    var editEnd: String? = nil
    var venue: String? = nil         // "in" помещение, "out" улица
    var grp: String? = nil           // группа (например, заказчик)
    var checked: [String]? = nil     // пункты сборов, отмеченные галочкой

    enum CodingKeys: String, CodingKey {
        case id, date, start, end, title, kind, place, client, gear, note, color, deadline, venue, grp, checked
        case editDate = "edit_date", editStart = "edit_start", editEnd = "edit_end"
    }

    var outdoor: Bool { venue == "out" }
    var day: Date { DateUtil.day(date) }
    var editStartMin: Int? { editStart.flatMap(DateUtil.minutes) }
    var editEndMin: Int? {
        if let e = editEnd.flatMap(DateUtil.minutes) { return e }
        return editStartMin.map { $0 + 180 }
    }
    /// Сколько дней до дедлайна (0 — сегодня, меньше нуля — просрочен).
    var daysLeft: Int? {
        guard let d = deadline else { return nil }
        return DateUtil.cal.dateComponents([.day], from: DateUtil.today(), to: DateUtil.day(d)).day
    }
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
    var deadline: String? = nil
    var editDate: String? = nil
    var editStart: String? = nil
    var editEnd: String? = nil
    var venue: String = ""
    var grp: String = ""

    enum CodingKeys: String, CodingKey {
        case date, start, end, title, kind, place, client, gear, note, color, deadline, venue, grp
        case editDate = "edit_date", editStart = "edit_start", editEnd = "edit_end"
    }

    // пустые поля отправляем как null — иначе снятый дедлайн или монтаж на сервере не сотрётся
    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(date, forKey: .date)
        try c.encode(start, forKey: .start)
        try c.encode(end, forKey: .end)
        try c.encode(title, forKey: .title)
        try c.encode(kind, forKey: .kind)
        try c.encode(place, forKey: .place)
        try c.encode(client, forKey: .client)
        try c.encode(gear, forKey: .gear)
        try c.encode(note, forKey: .note)
        try c.encode(color, forKey: .color)
        try c.encode(deadline, forKey: .deadline)
        try c.encode(editDate, forKey: .editDate)
        try c.encode(editStart, forKey: .editStart)
        try c.encode(editEnd, forKey: .editEnd)
        try c.encode(venue, forKey: .venue)
        try c.encode(grp, forKey: .grp)
    }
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
    var gear_park: [String]? = nil
    var kinds: [String]? = nil
    var weather: [String: Weather]? = nil
    var groups: [ShootGroup]? = nil
    var prep: [String]? = nil
    var prep_for: [String: [String]]? = nil
}

struct PrepBody: Codable { var items: [String]; var links: [String: [String]] }

/// Количество одинаковых предметов хранится прямо в названии: «Аккумулятор ×4».
enum Qty {
    static func split(_ s: String) -> (name: String, n: Int) {
        if let r = s.range(of: " ×", options: .backwards), let n = Int(s[r.upperBound...]), n > 0 {
            return (String(s[..<r.lowerBound]), n)
        }
        return (s, 1)
    }
    static func join(_ name: String, _ n: Int) -> String { n > 1 ? "\(name) ×\(n)" : name }
    static func name(_ s: String) -> String { split(s).name }
}

struct CheckedBody: Codable { var checked: [String] }

/// Группа съёмок (например, один заказчик) со своим цветом.
struct ShootGroup: Codable, Hashable, Identifiable {
    var name: String
    var color: String = ""
    var id: String { name }
}

struct GroupsBody: Codable { var items: [ShootGroup] }

/// Мини-прогноз на начало уличной съёмки (считает сервер).
struct Weather: Codable, Hashable {
    var icon: String
    var word: String
    var temp: Int
    var feels: Int
    var wind: Int
    var rain: Int?
    var hour: String
    var text: String
    var kind: String? = nil      // sun, partly, cloud, fog, drizzle, rain, snow, storm
    var day: Bool? = nil
    var lo: Int? = nil
    var hi: Int? = nil
}

struct WeatherBody: Codable { var weather: Weather? }

struct GearBody: Codable { var items: [String] }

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

let shootKinds = ["Портрет", "Репортаж", "Свадьба", "Love story", "Семейная", "Предметка",
                  "Клип", "Интервью", "Контент", "Мероприятие", "Бэкстейдж", "Другое"]
let defaultKinds = shootKinds
let defaultPrep = ["Освободить карты памяти", "Зарядить аккумуляторы камеры", "Проверить настройки камеры",
                   "Протереть объективы", "Зарядить свет", "Зарядить петлички и рекордер", "Зарядить стаб",
                   "Зарядить вторую камеру", "Зарядить дрон, проверить пропеллеры", "Почистить отражатель",
                   "Посмотреть дорогу и погоду", "Зарядить телефон и пауэрбанк"]
/// Пункт подготовки нужен, только если берёшь что-то из этой техники. Нет в словаре — нужен всегда.
let defaultPrepFor: [String: [String]] = [
    "Протереть объективы": ["24–70", "35 мм", "50 мм", "85 мм", "70–200"],
    "Зарядить свет": ["Свет", "Софтбокс"],
    "Зарядить петлички и рекордер": ["Петлички", "Рекордер"],
    "Зарядить стаб": ["Стаб"],
    "Зарядить вторую камеру": ["Вторая камера"],
    "Зарядить дрон, проверить пропеллеры": ["Дрон"],
    "Почистить отражатель": ["Отражатель"],
]
let gearPresets = ["35 мм", "50 мм", "85 мм", "24–70", "70–200", "Свет", "Софтбокс", "Стаб", "Петлички", "Рекордер", "Дрон", "Штатив", "Доп. акб", "Карты"]
