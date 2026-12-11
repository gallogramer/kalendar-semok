import Foundation
import SwiftUI
import UserNotifications
import WidgetKit

@MainActor
final class Store: ObservableObject {
    @AppStorage("server") var server: String = ""
    @AppStorage("token") var token: String = ""

    @Published var shoots: [Shoot] = []
    @Published var pairs: [String: [Pair]] = [:]
    @Published var bells: [[String]] = [["10:00", "11:30"], ["11:40", "13:10"], ["13:40", "15:10"], ["15:20", "16:50"], ["17:00", "18:30"]]
    @Published var week: [String: [Int]] = [:]
    /// Своя техника (Настройки → Моя техника), общая с ботом.
    @Published var gearPark: [String] = gearPresets
    @Published var kinds: [String] = shootKinds
    /// Что проверить накануне каждой съёмки (Настройки → Подготовка), общее с ботом.
    @Published var prep: [String] = defaultPrep
    /// Пункт → нужен, если берёшь что-то из этой техники (нет пункта — нужен всегда).
    @Published var prepFor: [String: [String]] = defaultPrepFor
    @Published var weather: [String: Weather] = [:]
    @Published var groups: [ShootGroup] = [] {
        didSet { Theme.groupColors = Dictionary(groups.map { ($0.name, $0.color) }, uniquingKeysWith: { a, _ in a }) }
    }
    @Published var loading = false
    @Published var error: String?
    @Published var lastSync: Date?

    private var loadedFrom = DateUtil.add(-31, to: DateUtil.today())
    private var loadedTo = DateUtil.add(120, to: DateUtil.today())

    /// Пробный режим для снимков экрана: запуск с аргументом -demo YES. Сеть не трогается.
    let demo = UserDefaults.standard.bool(forKey: "demo")

    var configured: Bool { demo || (!server.isEmpty && !token.isEmpty) }

    init() {
        if demo { loadDemo() } else { loadCache() }
    }

    private func loadDemo() {
        let t = DateUtil.today()
        gearPark = ["Вторая камера", "24–70", "35 мм", "50 мм", "85 мм", "70–200", "Свет ×2", "Стаб", "Штатив",
                    "Петлички ×2", "Аккумулятор ×6", "Карта памяти ×4", "Дрон", "Отражатель"]
        func k(_ n: Int) -> String { DateUtil.key(DateUtil.add(n, to: t)) }
        shoots = [
            Shoot(id: 1, date: k(0), start: "19:00", end: "21:00", title: "Портрет · Аня", kind: "Портрет",
                  place: "Патриаршие пруды", client: "Аня", gear: ["85 мм", "Свет"], note: "Тёплый свет, пальто", color: nil),
            Shoot(id: 2, date: k(0), start: "13:40", end: "16:50", title: "Кинокопия для Лехи", kind: "Бэкстейдж",
                  place: "Студия Лофт", client: "", gear: ["35 мм"], note: "", color: nil),
            Shoot(id: 3, date: k(1), start: "17:00", end: "21:00", title: "Клип · Хаски", kind: "Клип",
                  place: "Хлебозавод", client: "Хаски", gear: ["Стаб", "24–70", "Свет ×2", "Петлички ×2", "Аккумулятор ×4"], note: "Взять дым-машину", color: nil,
                  deadline: k(6), editDate: k(2), editStart: "15:00", editEnd: "19:00"),
            Shoot(id: 4, date: k(2), start: "12:00", end: "14:00", title: "Интервью · Марат", kind: "Интервью",
                  place: "Офис ВМ", client: "Марат", gear: ["Вторая камера", "Петлички", "Рекордер"], note: "", color: nil,
                  deadline: k(2)),
            Shoot(id: 5, date: k(5), start: "11:00", end: "18:00", title: "Свадьба · Лиза и Дима", kind: "Свадьба",
                  place: "Усадьба Архангельское", client: "Лиза и Дима", gear: ["24–70", "70–200", "Дрон"], note: "", color: nil),
            Shoot(id: 6, date: k(8), start: "15:20", end: "16:50", title: "Предметка", kind: "Предметка",
                  place: "", client: "", gear: ["Фон", "Свет"], note: "", color: nil),
        ]
        // съёмка через 40 минут — чтобы на снимке был виден Dynamic Island
        let soon = DateUtil.nowMinutes() + 40
        let soonDay = soon < 22 * 60 ? 0 : 1
        let sm = soon < 22 * 60 ? soon : 10 * 60
        shoots.append(Shoot(id: 7, date: k(soonDay), start: DateUtil.hhmm(sm), end: DateUtil.hhmm(sm + 120),
                            title: "Love story · Катя и Миша", kind: "Love story", place: "Нескучный сад",
                            client: "Катя и Миша", gear: ["50 мм", "85 мм", "Отражатель"], note: "", color: nil, venue: "out"))
        shoots[0].venue = "out"
        shoots[2].checked = ["Стаб", "24–70", "Зарядить аккумуляторы"]
        shoots[2].grp = "Хаски"; shoots[3].grp = "ВМ"
        groups = [ShootGroup(name: "Хаски", color: "#FF9F43"), ShootGroup(name: "ВМ", color: "#5DADEC")]
        weather = ["1": Weather(icon: "🌨", word: "снег", temp: -6, feels: -11, wind: 4, rain: 60, hour: "19:00",
                                text: "🌨 -6° (ощущ. -11°) · снег · осадки 60%", kind: "snow", day: false, lo: -9, hi: -5),
                   "7": Weather(icon: "☁️", word: "пасмурно", temp: -4, feels: -8, wind: 3, rain: 10, hour: DateUtil.hhmm(sm),
                                text: "☁️ -4° (ощущ. -8°) · пасмурно", kind: "cloud", day: true, lo: -7, hi: -3)]
        // в пробном режиме пары каждый день — чтобы на снимке всегда было видно наложение со съёмкой
        week = demo ? Dictionary(uniqueKeysWithValues: (1...7).map { (String($0), [2, 3, 4]) })
                    : ["1": [1, 2, 3], "2": [2, 3, 4], "3": [1, 2], "4": [3, 4, 5], "5": [1, 2, 4], "6": [], "7": []]
        lastSync = Date()
        Task { await LiveShoot.sync(shoots, pairsOn: { [weak self] d in self?.pairs(on: d) ?? [] }) }
    }

    // MARK: — сеть

    private static let session: URLSession = {
        let c = URLSessionConfiguration.ephemeral
        c.httpMaximumConnectionsPerHost = 1
        c.timeoutIntervalForRequest = 15
        c.waitsForConnectivity = false
        return URLSession(configuration: c)
    }()

    private func request(_ path: String, method: String = "GET", body: Data? = nil) async throws -> Data {
        var base = server.trimmingCharacters(in: .whitespacesAndNewlines)
        if !base.hasPrefix("http") { base = "https://" + base }
        while base.hasSuffix("/") { base.removeLast() }
        guard let url = URL(string: base + path) else { throw URLError(.badURL) }
        var r = URLRequest(url: url, timeoutInterval: 20)
        r.httpMethod = method
        r.setValue("Bearer \(token.trimmingCharacters(in: .whitespacesAndNewlines))", forHTTPHeaderField: "Authorization")
        if let body {
            r.httpBody = body
            r.setValue("application/json", forHTTPHeaderField: "Content-Type")
        }
        // Каждое обращение — новое соединение: операторы глушат долгие соединения с заграницей после ~16 КБ.
        r.setValue("close", forHTTPHeaderField: "Connection")
        let data: Data, resp: URLResponse
        do {
            (data, resp) = try await Self.session.data(for: r)
        } catch let e as URLError {
            let msg: String
            switch e.code {
            case .timedOut: msg = "Сервер не ответил — мобильная сеть могла не пустить. Показываю сохранённое."
            case .notConnectedToInternet, .networkConnectionLost: msg = "Нет интернета — показываю сохранённое."
            case .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed: msg = "Не достучаться до сервера — проверь адрес."
            default: msg = "Ошибка связи (\(e.code.rawValue)) — показываю сохранённое."
            }
            throw NSError(domain: "semki", code: e.code.rawValue, userInfo: [NSLocalizedDescriptionKey: msg])
        }
        guard let http = resp as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        if http.statusCode == 401 { throw NSError(domain: "semki", code: 401, userInfo: [NSLocalizedDescriptionKey: "Неверный ключ — возьми новый в боте командой /link"]) }
        guard (200..<300).contains(http.statusCode) else {
            throw NSError(domain: "semki", code: http.statusCode, userInfo: [NSLocalizedDescriptionKey: "Сервер ответил \(http.statusCode)"])
        }
        return data
    }

    func refresh(around date: Date? = nil) async {
        guard configured, !demo else { return }
        if let d = date {
            loadedFrom = min(loadedFrom, DateUtil.add(-45, to: d))
            loadedTo = max(loadedTo, DateUtil.add(60, to: d))
        }
        loading = true
        defer { loading = false }
        do {
            let path = "/api/calendar?from=\(DateUtil.key(loadedFrom))&to=\(DateUtil.key(loadedTo))"
            let data = try await request(path)
            let r = try JSONDecoder().decode(CalendarResponse.self, from: data)
            shoots = r.shoots
            pairs = r.pairs
            bells = r.bells
            week = r.week
            if let g = r.gear_park, !g.isEmpty { gearPark = g }
            if let k = r.kinds, !k.isEmpty { kinds = k }
            if let p = r.prep { prep = p }; if let f = r.prep_for { prepFor = f }
            weather = r.weather ?? [:]
            groups = r.groups ?? []
            lastSync = Date()
            error = nil
            saveCache(data)
            await scheduleReminders()
            await reportSignature()
            await LiveShoot.sync(shoots, pairsOn: { [weak self] d in self?.pairs(on: d) ?? [] })
        } catch {
            self.error = error.localizedDescription
        }
    }

    func save(_ draft: ShootDraft, id: Int?) async -> Bool {
        do {
            let body = try JSONEncoder().encode(draft)
            if let id {
                _ = try await request("/api/shoots/\(id)", method: "PATCH", body: body)
            } else {
                _ = try await request("/api/shoots", method: "POST", body: body)
            }
            await refresh()
            return true
        } catch {
            self.error = error.localizedDescription
            return false
        }
    }

    func delete(_ id: Int) async {
        do {
            _ = try await request("/api/shoots/\(id)", method: "DELETE")
            shoots.removeAll { $0.id == id }
            await refresh()
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Сообщаем серверу, когда истекает подпись, — бот напомнит переустановить за сутки.
    private func reportSignature() async {
        guard let until = SharedBox.signedUntil else { return }
        let s = ISO8601DateFormatter().string(from: until)
        guard UserDefaults.standard.string(forKey: "reportedSign") != s,
              let body = try? JSONEncoder().encode(["expires": s]) else { return }
        if (try? await request("/api/resign", method: "PUT", body: body)) != nil {
            UserDefaults.standard.set(s, forKey: "reportedSign")
        }
    }

    func saveGroups(_ items: [ShootGroup]) async {
        groups = items
        guard !demo else { return }
        do {
            _ = try await request("/api/groups", method: "PUT", body: try JSONEncoder().encode(GroupsBody(items: items)))
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Съёмки группы — для экрана группы.
    func shoots(inGroup g: String) -> [Shoot] {
        shoots.filter { $0.grp == g }.sorted { ($0.date, $0.start ?? "") < ($1.date, $1.start ?? "") }
    }

    func savePrep(_ items: [String], links: [String: [String]]) async {
        prep = items
        prepFor = links.filter { items.contains($0.key) && !$0.value.isEmpty }
        guard !demo else { return }
        do {
            _ = try await request("/api/prep", method: "PUT",
                                  body: try JSONEncoder().encode(PrepBody(items: items, links: prepFor)))
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Пункты подготовки, нужные этой съёмке: без привязки — всегда, с привязкой — если берёшь эту технику.
    func prepItems(_ s: Shoot) -> [String] {
        let taken = Set(s.gear.map { Qty.name($0).lowercased() })
        return prep.filter { p in
            guard let need = prepFor[p], !need.isEmpty else { return true }
            return need.contains { taken.contains($0.lowercased()) }
        }
    }

    /// Сборы на съёмку: сначала техника этой съёмки (с количеством), потом нужная ей подготовка.
    func checklist(_ s: Shoot) -> [String] {
        var out: [String] = []
        for x in s.gear + prepItems(s) where !out.contains(x) { out.append(x) }
        return out
    }

    func checkedCount(_ s: Shoot) -> (done: Int, all: Int) {
        let items = checklist(s), done = Set(s.checked ?? [])
        return (items.filter { done.contains($0) }.count, items.count)
    }

    /// Отметить / снять галочку. Сразу на экране, потом на сервере.
    func toggleCheck(_ item: String, in s: Shoot) async {
        guard let i = shoots.firstIndex(where: { $0.id == s.id }) else { return }
        var done = shoots[i].checked ?? []
        if let j = done.firstIndex(of: item) { done.remove(at: j) } else { done.append(item) }
        shoots[i].checked = done
        guard !demo else { return }
        do {
            _ = try await request("/api/shoots/\(s.id)", method: "PATCH", body: try JSONEncoder().encode(CheckedBody(checked: done)))
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Ближайшие съёмки, к которым пора собираться: сегодня (ещё не началась) и завтра.
    var upcomingPrep: [Shoot] {
        let today = DateUtil.today(), now = DateUtil.nowMinutes()
        return (shoots(on: today).filter { ($0.startMin ?? 24 * 60) > now } + shoots(on: DateUtil.add(1, to: today)))
            .filter { !checklist($0).isEmpty }
    }

    /// Одна плашка на главном: ближайшая несобранная съёмка, а если всё собрано — ближайшая.
    var prepFocus: Shoot? {
        let list = upcomingPrep
        return list.first { let c = checkedCount($0); return c.done < c.all } ?? list.first
    }

    func saveKinds(_ items: [String]) async {
        kinds = items
        guard !demo else { return }
        do {
            _ = try await request("/api/kinds", method: "PUT", body: try JSONEncoder().encode(GearBody(items: items)))
        } catch {
            self.error = error.localizedDescription
        }
    }

    /// Прогноз для ещё не сохранённой уличной съёмки (в редакторе).
    func forecast(day: Date, start: String?, place: String) async -> Weather? {
        if demo { return Weather(icon: "🌨", word: "снег", temp: -6, feels: -11, wind: 4, rain: 60, hour: start ?? "12:00",
                                 text: "🌨 -6° (ощущ. -11°) · снег · осадки 60%") }
        var q = URLComponents()
        q.queryItems = [URLQueryItem(name: "day", value: DateUtil.key(day)), URLQueryItem(name: "place", value: place)]
        if let start { q.queryItems?.append(URLQueryItem(name: "start", value: start)) }
        guard let data = try? await request("/api/weather?" + (q.percentEncodedQuery ?? "")),
              let r = try? JSONDecoder().decode(WeatherBody.self, from: data) else { return nil }
        return r.weather
    }

    func weather(for s: Shoot) -> Weather? { s.outdoor ? weather[String(s.id)] : nil }

    func saveGear(_ items: [String]) async {
        gearPark = items
        guard !demo else { return }
        do {
            _ = try await request("/api/gear", method: "PUT", body: try JSONEncoder().encode(GearBody(items: items)))
            await refresh()
        } catch {
            self.error = error.localizedDescription
        }
    }

    func saveSchedule(week newWeek: [String: [Int]]) async {
        do {
            let body = try JSONEncoder().encode(ScheduleBody(bells: bells, week: newWeek))
            _ = try await request("/api/schedule", method: "PUT", body: body)
            await refresh()
        } catch {
            self.error = error.localizedDescription
        }
    }

    // MARK: — выборки

    func shoots(on d: Date) -> [Shoot] {
        let k = DateUtil.key(d)
        return shoots.filter { $0.date == k }.sorted { ($0.startMin ?? -1) < ($1.startMin ?? -1) }
    }

    /// Монтаж в этот день.
    func edits(on d: Date) -> [Shoot] {
        let k = DateUtil.key(d)
        return shoots.filter { $0.editDate == k }.sorted { ($0.editStartMin ?? -1) < ($1.editStartMin ?? -1) }
    }

    /// Что сдавать в этот день.
    func deadlines(on d: Date) -> [Shoot] {
        let k = DateUtil.key(d)
        return shoots.filter { $0.deadline == k }
    }

    func pairs(on d: Date) -> [Pair] {
        if let p = pairs[DateUtil.key(d)] { return p }
        // вне загруженного периода считаем по недельному расписанию
        let wd = DateUtil.cal.component(.weekday, from: d)       // 1 = вс
        let iso = wd == 1 ? 7 : wd - 1
        return (week[String(iso)] ?? []).sorted().compactMap { n in
            guard n >= 1, n <= bells.count, bells[n - 1].count == 2 else { return nil }
            return Pair(n: n, start: bells[n - 1][0], end: bells[n - 1][1])
        }
    }

    func conflicts(_ s: Shoot) -> [Pair] {
        guard let a = s.startMin, let b = s.endMin else { return [] }
        return pairs(on: s.day).filter { a < $0.endMin && $0.startMin < b }
    }

    func shoots(from a: Date, to b: Date) -> [Shoot] {
        let ka = DateUtil.key(a), kb = DateUtil.key(b)
        return shoots.filter { $0.date >= ka && $0.date <= kb }
            .sorted { ($0.date, $0.startMin ?? -1) < ($1.date, $1.startMin ?? -1) }
    }

    /// Свободные окна дня между 9:00 и 23:00 длиной от 40 минут.
    func freeWindows(on d: Date) -> [(Int, Int)] {
        var busy = pairs(on: d).map { ($0.startMin, $0.endMin) }
        busy += shoots(on: d).compactMap { s in s.startMin.map { ($0, s.endMin ?? $0 + 120) } }
        busy += edits(on: d).compactMap { s in s.editStartMin.map { ($0, s.editEndMin ?? $0 + 180) } }
        busy.sort { $0.0 < $1.0 }
        var cur = 9 * 60
        if DateUtil.isToday(d) { cur = max(cur, DateUtil.nowMinutes()) }
        var out: [(Int, Int)] = []
        for (a, b) in busy {
            if a - cur >= 40 { out.append((cur, a)) }
            cur = max(cur, b)
        }
        if 23 * 60 - cur >= 40 { out.append((cur, 23 * 60)) }
        return out
    }

    // MARK: — кэш

    private var cacheURL: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("calendar.json")
    }

    private func saveCache(_ data: Data) {
        try? data.write(to: cacheURL)
        SharedBox.store(calendar: data, server: server, token: token)
        WidgetCenter.shared.reloadAllTimelines()
    }

    private func loadCache() {
        guard let data = try? Data(contentsOf: cacheURL),
              let r = try? JSONDecoder().decode(CalendarResponse.self, from: data) else { return }
        shoots = r.shoots; pairs = r.pairs; bells = r.bells; week = r.week
        if let g = r.gear_park, !g.isEmpty { gearPark = g }
        if let k = r.kinds, !k.isEmpty { kinds = k }
        if let p = r.prep { prep = p }; if let f = r.prep_for { prepFor = f }
        weather = r.weather ?? [:]
        groups = r.groups ?? []
    }

    // MARK: — напоминания (локальные, без серверов Эпл)

    func requestNotifications() async {
        if demo { return }
        _ = try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])
    }

    private func scheduleReminders() async {
        if demo { return }
        let c = UNUserNotificationCenter.current()
        c.removeAllPendingNotificationRequests()
        let now = Date()
        for s in shoots {
            guard let m = s.startMin else { continue }
            var comps = DateUtil.cal.dateComponents([.year, .month, .day], from: s.day)
            comps.hour = m / 60; comps.minute = m % 60
            guard let start = DateUtil.cal.date(from: comps) else { continue }
            // накануне в 19:00 — собрать вещи
            var pc = DateUtil.cal.dateComponents([.year, .month, .day], from: DateUtil.add(-1, to: s.day))
            pc.hour = 19
            if let fire = DateUtil.cal.date(from: pc), fire > now, fire < now.addingTimeInterval(30 * 86400) {
                let items = checklist(s)
                let content = UNMutableNotificationContent()
                content.title = "🎒 Сборы на завтра: \(s.title)"
                content.body = (s.gear.isEmpty ? "" : "Взять: " + s.gear.joined(separator: ", ") + "\n")
                    + "Всего пунктов: \(items.count). Открой съёмку и отмечай, что готово."
                content.sound = .default
                let fc = DateUtil.cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                try? await c.add(UNNotificationRequest(identifier: "prep\(s.id)", content: content,
                                                       trigger: UNCalendarNotificationTrigger(dateMatching: fc, repeats: false)))
            }
            var marks: [(Int, String)] = []
            if Prefs.flag("remind2h") { marks.append((-2 * 3600, "через 2 часа")) }
            if Prefs.flag("remindDay") { marks.append((-24 * 3600, "завтра")) }
            for (offset, label) in marks {
                let fire = start.addingTimeInterval(TimeInterval(offset))
                guard fire > now, fire < now.addingTimeInterval(30 * 86400) else { continue }
                let content = UNMutableNotificationContent()
                content.title = "📷 \(s.title) — \(label)"
                var body = "\(s.start ?? "")"
                if !s.place.isEmpty { body += " · \(s.place)" }
                if !s.gear.isEmpty { body += "\nВзять: " + s.gear.joined(separator: ", ") }
                content.body = body
                content.sound = .default
                let fc = DateUtil.cal.dateComponents([.year, .month, .day, .hour, .minute], from: fire)
                let trig = UNCalendarNotificationTrigger(dateMatching: fc, repeats: false)
                try? await c.add(UNNotificationRequest(identifier: "s\(s.id)\(offset)", content: content, trigger: trig))
            }
        }
    }
}
