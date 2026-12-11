import SwiftUI

/// Обзор: живой статус («идёт съёмка» / «до съёмки»), месяц в стекле и съёмки выбранного дня.
struct HomeScreen: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    @State private var month = DateUtil.today()
    @State private var edit: EditTarget?

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background
                ScrollView {
                    VStack(spacing: 18) {
                        Greeting()
                        StatusPanel()
                        MonthCard(month: $month, selected: $nav.selected)
                        dayList
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 120)
                }
                .scrollIndicators(.hidden)
                .refreshable { await store.refresh(around: month) }
            }
            .navigationTitle("Календарь")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        edit = EditTarget(shoot: nil, date: nav.selected, start: nil)
                    } label: { Image(systemName: "plus") }
                }
            }
            .sheet(item: $edit) { t in ShootEditor(target: t).environmentObject(store) }
            .onChange(of: month) { _, d in Task { await store.refresh(around: d) } }
            .onReceive(NotificationCenter.default.publisher(for: .openNewShoot)) { _ in openNewIfAsked() }
            .onAppear {
                openNewIfAsked()
                // для снимков экрана: -openEditor YES открывает карточку съёмки
                if UserDefaults.standard.bool(forKey: "openEditor"), let s = store.shoots.first(where: { $0.id == 3 }) {
                    edit = EditTarget(shoot: s, date: s.day)
                }
            }
        }
    }

    private func openNewIfAsked() {
        guard UserDefaults.standard.bool(forKey: "openNew") else { return }
        UserDefaults.standard.set(false, forKey: "openNew")
        nav.tab = 2
        edit = EditTarget(shoot: nil, date: nav.selected, start: nil)
    }

    private var dayList: some View {
        let d = nav.selected
        let ss = store.shoots(on: d)
        let ps = store.pairs(on: d)
        return VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(DateUtil.isToday(d) ? "Сегодня" : DateUtil.fmt("EEEE, d MMMM", d).capitalized)
                    .font(.title3)
                Spacer()
                if !ps.isEmpty {
                    Text("пары \(ps.first!.start)–\(ps.last!.end)")
                        .font(.footnote.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 4)

            if ss.isEmpty {
                VStack(alignment: .leading, spacing: 10) {
                    Text("Съёмок нет").font(.title3).foregroundStyle(.secondary)
                    let w = store.freeWindows(on: d)
                    if !w.isEmpty {
                        FlowLayout(spacing: 6) {
                            ForEach(w, id: \.0) { win in
                                Button("\(DateUtil.hhmm(win.0))–\(DateUtil.hhmm(win.1))") {
                                    edit = EditTarget(shoot: nil, date: d, start: win.0)
                                }
                                .buttonStyle(.glass)
                                .font(.footnote)
                            }
                        }
                        Text("Свободные окна — нажми, чтобы поставить съёмку")
                            .font(.caption).foregroundStyle(.tertiary)
                    }
                }
                .padding(18)
                .frame(maxWidth: .infinity, alignment: .leading)
                .glassEffect(.regular.tint(Theme.teal.opacity(0.12)), in: .rect(cornerRadius: 28))
            } else {
                GlassEffectContainer(spacing: 10) {
                    VStack(spacing: 10) {
                        ForEach(ss) { s in
                            AppointmentCard(shoot: s, conflicts: store.conflicts(s))
                                .onTapGesture { edit = EditTarget(shoot: s, date: d) }
                        }
                    }
                }
            }
        }
    }
}

/// Карточка съёмки как «встреча» во втором референсе: название крупно, плашка длительности, время справа.
struct AppointmentCard: View {
    let shoot: Shoot
    var conflicts: [Pair]
    @EnvironmentObject var store: Store

    var body: some View {
        let c = Theme.color(for: shoot)
        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .top) {
                Text(shoot.title)
                    .font(.title3)
                    .lineLimit(2)
                Spacer(minLength: 8)
                if let a = shoot.startMin, let b = shoot.endMin {
                    Pill(text: duration(b - a), color: .white.opacity(0.9))
                } else {
                    Pill(text: "весь день", color: .white.opacity(0.9))
                }
            }
            HStack(alignment: .bottom) {
                VStack(alignment: .leading, spacing: 3) {
                    if !shoot.kind.isEmpty {
                        Text(shoot.kind).font(.subheadline).foregroundStyle(c)
                    }
                    if !shoot.place.isEmpty {
                        Label(shoot.place, systemImage: "mappin").font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    if let w = store.weather(for: shoot) {
                        Text(w.text).font(.caption.weight(.medium)).lineLimit(1)
                    }
                    if let g = shoot.grp, !g.isEmpty {
                        Label(g, systemImage: "folder.fill").font(.caption2.weight(.medium)).foregroundStyle(c)
                    }
                    if !shoot.gear.isEmpty {
                        Label(shoot.gear.joined(separator: " · "), systemImage: "bag")
                            .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                    }
                    if !conflicts.isEmpty {
                        Label("на " + conflicts.map { "\($0.n)" }.joined(separator: ", ") + " паре",
                              systemImage: "exclamationmark.triangle.fill")
                            .font(.caption.weight(.medium)).foregroundStyle(Theme.amber)
                    }
                }
                Spacer()
                if let s = shoot.start {
                    Text(shoot.end.map { "\(s)–\($0)" } ?? s)
                        .font(.title3.monospacedDigit())
                }
            }
        }
        .padding(18)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular.tint(c.opacity(0.14)).interactive(), in: .rect(cornerRadius: 28))
    }

    private func duration(_ m: Int) -> String {
        if m % 60 == 0 { return "\(m / 60) ч" }
        if m < 60 { return "\(m) мин" }
        return "\(m / 60) ч \(m % 60) мин"
    }
}

/// Верхняя панель как в первом референсе: плашка-статус и крупный тонкий таймер.
/// Приветствие Славе — новое при каждом входе в приложение.
struct Greeting: View {
    @Environment(\.scenePhase) private var phase
    @State private var text = ""

    static func variants(hour: Int) -> [String] {
        let byTime: [String]
        switch hour {
        case 5..<12: byTime = ["Доброе утро, Слава ☀️", "Утро, Слава. Кофе и в кадр ☕️", "С добрым утром, Слава!"]
        case 12..<18: byTime = ["Добрый день, Слава", "Хорошего дня, Слава 🎬", "Слава, день в самом разгаре"]
        case 18..<23: byTime = ["Добрый вечер, Слава 🌙", "Вечер, Слава. Самый мягкий свет", "Слава, вечерний режим включён"]
        default: byTime = ["Доброй ночи, Слава 🌌", "Слава, ночью лучшие идеи", "Не спится, Слава?"]
        }
        return byTime + [
            "Привет, Слава!",
            "Здорово, Слава 👋",
            "Слава, рад тебя видеть",
            "С возвращением, Слава",
            "Слава, что снимаем? 📷",
            "Йо, Слава!",
            "Мотор, Слава! 🎥",
            "Слава, кадр ждёт",
            "Хэй, Слава ✌️",
            "Слава, свет выставлен",
            "Салют, Слава!",
            "Слава в эфире ✨",
        ]
    }

    var body: some View {
        Text(text)
            .font(.system(size: 30, weight: .semibold, design: .rounded))
            .lineLimit(2)
            .minimumScaleFactor(0.7)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.top, 4)
            .contentTransition(.opacity)
            .onAppear { if text.isEmpty { pick() } }
            .onChange(of: phase) { _, p in if p == .active { withAnimation(.easeInOut) { pick() } } }
    }

    /// случайный вариант, но не тот же, что в прошлый раз
    private func pick() {
        let all = Self.variants(hour: DateUtil.cal.component(.hour, from: Date()))
        let last = UserDefaults.standard.string(forKey: "lastGreeting")
        let next = all.filter { $0 != last }.randomElement() ?? all[0]
        UserDefaults.standard.set(next, forKey: "lastGreeting")
        text = next
    }
}

struct StatusPanel: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tl in
            let st = status(at: tl.date)
            if let st {
                VStack(spacing: 6) {
                    Pill(text: st.pill, color: st.live ? Theme.accent : .white.opacity(0.85))
                        .padding(.bottom, 4)
                    Text(st.timer)
                        .font(.system(size: 50, weight: .thin).monospacedDigit())
                        .contentTransition(.numericText())
                        .frame(maxWidth: .infinity, alignment: .center)
                    Text(st.title).font(.subheadline).foregroundStyle(.secondary).lineLimit(1)
                }
                .multilineTextAlignment(.center)
                .frame(maxWidth: .infinity)
                .overlay(alignment: .topTrailing) {
                    Button {
                        nav.selected = st.shoot.day
                        nav.tab = 0
                    } label: {
                        Image(systemName: "arrow.up.right")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.black.opacity(0.8))
                            .frame(width: 36, height: 36)
                            .background(Theme.amber, in: .circle)
                    }
                }
                .padding(20)
                .glassEffect(.regular.tint(Theme.teal.opacity(0.18)), in: .rect(cornerRadius: 34))
            }
        }
    }

    private struct St { let pill: String; let timer: String; let title: String; let live: Bool; let shoot: Shoot }

    private func status(at now: Date) -> St? {
        let cal = DateUtil.cal
        func at(_ s: Shoot, _ m: Int) -> Date {
            var c = cal.dateComponents([.year, .month, .day], from: s.day)
            c.hour = m / 60; c.minute = m % 60
            return cal.date(from: c) ?? s.day
        }
        let upcoming = store.shoots(from: DateUtil.add(-1, to: DateUtil.today()), to: DateUtil.add(30, to: DateUtil.today()))
            .filter { $0.startMin != nil }
        for s in upcoming {
            let a = at(s, s.startMin!), b = at(s, s.endMin ?? s.startMin! + 120)
            if now >= a && now < b {
                return St(pill: "Идёт съёмка", timer: clock(b.timeIntervalSince(now)), title: "\(s.title) · до конца", live: true, shoot: s)
            }
            if a > now {
                return St(pill: "Следующая съёмка", timer: clock(a.timeIntervalSince(now)), title: s.title, live: false, shoot: s)
            }
        }
        return nil
    }

    private func clock(_ t: TimeInterval) -> String {
        let s = Int(t)
        if s >= 48 * 3600 {
            let d = s / 86400
            let w = (d % 10 == 1 && d % 100 != 11) ? "день" : ((2...4).contains(d % 10) && !(12...14).contains(d % 100) ? "дня" : "дней")
            return "\(d) \(w)"
        }
        return String(format: "%02d:%02d:%02d", s / 3600, (s % 3600) / 60, s % 60)
    }
}

/// Месяц в стеклянной карточке, выбранный день обведён кружком.
struct MonthCard: View {
    @EnvironmentObject var store: Store
    @Binding var month: Date
    @Binding var selected: Date

    var body: some View {
        let grid = DateUtil.monthGrid(month)
        let m = DateUtil.cal.component(.month, from: month)
        VStack(alignment: .leading, spacing: 14) {
            HStack {
                Text(DateUtil.fmt("LLLL yyyy", month).capitalized).font(.title3)
                Spacer()
                Button { shift(-1) } label: { Image(systemName: "chevron.left") }
                    .buttonStyle(.plain).padding(.horizontal, 8)
                Button { shift(1) } label: { Image(systemName: "chevron.right") }
                    .buttonStyle(.plain).padding(.horizontal, 8)
            }
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 0), count: 7), spacing: 8) {
                ForEach(["П", "В", "С", "Ч", "П", "С", "В"].indices, id: \.self) { i in
                    Text(["П", "В", "С", "Ч", "П", "С", "В"][i])
                        .font(.caption2).foregroundStyle(.tertiary)
                }
                ForEach(grid, id: \.self) { d in
                    let inMonth = DateUtil.cal.component(.month, from: d) == m
                    let sel = DateUtil.isSameDay(d, selected)
                    let ss = store.shoots(on: d)
                    let hasPairs = !store.pairs(on: d).isEmpty
                    VStack(spacing: 3) {
                        Text(DateUtil.fmt("d", d))
                            .font(.callout.monospacedDigit())
                            .foregroundStyle(DateUtil.isToday(d) ? Theme.accent : (inMonth ? .primary : Color.secondary.opacity(0.4)))
                            .frame(width: 36, height: 36)
                            .background {
                                if sel {
                                    Circle().strokeBorder(.white.opacity(0.85), lineWidth: 1)
                                } else if !ss.isEmpty {
                                    Circle().fill(.white.opacity(0.10))
                                }
                            }
                        HStack(spacing: 2) {
                            ForEach(ss.prefix(3)) { s in
                                Circle().fill(Theme.color(for: s)).frame(width: 4, height: 4)
                            }
                            if ss.isEmpty && hasPairs && inMonth {
                                Capsule().fill(.white.opacity(0.25)).frame(width: 8, height: 2)
                            }
                        }
                        .frame(height: 4)
                    }
                    .contentShape(Rectangle())
                    .onTapGesture { withAnimation(.snappy) { selected = d } }
                }
            }
        }
        .padding(18)
        .glassEffect(.regular.tint(.white.opacity(0.04)), in: .rect(cornerRadius: 30))
        .sensoryFeedback(.selection, trigger: selected) { _, _ in Prefs.flag("haptics") }
        .gesture(DragGesture(minimumDistance: 30).onEnded { v in
            if v.translation.width < -40 { shift(1) } else if v.translation.width > 40 { shift(-1) }
        })
    }

    private func shift(_ n: Int) {
        withAnimation(.snappy) { month = DateUtil.cal.date(byAdding: .month, value: n, to: month)! }
    }
}
