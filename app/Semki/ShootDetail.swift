import SwiftUI

/// Что открывается по нажатию на плашку: у существующей съёмки — подробная карточка,
/// у новой — сразу редактор.
struct ShootSheet: View {
    let target: EditTarget
    @EnvironmentObject var store: Store
    @State private var editing = false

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
        .presentationDetents([.medium, .large])
        .presentationDragIndicator(.visible)
    }

    @ViewBuilder private func content(_ s: Shoot) -> some View {
        let c = Theme.color(for: s)
        VStack(alignment: .leading, spacing: 16) {
            // шапка
            VStack(alignment: .leading, spacing: 6) {
                if !s.kind.isEmpty {
                    Text(s.kind.uppercased()).font(.caption.weight(.semibold)).foregroundStyle(c).tracking(1)
                }
                Text(s.title).font(.largeTitle.weight(.semibold)).fixedSize(horizontal: false, vertical: true)
                Text(when(s)).font(.title3.monospacedDigit()).foregroundStyle(.secondary)
            }
            .padding(.top, 8)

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

            // техника
            if !s.gear.isEmpty {
                block {
                    Label("Что взять", systemImage: "bag.fill").font(.subheadline.weight(.semibold))
                    FlowChips(items: s.gear)
                }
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
            .glassEffect(.regular, in: .rect(cornerRadius: 22))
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
            LazyVGrid(columns: [GridItem(.fixed(180), spacing: 12), GridItem(.fixed(180))], spacing: 12) {
                ForEach(Array(Self.samples.enumerated()), id: \.offset) { _, w in
                    WeatherCard(w: w).frame(width: 360).fixedSize(horizontal: false, vertical: true)
                        .scaleEffect(0.5).frame(width: 180, height: 235)
                }
            }
            .padding(.top, 60)
        }
        .background(Theme.background)
    }
}
