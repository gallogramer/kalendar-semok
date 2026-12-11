import Foundation
import Security

/// Общая папка приложения и виджетов. Программы установки (СайдСтор, Сайдлоудли) переименовывают
/// группу под учётную запись. Настоящее имя берём из подписи — embedded.mobileprovision у самого
/// приложения и у виджета, — потом из ALTAppGroups, и выбираем первое, к которому система даёт папку.
enum SharedBox {
    static let fallback = "group.ru.slava.semki"

    static let groupID: String = {
        let me = Bundle.main.bundleURL
        // у виджета: Съёмки.app/PlugIns/Виджет.appex → Съёмки.app
        let parent = me.pathExtension == "appex" ? me.deletingLastPathComponent().deletingLastPathComponent() : nil
        var cands: [String] = []
        for u in [me, parent].compactMap({ $0 }) {
            cands += profileGroups(u)
            cands += (Bundle(url: u)?.object(forInfoDictionaryKey: "ALTAppGroups") as? [String]) ?? []
        }
        cands.append(fallback)
        let fm = FileManager.default
        return cands.first { fm.containerURL(forSecurityApplicationGroupIdentifier: $0) != nil } ?? cands[0]
    }()

    /// Профиль подписи внутри пакета (его кладёт программа установки).
    static func profile(_ bundle: URL) -> [String: Any]? {
        guard let raw = try? Data(contentsOf: bundle.appendingPathComponent("embedded.mobileprovision")),
              let a = raw.range(of: Data("<?xml".utf8)),
              let b = raw.range(of: Data("</plist>".utf8), in: a.lowerBound..<raw.endIndex) else { return nil }
        return try? PropertyListSerialization.propertyList(from: raw[a.lowerBound..<b.upperBound], format: nil)
            as? [String: Any]
    }

    /// Группы из профиля подписи.
    static func profileGroups(_ bundle: URL) -> [String] {
        let ent = profile(bundle)?["Entitlements"] as? [String: Any]
        return (ent?["com.apple.security.application-groups"] as? [String]) ?? []
    }

    /// До какого момента действует подпись (бесплатная учётная запись — 7 дней).
    static var signedUntil: Date? { profile(Bundle.main.bundleURL)?["ExpirationDate"] as? Date }

    /// Для экрана настроек: видит ли приложение общую папку.
    static var status: String {
        dir == nil ? "нет общей папки (\(groupID))" : "на связи · \(groupID)"
    }

    static var dir: URL? { FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: groupID) }
    /// Общие настройки: группа, если её выдали при подписи, иначе связка ключей.
    /// Сайдлоудли с бесплатной учётной записью группу виджету не выдаёт вовсе — тогда выручает
    /// связка ключей (у приложения и виджета одна подпись, а значит одна связка).
    static var defaults: SharedPrefs? { SharedPrefs() }
    private static var groupDefaults: UserDefaults? { dir == nil ? nil : UserDefaults(suiteName: groupID) }
    /// Свой кэш у каждого: общий файл в группе, если она есть, иначе папка самого процесса.
    private static var file: URL? {
        (dir ?? FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first)?
            .appendingPathComponent("calendar.json")
    }

    static func store(calendar data: Data, server: String, token: String) {
        if let f = file { try? data.write(to: f, options: .atomic) }
        defaults?.set(server, forKey: "server")
        defaults?.set(token, forKey: "token")
    }

    static func read() -> CalendarResponse? {
        guard let f = file, let data = try? Data(contentsOf: f) else { return nil }
        return try? JSONDecoder().decode(CalendarResponse.self, from: data)
    }

    /// Чего не хватает виджету — показываем прямо на нём, чтобы сразу видеть причину.
    static var diagnosis: String {
        let key = (defaults?.string(forKey: "token") ?? "").isEmpty ? "ключа нет" : "ключ есть"
        return (dir == nil ? "без общей папки" : "общая папка есть") + " · " + key
    }

    /// Виджет сам спрашивает сервер, чтобы съёмки из бота появлялись без открытия приложения.
    static func fetch() async -> CalendarResponse? {
        guard let d = defaults, var base = d.string(forKey: "server"), let token = d.string(forKey: "token"),
              !base.isEmpty, !token.isEmpty else { return read() }
        if !base.hasPrefix("http") { base = "https://" + base }
        while base.hasSuffix("/") { base.removeLast() }
        let from = DateUtil.key(DateUtil.add(-1, to: DateUtil.today()))
        let to = DateUtil.key(DateUtil.add(30, to: DateUtil.today()))
        guard let url = URL(string: base + "/api/calendar?from=\(from)&to=\(to)") else { return read() }
        var r = URLRequest(url: url, timeoutInterval: 12)
        r.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        r.setValue("close", forHTTPHeaderField: "Connection")
        guard let (data, resp) = try? await URLSession(configuration: .ephemeral).data(for: r),
              (resp as? HTTPURLResponse)?.statusCode == 200,
              let cal = try? JSONDecoder().decode(CalendarResponse.self, from: data) else { return read() }
        if read() == nil || dir == nil, let f = file { try? data.write(to: f, options: .atomic) }
        return cal
    }
}

/// Мелкие общие настройки (адрес, ключ, цвет, вид виджетов): пишем и в группу, и в связку ключей,
/// читаем откуда получится.
struct SharedPrefs {
    private let group = SharedBox.dir == nil ? nil : UserDefaults(suiteName: SharedBox.groupID)
    private static let service = "ru.slava.semki.shared"

    func set(_ v: Any?, forKey k: String) {
        group?.set(v, forKey: k)
        let str: String? = v.map { "\($0)" }
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: Self.service, kSecAttrAccount as String: k]
        SecItemDelete(q as CFDictionary)
        guard let str, let data = str.data(using: .utf8) else { return }
        var add = q
        add[kSecValueData as String] = data
        add[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        SecItemAdd(add as CFDictionary, nil)
    }

    func string(forKey k: String) -> String? {
        if let s = group?.string(forKey: k) { return s }
        let q: [String: Any] = [kSecClass as String: kSecClassGenericPassword,
                                kSecAttrService as String: Self.service, kSecAttrAccount as String: k,
                                kSecReturnData as String: true, kSecMatchLimit as String: kSecMatchLimitOne]
        var out: CFTypeRef?
        guard SecItemCopyMatching(q as CFDictionary, &out) == errSecSuccess, let d = out as? Data else { return nil }
        return String(data: d, encoding: .utf8)
    }

    func integer(forKey k: String) -> Int { Int(string(forKey: k) ?? "") ?? 0 }
    func bool(forKey k: String) -> Bool { ["true", "1"].contains(string(forKey: k) ?? "") }
}

/// Что показывает виджет: ближайшая съёмка и сегодняшний день.
struct WidgetSnapshot {
    struct Item: Hashable {
        let title: String
        let place: String
        let start: Date
        let end: Date
        let isPair: Bool
        let colorKey: String
    }
    let next: Item?
    let nextPairs: String      // «пары 10:00–15:10» в день ближайшей съёмки
    let nextClash: String      // «на 4 паре»
    let dayTitle: String
    let today: [Item]          // пары и съёмки сегодня по времени
    let windows: [(Int, Int)]  // свободные окна сегодня, минуты
    let empty: Bool            // нет данных — приложение ещё не открывали

    static func at(_ now: Date, _ cal: CalendarResponse?) -> WidgetSnapshot {
        let c = DateUtil.cal
        let today = c.startOfDay(for: now)
        func at(_ day: Date, _ m: Int) -> Date {
            var dc = c.dateComponents([.year, .month, .day], from: day)
            dc.hour = m / 60; dc.minute = m % 60
            return c.date(from: dc) ?? day
        }
        guard let cal else {
            return WidgetSnapshot(next: nil, nextPairs: "", nextClash: "", dayTitle: title(today), today: [],
                                  windows: [], empty: true)
        }
        func pairs(_ d: Date) -> [Pair] {
            if let p = cal.pairs[DateUtil.key(d)] { return p }
            let wd = (c.component(.weekday, from: d) + 5) % 7 + 1
            return (cal.week[String(wd)] ?? []).compactMap { n in
                guard n >= 1, n <= cal.bells.count, let a = cal.bells[n - 1].first, let b = cal.bells[n - 1].last else { return nil }
                return Pair(n: n, start: a, end: b)
            }
        }
        let timed = cal.shoots.compactMap { s -> (Shoot, Date, Date)? in
            guard let a = s.startMin else { return nil }
            return (s, at(s.day, a), at(s.day, s.endMin ?? a + 120))
        }
        let nxt = timed.filter { $0.2 > now }.sorted { $0.1 < $1.1 }.first
        var next: Item?
        var nextPairs = "", nextClash = ""
        if let n = nxt {
            let (s, a, b) = n
            next = Item(title: s.title, place: s.place, start: a, end: b, isPair: false, colorKey: s.kind.isEmpty ? s.title : s.kind.lowercased())
            let ps = pairs(s.day)
            if let f = ps.first, let l = ps.last { nextPairs = "пары \(f.start)–\(l.end)" }
            let sa = s.startMin ?? 0, sb = s.endMin ?? sa + 120
            let clash = ps.filter { sa < $0.endMin && $0.startMin < sb }
            if !clash.isEmpty { nextClash = "на " + clash.map { "\($0.n)" }.joined(separator: ", ") + " паре" }
        }
        var items: [Item] = pairs(today).map {
            Item(title: "\($0.n) пара", place: "", start: at(today, $0.startMin), end: at(today, $0.endMin), isPair: true, colorKey: "")
        }
        items += timed.filter { c.isDate($0.0.day, inSameDayAs: today) }.map {
            Item(title: $0.0.title, place: $0.0.place, start: $0.1, end: $0.2, isPair: false,
                 colorKey: $0.0.kind.isEmpty ? $0.0.title : $0.0.kind.lowercased())
        }
        items.sort { $0.start < $1.start }
        // окна от 40 минут между 9:00 и 23:00, начиная с текущего момента
        let nowM = c.dateComponents([.hour, .minute], from: now)
        var cur = max(9 * 60, (nowM.hour ?? 0) * 60 + (nowM.minute ?? 0))
        var wins: [(Int, Int)] = []
        for i in items {
            let a = c.dateComponents([.hour, .minute], from: i.start), b = c.dateComponents([.hour, .minute], from: i.end)
            let am = (a.hour ?? 0) * 60 + (a.minute ?? 0), bm = (b.hour ?? 0) * 60 + (b.minute ?? 0)
            if am - cur >= 40 { wins.append((cur, am)) }
            cur = max(cur, bm)
        }
        if 23 * 60 - cur >= 40 { wins.append((cur, 23 * 60)) }
        return WidgetSnapshot(next: next, nextPairs: nextPairs, nextClash: nextClash, dayTitle: title(today),
                              today: items, windows: wins, empty: false)
    }

    private static func title(_ d: Date) -> String {
        "Сегодня, " + DateUtil.fmt("EEEEEE d MMMM", d)
    }
}
