import SwiftUI

/// Редкие настройки — всё хранится на телефоне.
enum Prefs {
    static let d = UserDefaults.standard
    static func flag(_ k: String, _ def: Bool = true) -> Bool { d.object(forKey: k) == nil ? def : d.bool(forKey: k) }
    static func int(_ k: String, _ def: Int) -> Int { d.object(forKey: k) == nil ? def : d.integer(forKey: k) }
    static var dayFrom: Int { int("dayFrom", 8) }
    static var dayTo: Int { max(int("dayTo", 24), dayFrom + 4) }
}

/// Цвет фона: основа, свечение бликов и акцент кнопок.
struct Look {
    let name: String
    let accent: Color
    let glow: Color
    let deep: Color
    let base: Color
}

struct SettingsScreen: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    @AppStorage("look") private var look = 0
    @AppStorage("still") private var still = false
    @AppStorage("glowLevel") private var glowLevel = 1.0
    @AppStorage("startTab") private var startTab = 2
    @AppStorage("remindDay") private var remindDay = true
    @AppStorage("remind2h") private var remind2h = true
    @AppStorage("island") private var island = true
    @AppStorage("islandHours") private var islandHours = 3
    @AppStorage("haptics") private var haptics = true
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

                        card("Цвет фона") {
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
                            }
                            .sensoryFeedback(.selection, trigger: look) { _, _ in haptics }
                            Toggle("Блики двигаются", isOn: Binding(get: { !still }, set: { still = !$0 }))
                            VStack(alignment: .leading, spacing: 4) {
                                Text("Яркость бликов").font(.subheadline)
                                Slider(value: $glowLevel, in: 0.2...1.4)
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

                        card("Островок вверху экрана") {
                            Toggle("Показывать ближайшую съёмку", isOn: $island)
                            if island {
                                Picker("Появляется за", selection: $islandHours) {
                                    Text("1 час").tag(1)
                                    Text("3 часа").tag(3)
                                    Text("6 часов").tag(6)
                                }
                                .pickerStyle(.segmented)
                                Text("Появляется за столько часов до начала и держится до конца съёмки.")
                                    .font(.caption).foregroundStyle(.secondary)
                            }
                        }
                        .onChange(of: island) { _, _ in Task { await store.refresh() } }
                        .onChange(of: islandHours) { _, _ in Task { await store.refresh() } }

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
            .navigationDestination(for: String.self) { _ in ScheduleScreen() }
            .sheet(isPresented: $showSetup) { SetupView().environmentObject(store) }
            .onAppear {
                if UserDefaults.standard.bool(forKey: "openPairs") && path.isEmpty { path = ["pairs"] }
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
