import PhotosUI
import SwiftUI
import WidgetKit

/// Редкие настройки — всё хранится на телефоне.
enum Prefs {
    static let d = UserDefaults.standard
    static func flag(_ k: String, _ def: Bool = true) -> Bool { d.object(forKey: k) == nil ? def : d.bool(forKey: k) }
    static func int(_ k: String, _ def: Int) -> Int { d.object(forKey: k) == nil ? def : d.integer(forKey: k) }
    static var dayFrom: Int { int("dayFrom", 8) }
    static var dayTo: Int { max(int("dayTo", 24), dayFrom + 4) }
}

/// Своё фото на фоне: хранится в папке приложения, читается один раз.
enum PhotoBackground {
    static let photoIndex = 99
    static var url: URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent("background.jpg")
    }
    private static var cache: (stamp: Double, image: UIImage?)?
    static func image(stamp: Double) -> UIImage? {
        if let c = cache, c.stamp == stamp { return c.image }
        let img = UIImage(contentsOfFile: url.path)
        cache = (stamp, img)
        return img
    }
    /// Уменьшаем до размера экрана, чтобы не держать в памяти 50 мегапикселей.
    static func save(_ data: Data) -> Bool {
        guard let src = UIImage(data: data) else { return false }
        let maxSide: CGFloat = 2600
        let k = min(1, maxSide / max(src.size.width, src.size.height))
        let size = CGSize(width: src.size.width * k, height: src.size.height * k)
        let img = UIGraphicsImageRenderer(size: size).image { _ in src.draw(in: CGRect(origin: .zero, size: size)) }
        guard let jpg = img.jpegData(compressionQuality: 0.88) else { return false }
        return (try? jpg.write(to: url, options: .atomic)) != nil
    }
}

/// Три ползунка как в системном выборе цвета: оттенок, насыщенность, яркость.
/// Дорожки раскрашены — сразу видно, куда тянуть.
struct ColorSliders: View {
    @Binding var hsb: String

    var body: some View {
        let (h, s, b) = Looks.hsb(hsb)
        VStack(alignment: .leading, spacing: 14) {
            row("Оттенок", value: h, colors: stride(from: 0.0, through: 1.0, by: 1 / 12).map { Color(hue: $0, saturation: 0.9, brightness: 0.95) }) {
                hsb = Self.str($0, s, b)
            }
            row("Насыщенность", value: s, colors: [Color(hue: h, saturation: 0, brightness: max(b, 0.3)),
                                                    Color(hue: h, saturation: 1, brightness: max(b, 0.3))]) {
                hsb = Self.str(h, $0, b)
            }
            row("Яркость", value: b, colors: [Color(hue: h, saturation: s, brightness: 0.1),
                                               Color(hue: h, saturation: s, brightness: 1)]) {
                hsb = Self.str(h, s, $0)
            }
        }
        .padding(.top, 4)
    }

    static func str(_ h: Double, _ s: Double, _ b: Double) -> String {
        String(format: "%.3f,%.3f,%.3f", h, s, b)
    }

    private func row(_ title: String, value: Double, colors: [Color], set: @escaping (Double) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title).font(.subheadline)
                Spacer()
                Text("\(Int((value * 100).rounded()))").font(.caption.monospacedDigit()).foregroundStyle(.secondary)
            }
            GeometryReader { g in
                let w = g.size.width, knob: CGFloat = 26
                ZStack(alignment: .leading) {
                    Capsule().fill(LinearGradient(colors: colors, startPoint: .leading, endPoint: .trailing))
                        .frame(height: 30)
                        .overlay(Capsule().stroke(.white.opacity(0.25), lineWidth: 1))
                    Circle().fill(.white)
                        .frame(width: knob, height: knob)
                        .shadow(color: .black.opacity(0.35), radius: 3, y: 1)
                        .offset(x: 2 + (w - knob - 4) * value)
                }
                .contentShape(.rect)
                .gesture(DragGesture(minimumDistance: 0).onChanged { v in
                    set(min(max((v.location.x - knob / 2) / max(w - knob, 1), 0), 1))
                })
            }
            .frame(height: 30)
        }
    }
}

struct SettingsScreen: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    @AppStorage("look") private var look = 0
    @AppStorage("customHSB") private var customHSB = Looks.defaultHSB
    @AppStorage("still") private var still = false
    @AppStorage("glowLevel") private var glowLevel = 1.0
    @AppStorage("photoStamp") private var photoStamp = 0.0
    @AppStorage("photoBlur") private var photoBlur = 0.0
    @AppStorage("photoDim") private var photoDim = 0.45
    @State private var pick: PhotosPickerItem?
    @State private var photoError = false
    @AppStorage("startTab") private var startTab = 2
    @AppStorage("remindDay") private var remindDay = true
    @AppStorage("remind2h") private var remind2h = true
    @AppStorage("island") private var island = true
    @AppStorage("islandHours") private var islandHours = 3
    @AppStorage("haptics") private var haptics = true
    @AppStorage("widgetClear") private var widgetClear = false
    @AppStorage("dayFrom") private var dayFrom = 8
    @AppStorage("dayTo") private var dayTo = 24
    @State private var showSetup = false
    @State private var path: [String] = []

    var body: some View {
        NavigationStack(path: $path) {
            ZStack {
                Theme.background
                ScrollView {
                    VStack(alignment: .leading, spacing: 14) {
                        NavigationLink(value: "pairs") {
                            HStack(spacing: 14) {
                                Image(systemName: "graduationcap").font(.title2).foregroundStyle(Theme.accent)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Пары").font(.headline)
                                    Text(pairsSummary).font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }
                            .padding(16)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))

                        NavigationLink(value: "gear") {
                            HStack(spacing: 14) {
                                Image(systemName: "camera.aperture").font(.title2).foregroundStyle(Theme.accent)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Моя техника").font(.headline)
                                    Text(store.gearPark.prefix(6).joined(separator: " · ") + (store.gearPark.count > 6 ? " …" : ""))
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }
                            .padding(16)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))

                        NavigationLink(value: "groups") {
                            HStack(spacing: 14) {
                                Image(systemName: "folder.fill").font(.title2).foregroundStyle(Theme.accent)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Группы съёмок").font(.headline)
                                    Text(store.groups.isEmpty ? "Например, по заказчику — у группы свой цвет"
                                                              : store.groups.prefix(6).map(\.name).joined(separator: " · "))
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }
                            .padding(16)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))

                        NavigationLink(value: "kinds") {
                            HStack(spacing: 14) {
                                Image(systemName: "film.stack").font(.title2).foregroundStyle(Theme.accent)
                                VStack(alignment: .leading, spacing: 3) {
                                    Text("Типы съёмок").font(.headline)
                                    Text(store.kinds.prefix(6).joined(separator: " · ") + (store.kinds.count > 6 ? " …" : ""))
                                        .font(.caption).foregroundStyle(.secondary).lineLimit(2)
                                }
                                Spacer()
                                Image(systemName: "chevron.right").foregroundStyle(.tertiary)
                            }
                            .padding(16)
                            .contentShape(.rect)
                        }
                        .buttonStyle(.plain)
                        .glassEffect(.regular.interactive(), in: .rect(cornerRadius: 22))

                        card("Фон") {
                            HStack(spacing: 0) {
                                ForEach(Array(Theme.looks.enumerated()), id: \.offset) { i, l in
                                    VStack(spacing: 6) {
                                        Circle()
                                            .fill(RadialGradient(colors: [l.accent, l.glow, l.base], center: .topTrailing,
                                                                 startRadius: 2, endRadius: 30))
                                            .frame(width: 44, height: 44)
                                            .overlay(Circle().stroke(.white, lineWidth: look == i ? 2 : 0).padding(-4))
                                        Text(l.name).font(.caption2)
                                            .foregroundStyle(look == i ? .primary : .secondary)
                                    }
                                    .frame(maxWidth: .infinity)
                                    .contentShape(.rect)
                                    .onTapGesture { withAnimation { look = i } }
                                }
                                // свой цвет — любой оттенок ползунками
                                let c = Looks.custom(customHSB)
                                VStack(spacing: 6) {
                                    Circle()
                                        .fill(AngularGradient(colors: [.red, .yellow, .green, .cyan, .blue, .purple, .red], center: .center))
                                        .overlay(Circle().fill(RadialGradient(colors: [c.accent, c.glow, c.base], center: .topTrailing,
                                                                              startRadius: 2, endRadius: 30)).padding(5))
                                        .frame(width: 44, height: 44)
                                        .overlay(Circle().stroke(.white, lineWidth: look == Looks.customIndex ? 2 : 0).padding(-4))
                                    Text("Свой").font(.caption2)
                                        .foregroundStyle(look == Looks.customIndex ? .primary : .secondary)
                                }
                                .frame(maxWidth: .infinity)
                                .contentShape(.rect)
                                .onTapGesture { withAnimation { look = Looks.customIndex } }
                            }
                            if look == Looks.customIndex {
                                ColorSliders(hsb: $customHSB)
                            }
                            .sensoryFeedback(.selection, trigger: look) { _, _ in haptics }

                            HStack(spacing: 12) {
                                PhotosPicker(selection: $pick, matching: .images) {
                                    Label(photoStamp > 0 ? "Другое фото" : "Своё фото на фон", systemImage: "photo")
                                }
                                .buttonStyle(.glass)
                                if photoStamp > 0 {
                                    Button(look == PhotoBackground.photoIndex ? "Фото выбрано" : "Вернуть фото") {
                                        withAnimation { look = PhotoBackground.photoIndex }
                                    }
                                    .buttonStyle(.glass)
                                    .disabled(look == PhotoBackground.photoIndex)
                                }
                            }
                            if photoError {
                                Text("Не получилось открыть это фото").font(.caption).foregroundStyle(.red)
                            }

                            if look == PhotoBackground.photoIndex {
                                slider("Размытие фото", $photoBlur, 0...30)
                                slider("Затемнение", $photoDim, 0...0.85)
                            } else {
                                Toggle("Блики двигаются", isOn: Binding(get: { !still }, set: { still = !$0 }))
                                slider("Яркость бликов", $glowLevel, 0.2...1.4)
                            }
                        }

                        card("При запуске открывать") {
                            Picker("", selection: $startTab) {
                                Text("Обзор").tag(2)
                                Text("День").tag(0)
                                Text("Период").tag(1)
                            }
                            .pickerStyle(.segmented)
                        }

                        card("Шкала дня") {
                            Stepper("С \(dayFrom):00", value: $dayFrom, in: 5...12)
                            Stepper("До \(dayTo):00", value: $dayTo, in: 18...24)
                        }

                        card("Напоминания") {
                            Toggle("За сутки до съёмки", isOn: $remindDay)
                            Toggle("За 2 часа до съёмки", isOn: $remind2h)
                        }
                        .onChange(of: remindDay) { _, _ in Task { await store.refresh() } }
                        .onChange(of: remind2h) { _, _ in Task { await store.refresh() } }

                        card("Экран блокировки") {
                            Toggle("Показывать ближайшую съёмку", isOn: $island)
                            if island {
                                Picker("Появляется за", selection: $islandHours) {
                                    Text("1 час").tag(1)
                                    Text("3 часа").tag(3)
                                    Text("6 часов").tag(6)
                                }
                                .pickerStyle(.segmented)
                                Text("Карточка с таймером появляется за столько часов до начала и держится до конца съёмки.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .onChange(of: island) { _, _ in Task { await store.refresh() } }
                        .onChange(of: islandHours) { _, _ in Task { await store.refresh() } }

                        card("Виджеты") {
                            Picker("", selection: $widgetClear) {
                                Text("Цветные").tag(false)
                                Text("Прозрачные").tag(true)
                            }
                            .pickerStyle(.segmented)
                            Text(widgetClear
                                 ? "Без своего фона: под виджетом обои, сверху стекло телефона, всё белое."
                                 : "С фоном в цвет приложения. Если на телефоне включены прозрачные значки, виджеты всё равно станут стеклянными.")
                                .font(.caption).foregroundStyle(.secondary)
                            Text("Связь с виджетами: " + SharedBox.status + " · " + SharedBox.diagnosis)
                                .font(.caption2).foregroundStyle(.tertiary)
                        }
                        .onChange(of: widgetClear) { _, v in
                            SharedBox.defaults?.set(v, forKey: "widgetClear")
                            WidgetCenter.shared.reloadAllTimelines()
                        }

                        card("Отклик") {
                            Toggle("Вибрация при нажатиях", isOn: $haptics)
                        }

                        card("Связь с ботом") {
                            if let t = store.lastSync {
                                Text("Обновлено в " + DateUtil.fmt("HH:mm", t)).font(.callout).foregroundStyle(.secondary)
                            }
                            if let e = store.error { Text(e).font(.callout).foregroundStyle(.red) }
                            HStack {
                                Button("Обновить") { Task { await store.refresh() } }.buttonStyle(.glass)
                                Button("Подключение") { showSetup = true }.buttonStyle(.glass)
                            }
                        }

                        Text("Съёмки · версия \(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "1.0")")
                            .font(.caption).foregroundStyle(.tertiary)
                            .frame(maxWidth: .infinity)
                    }
                    .padding()
                    .padding(.bottom, 100)
                }
            }
            .navigationTitle("Настройки")
            .navigationDestination(for: String.self) { v in
                if v == "gear" { GearScreen() } else if v == "kinds" { GearScreen(kinds: true) } else if v == "groups" { GroupsScreen() } else { ScheduleScreen() }
            }
            .sheet(isPresented: $showSetup) { SetupView().environmentObject(store) }
            .onChange(of: pick) { _, item in
                guard let item else { return }
                Task {
                    let data = try? await item.loadTransferable(type: Data.self)
                    if let data, PhotoBackground.save(data) {
                        photoError = false
                        photoStamp = Date().timeIntervalSince1970
                        withAnimation { look = PhotoBackground.photoIndex }
                    } else {
                        photoError = true
                    }
                    pick = nil
                }
            }
            .onAppear {
                if UserDefaults.standard.bool(forKey: "openPairs") && path.isEmpty { path = ["pairs"] }
                if UserDefaults.standard.bool(forKey: "openGear") && path.isEmpty { path = ["gear"] }
                if UserDefaults.standard.bool(forKey: "openKinds") && path.isEmpty { path = ["kinds"] }
                if UserDefaults.standard.bool(forKey: "openGroups") && path.isEmpty { path = ["groups"] }
            }
        }
    }

    private var pairsSummary: String {
        let short = ["Пн", "Вт", "Ср", "Чт", "Пт", "Сб", "Вс"]
        let parts = (1...7).compactMap { i -> String? in
            guard let l = store.week[String(i)], !l.isEmpty else { return nil }
            return short[i - 1] + " " + l.map(String.init).joined(separator: ",")
        }
        return parts.isEmpty ? "Пар не отмечено — нажми, чтобы отметить" : parts.joined(separator: " · ")
    }

    private func slider(_ t: String, _ v: Binding<Double>, _ r: ClosedRange<Double>) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(t).font(.subheadline)
            Slider(value: v, in: r)
        }
    }

    private func card<C: View>(_ title: String, @ViewBuilder _ content: () -> C) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(title).font(.headline)
            content()
        }
        .tint(Theme.accent)
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .glassEffect(.regular, in: .rect(cornerRadius: 22))
    }
}


/// Парк техники: что вообще есть, из этого выбирается «что взять» на съёмку. Общий список с ботом.
/// Список, который Слава правит сам: техника или типы съёмок (общие с ботом).
struct GearScreen: View {
    var kinds = false
    @EnvironmentObject var store: Store
    @State private var items: [String] = []
    @State private var newItem = ""

    var body: some View {
        List {
            Section {
                HStack {
                    TextField(kinds ? "Добавить: подкаст, рилс, каталог…" : "Добавить: камера, объектив, свет…", text: $newItem)
                        .onSubmit(add)
                    Button(action: add) { Image(systemName: "plus.circle.fill").font(.title2) }
                        .disabled(newItem.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } footer: {
                Text(kinds ? "Эти типы показываются плашками в карточке съёмки и кнопками в боте. Порядок — перетаскиванием, удалить — смахни влево."
                           : "Из этого списка выбираешь «что взять» в карточке съёмки и в боте. Порядок — перетаскиванием, удалить — смахни влево.")
            }
            Section((kinds ? "Мои типы · " : "Моя техника · ") + "\(items.count)") {
                ForEach(items, id: \.self) { Text($0) }
                    .onDelete { items.remove(atOffsets: $0); push() }
                    .onMove { items.move(fromOffsets: $0, toOffset: $1); push() }
            }
            Section {
                Button("Вернуть стандартный список") { items = kinds ? defaultKinds : gearPresets; push() }
                    .foregroundStyle(.secondary)
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle(kinds ? "Типы съёмок" : "Моя техника")
        .toolbar { EditButton() }
        .onAppear { items = kinds ? store.kinds : store.gearPark }
    }

    private func add() {
        let g = newItem.trimmingCharacters(in: .whitespaces)
        guard !g.isEmpty, !items.contains(where: { $0.lowercased() == g.lowercased() }) else { newItem = ""; return }
        items.append(g); newItem = ""; push()
    }

    private func push() { Task { kinds ? await store.saveKinds(items) : await store.saveGear(items) } }
}


/// Группы съёмок: название, общий цвет и все съёмки группы.
struct GroupsScreen: View {
    @EnvironmentObject var store: Store
    @State private var items: [ShootGroup] = []
    @State private var newName = ""
    @State private var edit: EditTarget?

    var body: some View {
        List {
            Section {
                HStack {
                    TextField("Новая группа — например, имя заказчика", text: $newName).onSubmit(add)
                    Button(action: add) { Image(systemName: "plus.circle.fill").font(.title2) }
                        .disabled(newName.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            } footer: {
                Text("У всех съёмок группы общий цвет (если у съёмки не задан свой). Группу выбираешь в карточке съёмки или в боте.")
            }
            ForEach($items) { $g in
                Section {
                    ColorPicker("Цвет группы", selection: Binding(get: { Color(hex: g.color) ?? .gray },
                                                                  set: { g.color = $0.hex; push() }), supportsOpacity: false)
                    let ss = store.shoots(inGroup: g.name)
                    if ss.isEmpty {
                        Text("Пока нет съёмок").foregroundStyle(.secondary).font(.callout)
                    }
                    ForEach(ss) { s in
                        Button { edit = EditTarget(shoot: s, date: s.day) } label: {
                            HStack {
                                Circle().fill(Theme.color(for: s)).frame(width: 8, height: 8)
                                Text(s.title).lineLimit(1)
                                Spacer()
                                Text(DateUtil.fmt("d MMM", s.day) + (s.start.map { " · \($0)" } ?? ""))
                                    .font(.caption.monospacedDigit()).foregroundStyle(.secondary)
                            }
                        }
                        .buttonStyle(.plain)
                    }
                    Button("Удалить группу", role: .destructive) {
                        items.removeAll { $0.name == g.name }; push()
                    }
                    .font(.callout)
                } header: {
                    HStack {
                        Circle().fill(Color(hex: g.color) ?? .gray).frame(width: 10, height: 10)
                        Text(g.name)
                    }
                }
            }
        }
        .scrollContentBackground(.hidden)
        .background(Theme.background)
        .navigationTitle("Группы съёмок")
        .sheet(item: $edit) { t in ShootEditor(target: t).environmentObject(store) }
        .onAppear { items = store.groups }
    }

    private func add() {
        let n = newName.trimmingCharacters(in: .whitespaces)
        newName = ""
        guard !n.isEmpty, !items.contains(where: { $0.name.lowercased() == n.lowercased() }) else { return }
        let used = Set(items.map(\.color))
        let col = ShootEditor.swatches.first { !used.contains($0) } ?? ShootEditor.swatches[items.count % ShootEditor.swatches.count]
        items.append(ShootGroup(name: n, color: col)); push()
    }

    private func push() { let v = items; Task { await store.saveGroups(v) } }
}
