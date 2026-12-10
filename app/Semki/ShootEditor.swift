import SwiftUI

struct ShootEditor: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    let target: EditTarget

    @State private var title = ""
    @State private var day = DateUtil.today()
    @State private var hasTime = true
    @State private var start = Date()
    @State private var end = Date()
    @State private var kind = ""
    @State private var place = ""
    @State private var client = ""
    @State private var gear: [String] = []
    @State private var newGear = ""
    @State private var note = ""
    @State private var hasDeadline = false
    @State private var deadline = DateUtil.add(7, to: DateUtil.today())
    @State private var hasEdit = false
    @State private var editDay = DateUtil.add(1, to: DateUtil.today())
    @State private var editTimed = true
    @State private var editStart = Date()
    @State private var editHours = 3.0
    @State private var saving = false
    @State private var confirmDelete = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    TextField("Что снимаем", text: $title)
                        .font(.title3.weight(.semibold))
                }
                Section("Когда") {
                    DatePicker("День", selection: $day, displayedComponents: .date)
                    Toggle("Точное время", isOn: $hasTime)
                    if hasTime {
                        // снимаю на паре — время пары целиком
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(Array(store.bells.enumerated()), id: \.offset) { i, b in
                                    if b.count == 2, let a = DateUtil.minutes(b[0]), let e = DateUtil.minutes(b[1]) {
                                        let on = minutes(start) == a && minutes(end) == e
                                        Button { start = time(a); end = time(e) } label: {
                                            VStack(spacing: 1) {
                                                Text("\(i + 1) пара").font(.caption.weight(.semibold))
                                                Text("\(b[0])–\(b[1])").font(.caption2.monospacedDigit())
                                            }
                                        }
                                        .buttonStyle(.glass)
                                        .tint(on ? Theme.accent : nil)
                                    }
                                }
                            }
                        }
                        Text("Снимаешь во время пары — нажми её, время подставится целиком")
                            .font(.caption2).foregroundStyle(.secondary)
                        DatePicker("Начало", selection: $start, displayedComponents: .hourAndMinute)
                        DatePicker("Конец", selection: $end, displayedComponents: .hourAndMinute)
                        let cf = conflicts
                        if !cf.isEmpty {
                            Label("Попадает на " + cf.map { "\($0.n) пару (\($0.start)–\($0.end))" }.joined(separator: ", "),
                                  systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.yellow)
                                .font(.callout)
                        }
                        let pairs = store.pairs(on: day)
                        if !pairs.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack {
                                    ForEach(store.freeWindows(on: day), id: \.0) { w in
                                        Button("\(DateUtil.hhmm(w.0))–\(DateUtil.hhmm(w.1))") {
                                            start = time(w.0)
                                            end = time(min(w.1, w.0 + 120))
                                        }
                                        .buttonStyle(.glass)
                                        .font(.caption)
                                    }
                                }
                            }
                            Text("Окна между парами — нажми, чтобы подставить").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
                Section("Тип съёмки") {
                    ChipFlow(items: shootKinds, selected: kind.isEmpty ? [] : [kind]) { k in
                        kind = (kind == k) ? "" : k
                    }
                    TextField("свой тип", text: $kind)
                }
                Section("Где и с кем") {
                    TextField("Место", text: $place)
                    TextField("Заказчик / с кем", text: $client)
                }
                Section("Что взять") {
                    ChipFlow(items: store.gearPark + gear.filter { !store.gearPark.contains($0) }, selected: gear) { g in
                        if let i = gear.firstIndex(of: g) { gear.remove(at: i) } else { gear.append(g) }
                    }
                    HStack {
                        TextField("добавить своё", text: $newGear)
                            .onSubmit(addGear)
                        Button("Добавить", action: addGear).disabled(newGear.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                }
                Section("Сдача и монтаж") {
                    Toggle(isOn: $hasDeadline.animation()) { Label("Дедлайн", systemImage: "flag.checkered") }
                    if hasDeadline {
                        DatePicker("Сдать до", selection: $deadline, in: day..., displayedComponents: .date)
                        HStack {
                            ForEach([3, 7, 14, 30], id: \.self) { n in
                                Button("+\(n) дн") { deadline = DateUtil.add(n, to: day) }
                                    .buttonStyle(.glass).font(.caption)
                            }
                        }
                    }
                    Toggle(isOn: $hasEdit.animation()) { Label("Время на монтаж", systemImage: "scissors") }
                    if hasEdit {
                        DatePicker("День монтажа", selection: $editDay, displayedComponents: .date)
                        Toggle("Точное время", isOn: $editTimed)
                        if editTimed {
                            DatePicker("Начало", selection: $editStart, displayedComponents: .hourAndMinute)
                            Stepper("Часов: \(editHours.formatted(.number.precision(.fractionLength(0...1))))",
                                    value: $editHours, in: 0.5...12, step: 0.5)
                        }
                        if hasDeadline && DateUtil.cal.startOfDay(for: editDay) > DateUtil.cal.startOfDay(for: deadline) {
                            Label("Монтаж позже дедлайна", systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(.yellow).font(.callout)
                        }
                        let w = store.freeWindows(on: editDay)
                        if editTimed && !w.isEmpty {
                            ScrollView(.horizontal, showsIndicators: false) {
                                HStack {
                                    ForEach(w, id: \.0) { win in
                                        Button("\(DateUtil.hhmm(win.0))–\(DateUtil.hhmm(win.1))") {
                                            editStart = clock(win.0, on: editDay)
                                            editHours = min(Double(win.1 - win.0) / 60, 12).rounded(.down)
                                            if editHours < 0.5 { editHours = 0.5 }
                                        }
                                        .buttonStyle(.glass).font(.caption)
                                    }
                                }
                            }
                            Text("Свободные окна этого дня — нажми, чтобы подставить").font(.caption2).foregroundStyle(.secondary)
                        }
                    }
                }
                Section("Комментарий") {
                    TextField("референсы, оплата, дресс-код…", text: $note, axis: .vertical)
                        .lineLimit(3...8)
                }
                if target.shoot != nil {
                    Section {
                        Button("Удалить съёмку", role: .destructive) { confirmDelete = true }
                    }
                }
                if let e = store.error {
                    Section { Text(e).foregroundStyle(.red).font(.callout) }
                }
            }
            .scrollContentBackground(.hidden)
            .background(Theme.background)
            .navigationTitle(target.shoot == nil ? "Новая съёмка" : "Съёмка")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Отмена") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(saving ? "…" : "Готово") { save() }
                        .buttonStyle(.glassProminent)
                        .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty || saving)
                }
            }
            .confirmationDialog("Удалить съёмку?", isPresented: $confirmDelete, titleVisibility: .visible) {
                Button("Удалить", role: .destructive) {
                    if let id = target.shoot?.id {
                        Task { await store.delete(id); dismiss() }
                    }
                }
            }
            .onAppear(perform: load)
            .environment(\.timeZone, DateUtil.cal.timeZone)
            .environment(\.calendar, DateUtil.cal)
        }
        .presentationDetents([.large])
    }

    private var conflicts: [Pair] {
        let a = minutes(start), b = max(minutes(end), a + 15)
        return store.pairs(on: day).filter { a < $0.endMin && $0.startMin < b }
    }

    private func time(_ m: Int) -> Date {
        var c = DateUtil.cal.dateComponents([.year, .month, .day], from: day)
        c.hour = m / 60; c.minute = m % 60
        return DateUtil.cal.date(from: c) ?? day
    }

    private func clock(_ m: Int, on d: Date) -> Date {
        var c = DateUtil.cal.dateComponents([.year, .month, .day], from: d)
        c.hour = m / 60; c.minute = m % 60
        return DateUtil.cal.date(from: c) ?? d
    }

    private func minutes(_ d: Date) -> Int {
        let c = DateUtil.cal.dateComponents([.hour, .minute], from: d)
        return (c.hour ?? 0) * 60 + (c.minute ?? 0)
    }

    private func addGear() {
        let g = newGear.trimmingCharacters(in: .whitespaces)
        guard !g.isEmpty, !gear.contains(g) else { return }
        gear.append(g)
        newGear = ""
    }

    private func load() {
        store.error = nil
        if let s = target.shoot {
            title = s.title; day = s.day; kind = s.kind; place = s.place
            client = s.client; gear = s.gear; note = s.note
            if let d = s.deadline { hasDeadline = true; deadline = DateUtil.day(d) }
            if let e = s.editDate {
                hasEdit = true; editDay = DateUtil.day(e)
                if let a = s.editStartMin {
                    editTimed = true
                    editStart = clock(a, on: editDay)
                    editHours = Double((s.editEndMin ?? a + 180) - a) / 60
                } else {
                    editTimed = false
                    editStart = clock(11 * 60, on: editDay)
                }
            } else {
                editDay = DateUtil.add(1, to: s.day); editStart = clock(11 * 60, on: editDay)
            }
            if let a = s.startMin {
                hasTime = true
                start = time(a)
                end = time(s.endMin ?? a + 120)
            } else {
                hasTime = false
                start = time(14 * 60); end = time(16 * 60)
            }
        } else {
            day = target.date
            deadline = DateUtil.add(7, to: target.date)
            editDay = DateUtil.add(1, to: target.date); editStart = clock(11 * 60, on: editDay)
            let a = target.start ?? 14 * 60
            start = time(a)
            end = time(a + 120)
        }
    }

    private func save() {
        saving = true
        var a = minutes(start), b = minutes(end)
        if b <= a { b = min(a + 120, 23 * 60 + 59) }
        if !hasTime { a = -1 }
        var draft = ShootDraft(
            date: DateUtil.key(day),
            start: hasTime ? DateUtil.hhmm(a) : nil,
            end: hasTime ? DateUtil.hhmm(b) : nil,
            title: title.trimmingCharacters(in: .whitespaces),
            kind: kind, place: place, client: client, gear: gear, note: note)
        if hasDeadline { draft.deadline = DateUtil.key(deadline) }
        if hasEdit {
            draft.editDate = DateUtil.key(editDay)
            if editTimed {
                let ea = minutes(editStart)
                draft.editStart = DateUtil.hhmm(ea)
                draft.editEnd = DateUtil.hhmm(min(ea + Int(editHours * 60), 23 * 60 + 59))
            }
        }
        Task {
            let ok = await store.save(draft, id: target.shoot?.id)
            saving = false
            if ok { dismiss() }
        }
    }
}

/// Плашки, которые переносятся на новую строку.
struct ChipFlow: View {
    let items: [String]
    let selected: [String]
    let toggle: (String) -> Void

    var body: some View {
        FlowLayout(spacing: 6) {
            ForEach(items, id: \.self) { it in
                let on = selected.contains(it)
                Text(it)
                    .font(.callout)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .glassEffect(on ? .regular.tint(Theme.accent.opacity(0.6)).interactive() : .regular.interactive(),
                                 in: .capsule)
                    .onTapGesture { toggle(it) }
            }
        }
        .padding(.vertical, 4)
    }
}

struct FlowLayout: Layout {
    var spacing: CGFloat = 6

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let maxW = proposal.width ?? 340
        var x: CGFloat = 0, y: CGFloat = 0, rowH: CGFloat = 0, widest: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > maxW, x > 0 { x = 0; y += rowH + spacing; rowH = 0 }
            x += s.width + spacing
            rowH = max(rowH, s.height)
            widest = max(widest, x)
        }
        return CGSize(width: min(widest, maxW), height: y + rowH)
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        var x = bounds.minX, y = bounds.minY, rowH: CGFloat = 0
        for v in subviews {
            let s = v.sizeThatFits(.unspecified)
            if x + s.width > bounds.maxX, x > bounds.minX { x = bounds.minX; y += rowH + spacing; rowH = 0 }
            v.place(at: CGPoint(x: x, y: y), proposal: ProposedViewSize(s))
            x += s.width + spacing
            rowH = max(rowH, s.height)
        }
    }
}
