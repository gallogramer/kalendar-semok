import SwiftUI

// MARK: — Период: все съёмки между двумя датами

struct PeriodScreen: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    @State private var from = DateUtil.today()
    @State private var to = DateUtil.add(13, to: DateUtil.today())
    @State private var showFree = true
    @State private var edit: EditTarget?

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        GlassEffectContainer(spacing: 8) {
                            VStack(spacing: 10) {
                                HStack {
                                    DatePicker("С", selection: $from, displayedComponents: .date)
                                    DatePicker("по", selection: $to, in: from..., displayedComponents: .date)
                                }
                                .labelsHidden()
                                HStack {
                                    quick("Неделя", 6)
                                    quick("2 недели", 13)
                                    quick("Месяц", 30)
                                    Spacer()
                                    Toggle("Окна", isOn: $showFree).fixedSize()
                                }
                                .font(.caption)
                            }
                            .padding(12)
                            .glassEffect(.regular, in: .rect(cornerRadius: 20))
                        }

                        let list = store.shoots(from: from, to: to)
                        Text(summary(list)).font(.subheadline).foregroundStyle(.secondary)

                        ForEach(days, id: \.self) { d in
                            let ss = store.shoots(on: d)
                            let ps = store.pairs(on: d)
                            if !ss.isEmpty || showFree {
                                VStack(alignment: .leading, spacing: 8) {
                                    HStack {
                                        Text(DateUtil.fmt("EEEE, d MMMM", d).capitalized)
                                            .font(.headline)
                                            .foregroundStyle(DateUtil.isToday(d) ? Theme.accent : .primary)
                                        Spacer()
                                        if !ps.isEmpty {
                                            Label("пары \(ps.map { "\($0.n)" }.joined(separator: ","))", systemImage: "graduationcap")
                                                .font(.caption).foregroundStyle(.secondary)
                                        }
                                    }
                                    .contentShape(Rectangle())
                                    .onTapGesture { nav.selected = d; nav.tab = 0 }
                                    ForEach(ss) { s in
                                        ShootCard(shoot: s, compact: false, conflicts: store.conflicts(s))
                                            .onTapGesture { edit = EditTarget(shoot: s, date: d) }
                                    }
                                    if showFree {
                                        let w = store.freeWindows(on: d)
                                        ScrollView(.horizontal, showsIndicators: false) {
                                            HStack(spacing: 6) {
                                                ForEach(w, id: \.0) { win in
                                                    Button("\(DateUtil.hhmm(win.0))–\(DateUtil.hhmm(win.1))") {
                                                        edit = EditTarget(shoot: nil, date: d, start: win.0)
                                                    }
                                                    .buttonStyle(.glass)
                                                    .font(.caption)
                                                }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                    }
                    .padding()
                    .padding(.bottom, 100)
                }
                .refreshable { await store.refresh(around: to) }
            }
            .navigationTitle("Период")
            .sheet(item: $edit) { t in ShootEditor(target: t).environmentObject(store) }
            .onChange(of: to) { _, d in Task { await store.refresh(around: d) } }
        }
    }

    private var days: [Date] {
        var out: [Date] = []
        var d = from
        while d <= to && out.count < 370 { out.append(d); d = DateUtil.add(1, to: d) }
        return out
    }

    private func quick(_ t: String, _ n: Int) -> some View {
        Button(t) { from = DateUtil.today(); to = DateUtil.add(n, to: from) }
            .buttonStyle(.glass)
    }

    private func summary(_ l: [Shoot]) -> String {
        let n = l.count
        let word = (n % 10 == 1 && n % 100 != 11) ? "съёмка" : ((2...4).contains(n % 10) && !(12...14).contains(n % 100) ? "съёмки" : "съёмок")
        return "\(n) \(word) за период"
    }
}

// MARK: — Месяц

struct MonthScreen: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    @State private var month = DateUtil.today()

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background
                ScrollView {
                    VStack(spacing: 12) {
                        HStack {
                            Button { month = DateUtil.cal.date(byAdding: .month, value: -1, to: month)! } label: {
                                Image(systemName: "chevron.left")
                            }.buttonStyle(.glass)
                            Spacer()
                            Text(DateUtil.fmt("LLLL yyyy", month).capitalized).font(.title2.weight(.semibold))
                            Spacer()
                            Button { month = DateUtil.cal.date(byAdding: .month, value: 1, to: month)! } label: {
                                Image(systemName: "chevron.right")
                            }.buttonStyle(.glass)
                        }
                        let grid = DateUtil.monthGrid(month)
                        let m = DateUtil.cal.component(.month, from: month)
                        LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 6), count: 7), spacing: 6) {
                            ForEach(["пн", "вт", "ср", "чт", "пт", "сб", "вс"], id: \.self) {
                                Text($0).font(.caption2).foregroundStyle(.secondary)
                            }
                            ForEach(grid, id: \.self) { d in
                                let inMonth = DateUtil.cal.component(.month, from: d) == m
                                let ss = store.shoots(on: d)
                                VStack(spacing: 4) {
                                    Text(DateUtil.fmt("d", d))
                                        .font(.callout.weight(DateUtil.isToday(d) ? .bold : .regular))
                                        .foregroundStyle(DateUtil.isToday(d) ? Theme.accent : (inMonth ? .primary : .secondary))
                                    HStack(spacing: 2) {
                                        ForEach(ss.prefix(3)) { s in
                                            Circle().fill(Theme.color(for: s)).frame(width: 5, height: 5)
                                        }
                                    }
                                    .frame(height: 5)
                                    if !store.pairs(on: d).isEmpty {
                                        Capsule().fill(Theme.pair.opacity(0.5)).frame(width: 14, height: 2)
                                    } else {
                                        Color.clear.frame(height: 2)
                                    }
                                }
                                .frame(maxWidth: .infinity, minHeight: 52)
                                .glassEffect(ss.isEmpty ? .regular.interactive() : .regular.tint(Theme.accent.opacity(0.22)).interactive(),
                                             in: .rect(cornerRadius: 12))
                                .opacity(inMonth ? 1 : 0.45)
                                .onTapGesture { nav.selected = d; nav.tab = 0 }
                            }
                        }
                        let monthShoots = store.shoots(from: DateUtil.cal.dateInterval(of: .month, for: month)!.start,
                                                       to: DateUtil.add(-1, to: DateUtil.cal.dateInterval(of: .month, for: month)!.end))
                        if !monthShoots.isEmpty {
                            VStack(alignment: .leading, spacing: 8) {
                                Text("Съёмки месяца: \(monthShoots.count)").font(.headline)
                                ForEach(monthShoots) { s in
                                    HStack {
                                        Circle().fill(Theme.color(for: s)).frame(width: 8, height: 8)
                                        Text(DateUtil.fmt("d MMM", s.day)).font(.caption.monospacedDigit()).frame(width: 54, alignment: .leading)
                                        Text(s.title).font(.callout).lineLimit(1)
                                        Spacer()
                                        Text(s.start ?? "").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                                    }
                                    .contentShape(Rectangle())
                                    .onTapGesture { nav.selected = s.day; nav.tab = 0 }
                                }
                            }
                            .padding(14)
                            .glassEffect(.regular, in: .rect(cornerRadius: 20))
                        }
                    }
                    .padding()
                    .padding(.bottom, 100)
                }
                .refreshable { await store.refresh(around: month) }
            }
            .navigationTitle("Месяц")
            .navigationBarTitleDisplayMode(.inline)
            .onChange(of: month) { _, d in Task { await store.refresh(around: d) } }
        }
    }
}

// MARK: — Пары и настройки

struct ScheduleScreen: View {
    @EnvironmentObject var store: Store
    @State private var week: [String: [Int]] = [:]
    @State private var showSetup = false
    private let days = ["Понедельник", "Вторник", "Среда", "Четверг", "Пятница", "Суббота", "Воскресенье"]

    var body: some View {
        NavigationStack {
            ZStack {
                Theme.background
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        Text("Отметь, какие пары в какой день. Они встанут в календарь серыми блоками, а между ними будут видны окна под съёмки.")
                            .font(.callout).foregroundStyle(.secondary)
                        GlassEffectContainer(spacing: 10) {
                            VStack(spacing: 10) {
                                ForEach(1...7, id: \.self) { i in
                                    VStack(alignment: .leading, spacing: 8) {
                                        Text(days[i - 1]).font(.headline)
                                        HStack(spacing: 6) {
                                            ForEach(1...store.bells.count, id: \.self) { n in
                                                let on = (week[String(i)] ?? []).contains(n)
                                                VStack(spacing: 1) {
                                                    Text("\(n)").font(.headline)
                                                    Text(store.bells[n - 1].first ?? "").font(.system(size: 9).monospacedDigit())
                                                        .foregroundStyle(.secondary)
                                                }
                                                .frame(maxWidth: .infinity, minHeight: 44)
                                                .glassEffect(on ? .regular.tint(Theme.accent.opacity(0.55)).interactive() : .regular.interactive(),
                                                             in: .rect(cornerRadius: 12))
                                                .onTapGesture { toggle(day: i, n: n) }
                                            }
                                        }
                                    }
                                }
                            }
                        }
                        VStack(alignment: .leading, spacing: 6) {
                            Text("Звонки").font(.headline)
                            ForEach(Array(store.bells.enumerated()), id: \.offset) { i, b in
                                Text("\(i + 1) пара — \(b.first ?? "")–\(b.last ?? "")").font(.callout.monospacedDigit())
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassEffect(.regular, in: .rect(cornerRadius: 20))

                        VStack(alignment: .leading, spacing: 6) {
                            Text("Синхронизация").font(.headline)
                            if let t = store.lastSync {
                                Text("Обновлено в " + DateUtil.fmt("HH:mm", t)).font(.callout).foregroundStyle(.secondary)
                            }
                            if let e = store.error { Text(e).font(.callout).foregroundStyle(.red) }
                            HStack {
                                Button("Обновить") { Task { await store.refresh() } }.buttonStyle(.glass)
                                Button("Подключение") { showSetup = true }.buttonStyle(.glass)
                            }
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .glassEffect(.regular, in: .rect(cornerRadius: 20))
                    }
                    .padding()
                    .padding(.bottom, 100)
                }
            }
            .navigationTitle("Пары")
            .onAppear { week = store.week }
            .onChange(of: store.week) { _, w in week = w }
            .sheet(isPresented: $showSetup) { SetupView().environmentObject(store) }
        }
    }

    private func toggle(day: Int, n: Int) {
        var list = week[String(day)] ?? []
        if let i = list.firstIndex(of: n) { list.remove(at: i) } else { list.append(n) }
        week[String(day)] = list.sorted()
        let snapshot = week
        Task { await store.saveSchedule(week: snapshot) }
    }
}
