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
                    ChipFlow(items: Array(Set(gearPresets + gear)).sorted { a, b in
                        (gearPresets.firstIndex(of: a) ?? 99, a) < (gearPresets.firstIndex(of: b) ?? 99, b)
                    }, selected: gear) { g in
                        if let i = gear.firstIndex(of: g) { gear.remove(at: i) } else { gear.append(g) }
                    }
                    HStack {
                        TextField("добавить своё", text: $newGear)
                            .onSubmit(addGear)
                        Button("Добавить", action: addGear).disabled(newGear.trimmingCharacters(in: .whitespaces).isEmpty)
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
        let draft = ShootDraft(
            date: DateUtil.key(day),
            start: hasTime ? DateUtil.hhmm(a) : nil,
            end: hasTime ? DateUtil.hhmm(b) : nil,
            title: title.trimmingCharacters(in: .whitespaces),
            kind: kind, place: place, client: client, gear: gear, note: note)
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
