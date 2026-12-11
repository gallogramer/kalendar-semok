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
                ShootEditor(target: t).environmentObject(store)
            }
            .onChange(of: nav.selected) { _, d in
                Task { await store.refresh(around: d) }
            }
        }
    }

    private func y(_ minutes: Int) -> CGFloat {
        CGFloat(minutes - startHour * 60) / 60 * hourH
    }

    private func scrollToNow(_ proxy: ScrollViewProxy) {
        let target = DateUtil.isToday(nav.selected) ? max(startHour, DateUtil.nowMinutes() / 60 - 1) : 9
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
            ZStack(alignment: .topLeading) {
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
                        Spacer()
                        Image(systemName: "graduationcap.fill").foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 12)
                    .frame(height: y(p.endMin) - y(p.startMin) - 4)
                    .glassEffect(.regular.tint(Theme.pair.opacity(0.25)), in: .rect(cornerRadius: 14))
                    .padding(.leading, 48)
                    .offset(y: y(p.startMin) + 2)
                }
                // съёмки
                ForEach(timed) { s in
                    let a = s.startMin ?? 0, b = s.endMin ?? a + 120
                    TimelineShoot(shoot: s, compact: (b - a) < 90, conflicts: store.conflicts(s))
                        .frame(height: max(y(b) - y(a) - 4, 40))
                        .contentShape(.rect(cornerRadius: 14))
                        .onTapGesture { edit = EditTarget(shoot: s, date: d) }
                        .padding(.leading, store.conflicts(s).isEmpty ? 48 : 96)
                        .offset(y: y(a) + 2)
                }
                // монтаж
                ForEach(edits.filter { $0.editStartMin != nil }) { s in
                    let a = s.editStartMin ?? 0, b = s.editEndMin ?? a + 180
                    EditCard(shoot: s)
                        .frame(height: max(y(b) - y(a) - 4, 40), alignment: .top)
                        .padding(.leading, 48)
                        .offset(y: y(a) + 2)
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
        .glassEffect(.regular.tint(Theme.amber.opacity(0.22)), in: .rect(cornerRadius: 14))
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
    @EnvironmentObject var store: Store

    var body: some View {
        let c = Theme.color(for: shoot)
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline) {
                Text(shoot.title).font(.headline).lineLimit(1)
                Spacer(minLength: 4)
                if let s = shoot.start {
                    Text(shoot.end.map { "\(s)–\($0)" } ?? s)
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            if !compact {
                HStack(spacing: 6) {
                    if !shoot.kind.isEmpty { Text(shoot.kind).font(.caption.weight(.medium)).foregroundStyle(c) }
                    if !shoot.place.isEmpty { Label(shoot.place, systemImage: "mappin").font(.caption).lineLimit(1) }
                    if let n = shoot.daysLeft {
                        Label(n < 0 ? "сдача просрочена" : (n == 0 ? "сдать сегодня" : "сдать через \(n) дн."),
                              systemImage: "flag.checkered")
                            .font(.caption.weight(.medium)).foregroundStyle(Theme.due).lineLimit(1)
                    }
                }
                if let w = store.weather(for: shoot) {
                    Text(w.text).font(.caption.weight(.medium)).lineLimit(1)
                } else if shoot.venue == "in" {
                    Label("в помещении", systemImage: "house").font(.caption2).foregroundStyle(.secondary)
                }
                if let g = shoot.grp, !g.isEmpty {
                    Label(g, systemImage: "folder.fill").font(.caption2.weight(.medium)).foregroundStyle(c)
                }
                if !shoot.gear.isEmpty {
                    Label(shoot.gear.joined(separator: " · "), systemImage: "bag").font(.caption2).foregroundStyle(.secondary).lineLimit(2)
                }
                if !conflicts.isEmpty {
                    Label("на " + conflicts.map { "\($0.n)" }.joined(separator: ", ") + " паре", systemImage: "exclamationmark.triangle.fill")
                        .font(.caption2.weight(.semibold))
                        .foregroundStyle(.yellow)
                }
            }
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .glassEffect(.regular.tint(c.opacity(0.35)), in: .rect(cornerRadius: 14))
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
    @State private var headerH: CGFloat = 60

    var body: some View {
        let c = Theme.color(for: shoot)
        ZStack(alignment: .top) {
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .fill(c.opacity(0.14))
                .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).strokeBorder(c.opacity(0.35), lineWidth: 1))
            ShootCard(shoot: shoot, compact: compact, conflicts: conflicts)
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
                            Text(DateUtil.fmt("EEEEEE", d)).font(.caption2).foregroundStyle(.secondary)
                            Text(DateUtil.fmt("d", d))
                                .font(.callout.weight(DateUtil.isToday(d) ? .bold : .regular))
                                .foregroundStyle(DateUtil.isToday(d) ? Theme.accent : .primary)
                            HStack(spacing: 2) {
                                Circle().fill(hasShoot ? Theme.accent : .clear).frame(width: 4, height: 4)
                                Circle().fill(hasPairs ? Theme.pair : .clear).frame(width: 4, height: 4)
                                if hasDue { Circle().fill(Theme.due).frame(width: 4, height: 4) }
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 6)
                        .glassEffect(sel ? .regular.tint(Theme.accent.opacity(0.35)).interactive() : .regular.interactive(),
                                     in: .rect(cornerRadius: 12))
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
