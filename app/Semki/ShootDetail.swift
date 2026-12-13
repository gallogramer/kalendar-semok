import SwiftUI

/// Что открывается по нажатию на плашку: у существующей съёмки — подробная карточка,
/// у новой — сразу редактор.
struct ShootSheet: View {
    let target: EditTarget
    @EnvironmentObject var store: Store
    @State private var editing = UserDefaults.standard.bool(forKey: "editMode")   // для снимков экрана

    var body: some View {
        if target.shoot == nil || editing {
            ShootEditor(target: target)
                .presentationDetents([.large])
        } else {
            ShootDetail(target: target) { withAnimation(.snappy) { editing = true } }
        }
    }
}

/// Все данные о съёмке, только для просмотра. Править — кнопкой-шестерёнкой.
struct ShootDetail: View {
    let target: EditTarget
    let onEdit: () -> Void
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) private var dismiss
    @State private var detent: PresentationDetent = UserDefaults.standard.bool(forKey: "sheetLarge") ? .large : .medium

    /// свежая версия из загруженных данных
    private var s: Shoot? {
        guard let t = target.shoot else { return nil }
        return store.shoots.first { $0.id == t.id } ?? t
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                if let s {
                    content(s)
                        .padding(.horizontal, 18)
                        .padding(.bottom, 40)
                }
            }
            .background(Theme.background)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button { dismiss() } label: { Image(systemName: "xmark") }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button(action: onEdit) { Image(systemName: "gearshape.fill") }
                        .accessibilityLabel("Изменить")
                }
            }
        }
        .presentationDetents([.medium, .large], selection: $detent)
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder private func content(_ s: Shoot) -> some View {
        let c = Theme.color(for: s)
        VStack(alignment: .leading, spacing: 16) {
            // шапка
            VStack(alignment: .leading, spacing: 6) {
                if !s.kind.isEmpty {
                    Text(s.kind.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.white.opacity(0.89)).tracking(1)
                }
                Text(s.title).font(.largeTitle.weight(.medium)).fixedSize(horizontal: false, vertical: true)
                Text(when(s)).font(.title3.monospacedDigit()).foregroundStyle(.white)
            }
            .padding(.top, 8)
            .background {
                LightField(style: .twilight).clipShape(RoundedRectangle(cornerRadius: 28))
                    .padding(.horizontal, -13).padding(.bottom, -10)
            }

            let pc = store.conflicts(s)
            if !pc.isEmpty {
                row("exclamationmark.triangle.fill", "Попадает на " + pc.map { "\($0.n) пару (\($0.start)–\($0.end))" }.joined(separator: ", "),
                    tint: .yellow)
            }

            // где и погода
            if !s.place.isEmpty || s.venue == "in" || s.venue == "out" {
                block {
                    if !s.place.isEmpty { row("mappin.and.ellipse", s.place) }
                    if s.venue == "in" { row("house.fill", "В помещении") }
                    if s.venue == "out" { row("tree.fill", "На улице") }
                    if s.venue == "out", store.weather(for: s) == nil {
                        Text("Прогноз появится за 2 недели до съёмки").font(.caption).foregroundStyle(.secondary)
                    }
                }
            }

            if let w = store.weather(for: s) {
                WeatherCard(w: w)
            }

            // люди и группа
            if !s.client.isEmpty || !(s.grp ?? "").isEmpty {
                block {
                    if !s.client.isEmpty { row("person.fill", s.client) }
                    if let g = s.grp, !g.isEmpty { row("folder.fill", "Группа «\(g)»", tint: c) }
                }
            }

            // сборы: техника этой съёмки + общая подготовка, с галочками
            if !store.checklist(s).isEmpty {
                PrepChecklist(shoot: s)
            }

            // сдача и монтаж
            if s.deadline != nil || s.editDate != nil {
                block {
                    if let d = s.deadline, let n = s.daysLeft {
                        row("flag.checkered", "Сдать до " + DateUtil.fmt("d MMMM", DateUtil.day(d))
                            + (n < 0 ? " · просрочено" : n == 0 ? " · сегодня" : " · через \(n) дн."), tint: Theme.due)
                    }
                    if let e = s.editDate {
                        let t = s.editStart.map { a in " · \(a)–" + (s.editEnd ?? "") } ?? ""
                        row("scissors", "Монтаж " + DateUtil.fmt("d MMMM", DateUtil.day(e)) + t, tint: Theme.amber)
                    }
                }
            }

            if !s.note.isEmpty {
                block {
                    Label("Комментарий", systemImage: "text.alignleft").font(.subheadline.weight(.semibold))
                    Text(s.note).font(.body).textSelection(.enabled)
                }
            }

            Button(action: onEdit) {
                Label("Изменить", systemImage: "gearshape.fill").frame(maxWidth: .infinity)
            }
            .buttonStyle(.glass)
            .controlSize(.large)
            .padding(.top, 6)
        }
    }

    private func when(_ s: Shoot) -> String {
        var t = DateUtil.fmt("EEEE, d MMMM", s.day)
        if let a = s.start {
            t += " · " + a + (s.end.map { "–\($0)" } ?? "")
            if let x = s.startMin, let y = s.endMin, y > x {
                let m = y - x
                t += " · " + (m % 60 == 0 ? "\(m / 60) ч" : m < 60 ? "\(m) мин" : "\(m / 60) ч \(m % 60) мин")
            }
        } else {
            t += " · весь день"
        }
        return t
    }

    private func deg(_ t: Int) -> String { t > 0 ? "+\(t)°" : "\(t)°" }

    private func row(_ icon: String, _ text: String, tint: Color? = nil) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 10) {
            Image(systemName: icon).foregroundStyle(tint ?? Theme.accent).frame(width: 22)
            Text(text).foregroundStyle(tint ?? .primary)
        }
        .font(.body)
    }

    private func block<C: View>(@ViewBuilder _ c: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 10) { c() }
            .padding(16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .aurora(.indigo, radius: 25)
    }
}

/// Сборы на съёмку: что взять и что проверить. Галочки общие с ботом.
struct PrepChecklist: View {
    let shoot: Shoot
    @EnvironmentObject var store: Store

    var body: some View {
        let cnt = store.checkedCount(shoot)
        let done = Set(shoot.checked ?? [])
        let take = shoot.gear
        let check = store.checklist(shoot).filter { !take.contains($0) }
        VStack(alignment: .leading, spacing: 12) {
            HStack(alignment: .firstTextBaseline) {
                Label("Сборы", systemImage: "bag.fill").font(.headline)
                Spacer()
                Text(cnt.done == cnt.all ? "всё готово" : "\(cnt.done) из \(cnt.all)")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(cnt.done == cnt.all ? Theme.accent : .secondary)
            }
            ProgressView(value: Double(cnt.done), total: Double(max(cnt.all, 1)))
                .tint(Theme.accent)
            if !take.isEmpty {
                section("Взять", take, done)
            }
            if !check.isEmpty {
                section("Проверить", check, done)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .aurora(.indigo, radius: 25)
        .sensoryFeedback(.selection, trigger: shoot.checked ?? [])
    }

    private func section(_ title: String, _ items: [String], _ done: Set<String>) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(title.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(.secondary).tracking(0.8)
                .padding(.top, 4).padding(.bottom, 2)
            ForEach(items, id: \.self) { it in
                let on = done.contains(it)
                let q = Qty.split(it)
                Button {
                    Task { await store.toggleCheck(it, in: shoot) }
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: on ? "checkmark.circle.fill" : "circle")
                            .font(.title3)
                            .foregroundStyle(on ? Theme.accent : .secondary)
                            .contentTransition(.symbolEffect(.replace))
                        Text(q.name)
                            .strikethrough(on, color: .secondary)
                            .foregroundStyle(on ? .secondary : .primary)
                        Spacer()
                        if q.n > 1 {
                            Text("×\(q.n)")
                                .font(.subheadline.monospacedDigit().weight(.semibold))
                                .padding(.horizontal, 8).padding(.vertical, 2)
                                .glassEffect(.regular, in: .capsule)
                        }
                    }
                    .padding(.vertical, 7)
                    .contentShape(.rect)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

/// Плашки только для чтения, с переносом строк.
struct FlowChips: View {
    let items: [String]
    var body: some View {
        ChipFlow(items: items, selected: []) { _ in }
            .allowsHitTesting(false)
    }
}


/// Все виды карточки погоды — для проверки на снимках (флаг -weatherGallery).
struct WeatherGallery: View {
    static let samples: [Weather] = [
        ("sun", true, "ясно", 3), ("partly", true, "малооблачно", 1), ("cloud", true, "пасмурно", -2),
        ("fog", true, "туман", 0), ("rain", true, "дождь", 5), ("snow", true, "снег", -10),
        ("storm", true, "гроза", 12), ("sun", false, "ясно", -14),
    ].map { k, d, w, t in
        Weather(icon: "", word: w, temp: t, feels: t - 4, wind: 4, rain: 40, hour: "19:00", text: "",
                kind: k, day: d, lo: t - 3, hi: t + 4)
    }

    var body: some View {
        ScrollView {
            VStack(spacing: 16) {
                ForEach(Array(Self.samples.enumerated()), id: \.offset) { _, w in
                    WeatherCard(w: w)
                }
            }
            .padding(.horizontal, 18)
            .padding(.top, 60)
        }
        .background(Theme.background)
    }
}
