import SwiftUI

struct EditTarget: Identifiable {
    let id = UUID()
    var shoot: Shoot?
    var date: Date
    var start: Int?
}

struct DayScreen: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    @State private var edit: EditTarget?
    /// ширина колонки событий (всё, что правее подписей часов)
    @State private var laneW: CGFloat = 300

    private let startHour = Prefs.dayFrom
    private let endHour = Prefs.dayTo
    private let hourH: CGFloat = 68

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background
                VStack(spacing: 0) {
                    WeekStrip(selected: $nav.selected)
                        .padding(.horizontal)
                        .padding(.bottom, 8)
                    ScrollViewReader { proxy in
                        ScrollView {
                            timeline
                                .padding(.horizontal)
                                .padding(.bottom, 120)
                        }
                        .refreshable { await store.refresh(around: nav.selected) }
                        .onAppear { scrollToNow(proxy) }
                        .onChange(of: nav.selected) { _, _ in scrollToNow(proxy) }
                    }
                }
            }
            .navigationTitle(DateUtil.fmt("EEEE, d MMMM", nav.selected).capitalized)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if !DateUtil.isToday(nav.selected) {
                        Button("Сегодня") { withAnimation(.snappy) { nav.selected = DateUtil.today() } }
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        edit = EditTarget(shoot: nil, date: nav.selected, start: nil)
                    } label: { Image(systemName: "plus") }
                    .buttonStyle(.glassProminent)
                }
            }
            .sheet(item: $edit) { t in
                ShootSheet(target: t).environmentObject(store)
            }
            .onChange(of: nav.selected) { _, d in
                Task { await store.refresh(around: d) }
            }
        }
    }

    /// Раскладка пересечений как в Календаре Эпл: что идёт одновременно — ровными колонками рядом,
    /// без наездов и сдвигов. Ключ → (колонка, сколько колонок в этой группе).
    static func lanes(_ items: [(key: String, a: Int, b: Int)]) -> [String: (col: Int, cols: Int)] {
        var out: [String: (col: Int, cols: Int)] = [:]
        let sorted = items.sorted { ($0.a, $0.b) < ($1.a, $1.b) }
        var group: [(key: String, col: Int)] = []
        var colEnds: [Int] = []
        var groupEnd = Int.min
        func flush() {
            for g in group { out[g.key] = (g.col, colEnds.count) }
            group = []; colEnds = []
        }
        for it in sorted {
            if it.a >= groupEnd { flush(); groupEnd = Int.min }
            let col = colEnds.firstIndex { $0 <= it.a } ?? colEnds.count
            if col == colEnds.count { colEnds.append(it.b) } else { colEnds[col] = it.b }
            group.append((it.key, col))
            groupEnd = max(groupEnd, it.b)
        }
        flush()
        return out
    }

    private func board(d: Date, pairs: [Pair], timed: [Shoot], free: [(Int, Int)], edits: [Shoot]) -> some View {
        let lane = laneMap(pairs: pairs, timed: timed, edits: edits)
        return ZStack(alignment: .topLeading) {
            // сетка часов
            VStack(spacing: 0) {
                ForEach(startHour..<endHour, id: \.self) { h in
                    HStack(alignment: .top, spacing: 8) {
                        Text(String(format: "%02d:00", h))
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.secondary)
                            .frame(width: 40, alignment: .trailing)
                            .offset(y: -6)
                        Rectangle().fill(.white.opacity(0.08)).frame(height: 0.5)
                            .onGeometryChange(for: CGFloat.self) { $0.size.width } action: { if h == startHour { laneW = $0 } }
                    }
                    .frame(height: hourH, alignment: .top)
                    .id("h\(h)")
                }
            }
            // свободные окна — нажми, чтобы поставить съёмку
            ForEach(Array(free.enumerated()), id: \.offset) { _, w in
                let h = y(w.1) - y(w.0)
                RoundedRectangle(cornerRadius: 14)
                    .strokeBorder(.white.opacity(0.18), style: StrokeStyle(lineWidth: 1, dash: [5, 5]))
                    .overlay(alignment: .topLeading) {
                        Label("свободно \(DateUtil.hhmm(w.0))–\(DateUtil.hhmm(w.1))", systemImage: "plus")
                            .font(.caption2)
                            .foregroundStyle(.white.opacity(0.45))
                            .padding(8)
                    }
                    .frame(height: max(h - 4, 24))
                    .padding(.leading, 48)
                    .offset(y: y(w.0) + 2)
                    .contentShape(Rectangle())
                    .onTapGesture { edit = EditTarget(shoot: nil, date: d, start: w.0) }
            }
            // пары
            ForEach(pairs, id: \.n) { p in
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("\(p.n) пара").font(.subheadline.weight(.semibold))
                        Text("\(p.start)–\(p.end)").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                    Spacer(minLength: 0)
                    if (lane["p\(p.n)"]?.cols ?? 1) == 1 {
                        Image(systemName: "graduationcap.fill").foregroundStyle(.secondary)
                    }
                }
                .padding(.horizontal, 12)
                .frame(width: colW(lane["p\(p.n)"]), height: y(p.endMin) - y(p.startMin) - 4)
                .aurora(Theme.pair, radius: 17, power: 0.48)
                .offset(x: colX(lane["p\(p.n)"]), y: y(p.startMin) + 2)
            }
            // съёмки
            ForEach(timed) { s in
                let a = s.startMin ?? 0, b = s.endMin ?? a + 120
                let l = lane["s\(s.id)"]
                TimelineShoot(shoot: s, compact: (b - a) < 90, conflicts: store.conflicts(s), narrow: (l?.cols ?? 1) > 1)
                    .frame(width: colW(l), height: max(y(b) - y(a) - 4, 40))
                    .contentShape(.rect(cornerRadius: 14))
                    .onTapGesture { edit = EditTarget(shoot: s, date: d) }
                    .offset(x: colX(l), y: y(a) + 2)
            }
            // монтаж
            ForEach(edits.filter { $0.editStartMin != nil }) { s in
                let a = s.editStartMin ?? 0, b = s.editEndMin ?? a + 180
                EditCard(shoot: s)
                    .frame(width: colW(lane["e\(s.id)"]), height: max(y(b) - y(a) - 4, 40), alignment: .top)
                    .offset(x: colX(lane["e\(s.id)"]), y: y(a) + 2)
                    .onTapGesture { edit = EditTarget(shoot: s, date: s.day) }
            }
            // линия «сейчас»
            if DateUtil.isToday(d) {
                let now = DateUtil.nowMinutes()
                if now >= startHour * 60 && now < endHour * 60 {
                    HStack(spacing: 0) {
                        Circle().fill(Theme.accent).frame(width: 8, height: 8)
                        Rectangle().fill(Theme.accent).frame(height: 1.5)
                    }
                    .padding(.leading, 44)
                    .offset(y: y(now) - 4)
                }
            }
        }
        .frame(height: CGFloat(endHour - startHour) * hourH)
    }

    private func laneMap(pairs: [Pair], timed: [Shoot], edits: [Shoot]) -> [String: (col: Int, cols: Int)] {
        var busy: [(key: String, a: Int, b: Int)] = []
        for p in pairs { busy.append((key: "p\(p.n)", a: p.startMin, b: p.endMin)) }
        for s in timed {
            let a = s.startMin ?? 0
            busy.append((key: "s\(s.id)", a: a, b: s.endMin ?? a + 120))
        }
        for s in edits {
            guard let a = s.editStartMin else { continue }
            busy.append((key: "e\(s.id)", a: a, b: s.editEndMin ?? a + 180))
        }
        return Self.lanes(busy)
    }

    private let gap: CGFloat = 6
    private func colW(_ l: (col: Int, cols: Int)?) -> CGFloat {
        let n = CGFloat(l?.cols ?? 1)
        return max((laneW - gap * (n - 1)) / n, 40)
    }
    private func colX(_ l: (col: Int, cols: Int)?) -> CGFloat {
        48 + CGFloat(l?.col ?? 0) * (colW(l) + gap)
    }

    private func y(_ minutes: Int) -> CGFloat {
        CGFloat(minutes - startHour * 60) / 60 * hourH
    }

    private func scrollToNow(_ proxy: ScrollViewProxy) {
        let hour = UserDefaults.standard.integer(forKey: "scrollHour")   // для снимков экрана
        let target = hour > 0 ? hour : DateUtil.isToday(nav.selected) ? max(startHour, DateUtil.nowMinutes() / 60 - 1) : 9
        DispatchQueue.main.async { withAnimation { proxy.scrollTo("h\(target)", anchor: .top) } }
    }

    private var timeline: some View {
        let d = nav.selected
        let pairs = store.pairs(on: d)
        let shoots = store.shoots(on: d)
        let allDay = shoots.filter { $0.startMin == nil }
        let timed = shoots.filter { $0.startMin != nil }
        let free = store.freeWindows(on: d)
        let edits = store.edits(on: d)
        let due = store.deadlines(on: d)

        return VStack(alignment: .leading, spacing: 10) {
            ForEach(due) { s in
                DeadlineBadge(shoot: s)
                    .onTapGesture { edit = EditTarget(shoot: s, date: s.day) }
            }
            ForEach(edits.filter { $0.editStartMin == nil }) { s in
                EditCard(shoot: s)
                    .onTapGesture { edit = EditTarget(shoot: s, date: s.day) }
            }
            if !allDay.isEmpty {
                GlassEffectContainer(spacing: 8) {
                    VStack(spacing: 8) {
                        ForEach(allDay) { s in
                            ShootCard(shoot: s, compact: false, conflicts: [])
                                .onTapGesture { edit = EditTarget(shoot: s, date: d) }
                                .swipeToDelete(s)
                        }
                    }
                }
            }
            board(d: d, pairs: pairs, timed: timed, free: free, edits: edits)
        }
        .padding(.top, 8)
    }
}

/// Блок монтажа на шкале дня.
struct EditCard: View {
    let shoot: Shoot

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            Image(systemName: "scissors").font(.subheadline.weight(.semibold)).foregroundStyle(Theme.amber)
            VStack(alignment: .leading, spacing: 2) {
                Text("Монтаж · " + shoot.title).font(.subheadline.weight(.semibold)).lineLimit(1)
                Text(span).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                if let n = shoot.daysLeft, let d = shoot.deadline {
                    Text("сдать " + DateUtil.fmt("d MMMM", DateUtil.day(d)) + (n == 0 ? " · сегодня" : ""))
                        .font(.caption2.weight(.medium)).foregroundStyle(Theme.due)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .aurora(Theme.amber, radius: 17, power: 0.48)
    }

    private var span: String {
        guard let a = shoot.editStartMin else { return "весь день" }
        return "\(DateUtil.hhmm(a))–\(DateUtil.hhmm(min(shoot.editEndMin ?? a + 180, 23 * 60 + 59)))"
    }
}

/// Плашка «сдать сегодня» вверху дня.
struct DeadlineBadge: View {
    let shoot: Shoot

    var body: some View {
        HStack(spacing: 8) {
            Image(systemName: "flag.checkered").foregroundStyle(Theme.due)
            Text("Сдать · " + shoot.title).font(.subheadline.weight(.semibold)).lineLimit(1)
            Spacer(minLength: 0)
        }
        .padding(.horizontal, 12).padding(.vertical, 10)
        .glassEffect(.regular.tint(Theme.due.opacity(0.25)), in: .capsule)
    }
}

struct ShootCard: View {
    let shoot: Shoot
    var compact: Bool
    var conflicts: [Pair]
    var narrow = false
    @EnvironmentObject var store: Store

    var body: some View {
        let c = Theme.color(for: shoot)
        let time = shoot.start.map { s in shoot.end.map { "\(s)–\($0)" } ?? s }
        VStack(alignment: .leading, spacing: 2) {
            if narrow {
                // узкая колонка рядом с парой: название в две строки, время под ним
                Text(shoot.title).font(.subheadline.weight(.semibold)).lineLimit(2)
                if let time { Text(time).font(.caption.monospacedDigit()).foregroundStyle(.secondary) }
            } else {
                HStack(alignment: .firstTextBaseline) {
                    Text(shoot.title).font(.headline).lineLimit(1)
                    Spacer(minLength: 4)
                    if let time {
                        Text(time).font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                    }
                }
            }

        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .aurora(c, radius: 17, power: 0.48)
        .overlay(alignment: .leading) {
            Capsule().fill(c).frame(width: 4).padding(.vertical, 8).padding(.leading, 3)
        }
    }
}

/// Съёмка на шкале дня: всё её время залито полупрозрачным цветом,
/// а карточка с названием сидит сверху — видно длительность, но не кричит.
struct TimelineShoot: View {
    let shoot: Shoot
    var compact: Bool
    var conflicts: [Pair]
    var narrow = false
    @State private var headerH: CGFloat = 60

    var body: some View {
        let c = Theme.color(for: shoot)
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(c.opacity(0.14))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(c.opacity(0.35), lineWidth: 1))
            ShootCard(shoot: shoot, compact: compact, conflicts: conflicts, narrow: narrow)
                .onGeometryChange(for: CGFloat.self) { $0.size.height } action: { headerH = $0 }
        }
        .clipShape(.rect(cornerRadius: 14, style: .continuous))
        // кнопка «Удалить» — только по высоте верхнего блока с названием
        .swipeToDelete(shoot, buttonHeight: headerH)
    }
}

struct WeekStrip: View {
    @EnvironmentObject var store: Store
    @Binding var selected: Date
    @State private var anchor: Date = DateUtil.weekStart(DateUtil.today())

    var body: some View {
        HStack(spacing: 6) {
            Button { shift(-7) } label: { Image(systemName: "chevron.left") }
                .buttonStyle(.glass)
            GlassEffectContainer(spacing: 4) {
                HStack(spacing: 4) {
                    ForEach(0..<7, id: \.self) { i in
                        let d = DateUtil.add(i, to: anchor)
                        let sel = DateUtil.isSameDay(d, selected)
                        let hasShoot = !store.shoots(on: d).isEmpty || !store.edits(on: d).isEmpty
                        let hasDue = !store.deadlines(on: d).isEmpty
                        let hasPairs = !store.pairs(on: d).isEmpty
                        VStack(spacing: 3) {
                            Text(DateUtil.fmt("EEEEEE", d)).font(.caption2).foregroundStyle(sel ? Color.black : Color.secondary)
                            Text(DateUtil.fmt("d", d))
                                .font(.callout.weight(DateUtil.isToday(d) ? .bold : .regular))
                                .foregroundStyle(sel ? Color.black : (DateUtil.isToday(d) ? Theme.accent : .primary))
                            HStack(spacing: 2) {
                                Circle().fill(hasShoot ? (sel ? Color.black : Theme.accent) : .clear).frame(width: 4, height: 4)
                                Circle().fill(hasPairs ? Theme.pair : .clear).frame(width: 4, height: 4)
                                if hasDue { Circle().fill(Theme.due).frame(width: 4, height: 4) }
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .background {
                            if sel {
                                Capsule().fill(Theme.accent)
                            } else {
                                Capsule().fill(.white.opacity(0.09))
                            }
                        }
                        .onTapGesture { withAnimation(.snappy) { selected = d } }
                    }
                }
            }
            Button { shift(7) } label: { Image(systemName: "chevron.right") }
                .buttonStyle(.glass)
        }
        .gesture(DragGesture(minimumDistance: 30).onEnded { v in
            if v.translation.width < -40 { shift(7) } else if v.translation.width > 40 { shift(-7) }
        })
        .onChange(of: selected) { _, d in
            let ws = DateUtil.weekStart(d)
            if !DateUtil.isSameDay(ws, anchor) { withAnimation(.snappy) { anchor = ws } }
        }
        .onAppear { anchor = DateUtil.weekStart(selected) }
    }

    private func shift(_ days: Int) {
        withAnimation(.snappy) {
            anchor = DateUtil.add(days, to: anchor)
            selected = DateUtil.add(days, to: selected)
        }
    }
}
