import SwiftUI

@main
struct SemkiApp: App {
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            Group {
                if UserDefaults.standard.bool(forKey: "livePreview") { LivePreview() } else { RootView() }
            }
                .environmentObject(store)
                .environment(\.locale, Locale(identifier: "ru_RU"))
                .task {
                    await store.requestNotifications()
                    await store.refresh()
                }
                .onChange(of: phase) { _, p in
                    if p == .active {
                        Task { await store.refresh() }
                        if UserDefaults.standard.bool(forKey: "openNew") {
                            NotificationCenter.default.post(name: .openNewShoot, object: nil)
                        }
                    }
                }
        }
    }
}

final class Nav: ObservableObject {
    @Published var selected: Date = DateUtil.today()
    @Published var tab: Int = UserDefaults.standard.string(forKey: "startTab").flatMap { Int($0) } ?? 2
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @StateObject private var nav = Nav()
    @State private var showSetup = false

    var body: some View {
        TabView(selection: $nav.tab) {
            Tab("Обзор", systemImage: "square.grid.2x2", value: 2) {
                HomeScreen()
            }
            Tab("День", systemImage: "calendar.day.timeline.left", value: 0) {
                DayScreen()
            }
            Tab("Период", systemImage: "list.bullet.rectangle", value: 1) {
                PeriodScreen()
            }
            Tab("Пары", systemImage: "graduationcap", value: 3) {
                ScheduleScreen()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .environment(\.timeZone, DateUtil.cal.timeZone)
        .environment(\.calendar, DateUtil.cal)
        .environmentObject(nav)
        .tint(Theme.accent)
        .fontWeight(.light)
        .preferredColorScheme(.dark)
        .onAppear { showSetup = !store.configured }
        .sheet(isPresented: $showSetup) {
            SetupView().environmentObject(store)
        }
    }
}

enum Theme {
    /// мятный — как плашка «Идёт учёт» в референсе
    static let accent = Color(red: 0.62, green: 0.93, blue: 0.70)
    /// янтарный — круглая кнопка паузы
    static let amber = Color(red: 0.78, green: 0.55, blue: 0.16)
    static let teal = Color(red: 0.20, green: 0.62, blue: 0.55)
    static let pair = Color(white: 0.62)

    static let palette: [Color] = [
        Color(red: 0.62, green: 0.93, blue: 0.70),
        Color(red: 0.45, green: 0.85, blue: 0.90),
        Color(red: 0.90, green: 0.70, blue: 0.35),
        Color(red: 0.75, green: 0.70, blue: 1.00),
        Color(red: 1.00, green: 0.62, blue: 0.60),
        Color(red: 0.55, green: 0.75, blue: 1.00),
        Color(red: 0.95, green: 0.90, blue: 0.60),
    ]

    static func color(for s: Shoot) -> Color {
        let key = s.kind.isEmpty ? s.title : s.kind.lowercased()
        var h = 0
        for u in key.unicodeScalars { h = (h &* 31 &+ Int(u.value)) & 0x7fffffff }
        return palette[h % palette.count]
    }

    static var background: some View { LightLeakBackground() }
}

/// Тёмный фон с мятно-бирюзовыми световыми бликами «крестом», медленно дышит.
struct LightLeakBackground: View {
    var body: some View {
        TimelineView(.animation(minimumInterval: 1 / 20)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            GeometryReader { g in
                let w = g.size.width, h = g.size.height
                ZStack {
                    Color(red: 0.01, green: 0.04, blue: 0.04)
                    beam(width: w * 0.42, length: h * 1.6, angle: 38 + sin(t / 9) * 4)
                        .offset(x: w * 0.18 + CGFloat(sin(t / 7)) * 14, y: -h * 0.05)
                    beam(width: w * 0.34, length: h * 1.5, angle: -42 + cos(t / 11) * 4)
                        .offset(x: -w * 0.12, y: h * 0.05 + CGFloat(cos(t / 8)) * 18)
                    Circle()
                        .fill(Theme.teal.opacity(0.55))
                        .frame(width: w * 1.1)
                        .blur(radius: 120)
                        .offset(x: w * 0.3, y: -h * 0.32)
                    Circle()
                        .fill(Color(red: 0.05, green: 0.35, blue: 0.30).opacity(0.7))
                        .frame(width: w)
                        .blur(radius: 110)
                        .offset(x: -w * 0.35, y: h * 0.38)
                    LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
                }
                .frame(width: w, height: h)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private func beam(width: CGFloat, length: CGFloat, angle: Double) -> some View {
        Capsule()
            .fill(LinearGradient(colors: [.clear, Theme.teal.opacity(0.7), Color(red: 0.75, green: 1, blue: 0.95).opacity(0.85),
                                          Theme.teal.opacity(0.7), .clear],
                                 startPoint: .leading, endPoint: .trailing))
            .frame(width: width, height: length)
            .blur(radius: 46)
            .rotationEffect(.degrees(angle))
            .opacity(0.55)
    }
}

/// Плашка-статус в духе «Идёт учёт».
struct Pill: View {
    let text: String
    var color: Color = Theme.accent
    var body: some View {
        Text(text)
            .font(.footnote.weight(.medium))
            .foregroundStyle(.black.opacity(0.85))
            .padding(.horizontal, 12)
            .padding(.vertical, 5)
            .background(color, in: .capsule)
    }
}

struct SetupView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var server = ""
    @State private var token = ""
    @State private var checking = false

    var body: some View {
        NavigationStack {
            Form {
                Section {
                    Text("Открой бота @slava_semki_bot, отправь /link и перенеси сюда адрес сервера и ключ.")
                        .font(.callout)
                        .foregroundStyle(.secondary)
                }
                Section("Сервер") {
                    TextField("https://…", text: $server)
                        .textInputAutocapitalization(.never)
                        .keyboardType(.URL)
                        .autocorrectionDisabled()
                }
                Section("Ключ") {
                    TextField("ключ из бота", text: $token)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                        .font(.system(.body, design: .monospaced))
                }
                if let e = store.error {
                    Section { Text(e).foregroundStyle(.red) }
                }
            }
            .navigationTitle("Подключение")
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button(checking ? "…" : "Готово") {
                        checking = true
                        store.server = server
                        store.token = token
                        Task {
                            await store.refresh()
                            checking = false
                            if store.error == nil { dismiss() }
                        }
                    }
                    .disabled(server.isEmpty || token.isEmpty || checking)
                }
            }
            .onAppear { server = store.server; token = store.token }
        }
        .presentationDetents([.large])
        .interactiveDismissDisabled(!store.configured)
    }
}
