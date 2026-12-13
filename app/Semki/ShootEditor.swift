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
    @State private var venue = ""
    @State private var grp = ""
    @State private var newGroup = ""
    @State private var colorHex = ""      // "" — цвет группы или типа
    @State private var forecast: Weather?
    @State private var forecastLoading = false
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
                        .font(.system(.title, design: .serif).bold())
                }
                .listRowBackground(Exposure())
                Section("Когда") {
                    DatePicker("День", selection: $day, displayedComponents: .date)
                    Toggle("Точное время", isOn: $hasTime)
                    if hasTime {
                        // снимаю на паре — время пары целиком
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack {
                                ForEach(Array(store.bells.enumerated()), id: \.offset) { i, b in
                                    if b.count == 2, let a = DateUtil.minutes(b[0]), let e = DateUtil.minutes(b[1]) {
                                        let on = chosenPairs.contains(i)
                                        Button { togglePair(i) } label: {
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
                        Text("Снимаешь на парах — отметь одну или несколько, время станет от начала первой до конца последней")
                            .font(.caption2).foregroundStyle(.secondary)
                        DatePicker("Начало", selection: $start, displayedComponents: .hourAndMinute)
                        DatePicker("Конец", selection: $end, displayedComponents: .hourAndMinute)
                        let cf = conflicts
                        if !cf.isEmpty {
                            Label("Попадает на " + cf.map { "\($0.n) пару (\($0.start)–\($0.end))" }.joined(separator: ", "),
                                  systemImage: "exclamationmark.triangle.fill")
                                .foregroundStyle(Theme.accent)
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
                    ChipFlow(items: store.kinds + (kind.isEmpty || store.kinds.contains(kind) ? [] : [kind]),
                             selected: kind.isEmpty ? [] : [kind]) { k in
                        kind = (kind == k) ? "" : k
                    }
                    TextField("свой тип", text: $kind)
                    let k = kind.trimmingCharacters(in: .whitespaces)
                    if !k.isEmpty && !store.kinds.contains(where: { $0.lowercased() == k.lowercased() }) {
                        Button { Task { await store.saveKinds(store.kinds + [k]) } } label: {
                            Label("Запомнить «\(k)» в моих типах", systemImage: "plus.circle")
                        }
                    }
                }
                Section("Где и с кем") {
                    TextField("Место", text: $place)
                    Picker("Где снимаем", selection: $venue.animation()) {
                        Text("Не важно").tag("")
                        Label("Помещение", systemImage: "house").tag("in")
                        Label("Улица", systemImage: "tree").tag("out")
                    }
                    .pickerStyle(.segmented)
                    if venue == "out" {
                        HStack(spacing: 10) {
                            if let w = forecast {
                                Text(w.icon).font(.title2)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text("Погода на \(w.hour)").font(.caption).foregroundStyle(.secondary)
                                    Text(w.text.dropFirst(w.icon.count + 1)).font(.callout)
                                }
                            } else if forecastLoading {
                                ProgressView()
                                Text("Смотрю прогноз…").font(.callout).foregroundStyle(.secondary)
                            } else {
                                Image(systemName: "cloud.sun").foregroundStyle(.secondary)
                                Text("Прогноз появится за 2 недели до съёмки").font(.callout).foregroundStyle(.secondary)
                            }
                        }
                        .task(id: forecastKey) { await loadForecast() }
                    }
                    TextField("Заказчик / с кем", text: $client)
                }
                Section {
                    // группа
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack {
                            ForEach(store.groups) { g in
                                Button {
                                    withAnimation(.snappy) { grp = grp == g.name ? "" : g.name }
                                } label: {
                                    HStack(spacing: 6) {
                                        Circle().fill(Color(hex: g.color) ?? .gray).frame(width: 10, height: 10)
                                        Text(g.name)
                                    }
                                }
                                .buttonStyle(.glass)
                                .tint(grp == g.name ? Theme.accent : nil)
                            }
                        }
                    }
                    HStack {
                        TextField("новая группа — например, заказчик", text: $newGroup).onSubmit(addGroup)
                        Button("Создать", action: addGroup).disabled(newGroup.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                    // цвет
                    HStack(spacing: 10) {
                        Button { colorHex = "" } label: {
                            Text("Авто").font(.caption.weight(.semibold))
                                .padding(.horizontal, 10).frame(height: 30)
                                .background(.white.opacity(colorHex.isEmpty ? 0.25 : 0.08), in: Capsule())
                        }
                        .buttonStyle(.plain)
                        ForEach(Self.swatches, id: \.self) { h in
                            Circle().fill(Color(hex: h) ?? .gray).frame(width: 28, height: 28)
                                .overlay(Circle().stroke(.white, lineWidth: colorHex == h ? 2 : 0).padding(-3))
                                .onTapGesture { colorHex = h }
                        }
                        ColorPicker("", selection: Binding(get: { Color(hex: colorHex) ?? previewColor },
                                                           set: { colorHex = $0.hex }), supportsOpacity: false)
                            .labelsHidden()
                    }
                    .sensoryFeedback(.selection, trigger: colorHex)
                } header: {
                    Text("Группа и цвет")
                } footer: {
                    Text(colorHex.isEmpty ? (grp.isEmpty ? "Цвет — по типу съёмки." : "Цвет — как у группы «\(grp)».")
                                          : "Свой цвет этой съёмки. «Авто» — вернуть цвет группы или типа.")
                }
                Section {
                    let parkNames = store.gearPark.map(Qty.name)
                    ChipFlow(items: parkNames + gear.map(Qty.name).filter { !parkNames.contains($0) },
                             selected: gear.map(Qty.name)) { g in
                        if let i = gear.firstIndex(where: { Qty.name($0) == g }) {
                            gear.remove(at: i)
                        } else {
                            // по умолчанию берём всё, что есть: у кого 4 аккумулятора — сразу ×4
                            let owned = store.gearPark.first { Qty.name($0) == g }.map { Qty.split($0).n } ?? 1
                            gear.append(Qty.join(g, owned))
                        }
                    }
                    ForEach(Array(gear.enumerated()), id: \.element) { i, it in
                        let q = Qty.split(it)
                        HStack {
                            Text(q.name)
                            Spacer()
                            QtyStepper(n: q.n, min: 1) { n in
                                guard i < gear.count else { return }
                                gear[i] = Qty.join(q.name, n)
                            }
                        }
                    }
                    HStack {
                        TextField("добавить своё", text: $newGear)
                            .onSubmit(addGear)
                        Button("Добавить", action: addGear).disabled(newGear.trimmingCharacters(in: .whitespaces).isEmpty)
                    }
                } header: {
                    Text("Что взять")
                } footer: {
                    Text("Количество — кнопками − и +. Накануне съёмки всё это попадёт в сборы с галочками.")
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
                                .foregroundStyle(Theme.accent).font(.callout)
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

    /// Пары, которые целиком покрывает выбранное время (начало первой … конец последней).
    private var chosenPairs: Set<Int> {
        let a = minutes(start), b = minutes(end)
        var out = Set<Int>()
        for (i, bl) in store.bells.enumerated() {
            if bl.count == 2, let s = DateUtil.minutes(bl[0]), let e = DateUtil.minutes(bl[1]), s >= a, e <= b { out.insert(i) }
        }
        // время должно ровно совпадать с краями отмеченных пар
        let starts = out.compactMap { DateUtil.minutes(store.bells[$0][0]) }
        let ends = out.compactMap { DateUtil.minutes(store.bells[$0][1]) }
        guard starts.min() == a, ends.max() == b else { return [] }
        return out
    }

    private func togglePair(_ i: Int) {
        var set = chosenPairs
        if set.contains(i) { set.remove(i) } else { set.insert(i) }
        guard !set.isEmpty else { return }
        // промежуточные пары включаются сами: снимаешь со 2-й по 4-ю — значит и на 3-й
        let lo = set.min()!, hi = set.max()!
        if let a = DateUtil.minutes(store.bells[lo][0]), let e = DateUtil.minutes(store.bells[hi][1]) {
            withAnimation(.snappy) { start = time(a); end = time(e) }
        }
    }

    static let swatches = ["#9EEDB3", "#5DADEC", "#FF9F43", "#C3B1FF", "#FF7B7B", "#F4E285"]

    /// каким цветом съёмка будет, если цвет не задан сам
    private var previewColor: Color {
        if !grp.isEmpty, let h = store.groups.first(where: { $0.name == grp })?.color, let c = Color(hex: h) { return c }
        return Theme.color(for: Shoot(id: 0, date: DateUtil.key(day), title: title, kind: kind, place: "", client: "",
                                      gear: [], note: "", color: nil))
    }

    private func addGroup() {
        let n = newGroup.trimmingCharacters(in: .whitespaces)
        guard !n.isEmpty else { return }
        if !store.groups.contains(where: { $0.name.lowercased() == n.lowercased() }) {
            let used = Set(store.groups.map(\.color))
            let col = Self.swatches.first { !used.contains($0) } ?? Self.swatches[store.groups.count % Self.swatches.count]
            Task { await store.saveGroups(store.groups + [ShootGroup(name: n, color: col)]) }
        }
        grp = store.groups.first(where: { $0.name.lowercased() == n.lowercased() })?.name ?? n
        newGroup = ""
    }

    private var forecastKey: String {
        "\(DateUtil.key(day))|\(hasTime ? DateUtil.hhmm(minutes(start)) : "")|\(place)"
    }

    private func loadForecast() async {
        try? await Task.sleep(for: .milliseconds(500))  // не дёргать сервер на каждую букву места
        if Task.isCancelled { return }
        forecastLoading = true
        let w = await store.forecast(day: day, start: hasTime ? DateUtil.hhmm(minutes(start)) : nil, place: place)
        if Task.isCancelled { return }
        forecast = w
        forecastLoading = false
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
        guard !g.isEmpty, !gear.contains(where: { Qty.name($0) == Qty.name(g) }) else { return }
        gear.append(g)
        newGear = ""
    }

    private func load() {
        store.error = nil
        if let s = target.shoot {
            title = s.title; day = s.day; kind = s.kind; place = s.place; venue = s.venue ?? ""
            grp = s.grp ?? ""; colorHex = (s.color.flatMap { Color(hex: $0) } != nil) ? (s.color ?? "") : ""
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
        draft.venue = venue
        draft.grp = grp
        draft.color = colorHex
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
