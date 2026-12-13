import SwiftUI

/// Обзор: живой статус («идёт съёмка» / «до съёмки»), месяц в стекле и съёмки выбранного дня.
struct HomeScreen: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    @State private var showMonth = false
    @State private var month = DateUtil.today()
    @State private var edit: EditTarget?

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background
                ScrollView {
                    VStack(spacing: 12) {
                        DateCover { month = nav.selected; showMonth = true }
                        SphereStrip()
                        StatusPanel()
                        dayList
                        if let s = store.prepFocus {
                            PrepBanner(shoot: s).onTapGesture { edit = EditTarget(shoot: s, date: s.day) }
                        }
                    }
                    .padding(.horizontal, 16)
                    .padding(.top, 8)
                    .padding(.bottom, 120)
                }
                .scrollIndicators(.hidden)
                .refreshable { await store.refresh(around: nav.selected) }
            }
            .toolbar(.hidden, for: .navigationBar)
            .sheet(isPresented: $showMonth) {
                VStack {
                    MonthCard(month: $month, selected: $nav.selected)
                    Button("Готово") { showMonth = false }.buttonStyle(.borderedProminent)
                }.padding().presentationDetents([.height(560), .large])
                .presentationDragIndicator(.visible)
            }
            .onChange(of: nav.selected) { _, d in
                showMonth = false
                month = d
            }
            .sheet(item: $edit) { t in ShootSheet(target: t).environmentObject(store) }
            .onChange(of: month) { _, d in Task { await store.refresh(around: d) } }
            .onReceive(NotificationCenter.default.publisher(for: .openNewShoot)) { _ in openNewIfAsked() }
            .onAppear {
                if UserDefaults.standard.bool(forKey: "openShoot"), edit == nil,
                   let s = store.shoots.first(where: { $0.venue == "out" }) ?? store.shoots.first {
                    edit = EditTarget(shoot: s, date: s.day)
                }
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

        return VStack(alignment: .leading, spacing: 10) {
            DayTotals()
            Masthead(title: "План дня", code: DateUtil.fmt("d MMMM", d))
            ForEach(store.deadlines(on: d)) { s in
                DeadlineBadge(shoot: s).onTapGesture { edit = EditTarget(shoot: s, date: s.day) }
            }
            ForEach(store.edits(on: d)) { s in
                EditCard(shoot: s).onTapGesture { edit = EditTarget(shoot: s, date: s.day) }
            }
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
                .aurora(Theme.teal, radius: 31)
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

/// Плашка «сборы» на главном: ближайшая съёмка и сколько уже собрано.
struct PrepBanner: View {
    let shoot: Shoot
    @EnvironmentObject var store: Store

    var body: some View {
        let c = store.checkedCount(shoot)
        let ready = c.done == c.all
        HStack(spacing: 14) {
            ZStack {
                Circle().stroke(.white.opacity(0.15), lineWidth: 4)
                Circle().trim(from: 0, to: CGFloat(c.done) / CGFloat(max(c.all, 1)))
                    .stroke(Theme.accent, style: StrokeStyle(lineWidth: 4, lineCap: .round))
                    .rotationEffect(.degrees(-90))
                Image(systemName: ready ? "checkmark" : "bag.fill").font(.callout.weight(.semibold))
                    .foregroundStyle(Theme.accent)
            }
            .frame(width: 40, height: 40)
            VStack(alignment: .leading, spacing: 2) {
                Text((DateUtil.isToday(shoot.day) ? "Сегодня" : "Завтра") + (shoot.start.map { " в \($0)" } ?? "") + " · сборы")
                    .font(.caption.weight(.semibold)).foregroundStyle(.secondary)
                Text(shoot.title).font(.headline).lineLimit(1)
            }
            Spacer()
            Text(ready ? "готово" : "\(c.done) из \(c.all)")
                .font(.subheadline.monospacedDigit().weight(.semibold))
                .foregroundStyle(ready ? Theme.accent : .primary)
            Image(systemName: "chevron.right").foregroundStyle(.tertiary)
        }
        .padding(16)
        .contentShape(.rect)
        .bloom(.plum, 30)
    }
}

/// Карточка съёмки как «встреча» во втором референсе: название крупно, плашка длительности, время справа.
struct AppointmentCard: View {
    let shoot: Shoot
    var conflicts: [Pair]
    @EnvironmentObject var store: Store

    var body: some View {
        // в списке — только название и время; всё остальное по нажатию
        let c = Theme.color(for: shoot)
        HStack(alignment: .top, spacing: 12) {
            VStack(alignment: .leading, spacing: 5) {
                Text(shoot.start ?? "День").font(.system(.headline, design: .monospaced))
                if let end = shoot.end { Text(end).font(.system(.caption, design: .monospaced)).foregroundStyle(.secondary) }
            }.frame(width: 61, alignment: .leading)
            Rectangle().fill(c).frame(width: 5, height: 46)
            VStack(alignment: .leading, spacing: 4) {
                Text(shoot.title).font(.title3.bold()).lineLimit(2)
                if !shoot.place.isEmpty { Text(shoot.place).font(.footnote).foregroundStyle(.secondary).lineLimit(1) }
                if !conflicts.isEmpty { Label("Во время пары", systemImage: "graduationcap").foregroundStyle(Theme.accent).font(.caption) }
            }
            Spacer(minLength: 0)
            Image(systemName: "arrow.up.right").font(.caption)
        }.padding(16).aurora(c, radius: 26, power: 0.47)
    }

    private func duration(_ m: Int) -> String {
        if m % 60 == 0 { return "\(m / 60) ч" }
        if m < 60 { return "\(m) мин" }
        return "\(m / 60) ч \(m % 60) мин"
    }
}

/// Верхняя панель как в первом референсе: плашка-статус и крупный тонкий таймер.
struct StatusPanel: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1)) { tl in
            let st = status(at: tl.date)
            if let st {
                Button {
                    nav.selected = st.shoot.day
                    nav.tab = 0
                } label: {
                    VStack(alignment: .leading, spacing: 9) {
                        HStack {
                            Text(st.pill).font(.subheadline)
                            Spacer()
                            Image(systemName: "arrow.up.right").font(.footnote)
                        }.foregroundStyle(.white.opacity(0.85))
                        Text(st.title).font(.system(size: 27, weight: .regular)).tracking(-0.8)
                            .lineLimit(2).minimumScaleFactor(0.75)
                        Text(DateUtil.fmt("d MMMM", st.shoot.day) + "  ·  " + (st.shoot.start ?? ""))
                            .font(.subheadline).foregroundStyle(.white.opacity(0.85))
                        MatrixClock(value: st.timer).frame(maxWidth: 244).padding(.top, 8)
                            .frame(maxWidth: .infinity)
                    }.foregroundStyle(.white).padding(.horizontal, 24)
                        .padding(.top, 21).padding(.bottom, 36)
                        .bloom(st.live ? .plum : .twilight, 42)
                }.buttonStyle(.plain)
            } else {
                Button { nav.tab = 0 } label: {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Расписание").font(.subheadline)
                        Text(DateUtil.fmt("EEEE, d MMMM", nav.selected).capitalized)
                            .font(.system(size: 27, weight: .regular))
                        Label("Открыть день", systemImage: "arrow.up.right").font(.subheadline)
                    }.frame(maxWidth: .infinity, alignment: .leading).padding(25).padding(.bottom, 25).bloom(.twilight, 42)
                }.buttonStyle(.plain)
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
                Text(DateUtil.fmt("LLLL yyyy", month).capitalized).font(.title2.weight(.medium))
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
                            .foregroundStyle(sel ? Color.black : (DateUtil.isToday(d) ? Theme.accent : (inMonth ? Color.primary : Color.secondary.opacity(0.4))))
                            .frame(width: 36, height: 36)
                            .background {
                                if sel {
                                    Orbit(hue: Theme.accent)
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
        .aurora(Theme.teal, radius: 32, power: 0.25)
        .sensoryFeedback(.selection, trigger: selected) { _, _ in Prefs.flag("haptics") }
        .gesture(DragGesture(minimumDistance: 30).onEnded { v in
            if v.translation.width < -40 { shift(1) } else if v.translation.width > 40 { shift(-1) }
        })
    }

    private func shift(_ n: Int) {
        withAnimation(.snappy) { month = DateUtil.cal.date(byAdding: .month, value: n, to: month)! }
    }
}
