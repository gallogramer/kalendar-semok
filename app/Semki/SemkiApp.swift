import SwiftUI

@main
struct SemkiApp: App {
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var phase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(store)
                .environment(\.locale, Locale(identifier: "ru_RU"))
                .task {
                    await store.requestNotifications()
                    await store.refresh()
                }
                .onChange(of: phase) { _, p in
                    if p == .active { Task { await store.refresh() } }
                }
        }
    }
}

final class Nav: ObservableObject {
    @Published var selected: Date = DateUtil.today()
    @Published var tab: Int = 0
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @StateObject private var nav = Nav()
    @State private var showSetup = false

    var body: some View {
        TabView(selection: $nav.tab) {
            Tab("День", systemImage: "calendar.day.timeline.left", value: 0) {
                DayScreen()
            }
            Tab("Период", systemImage: "list.bullet.rectangle", value: 1) {
                PeriodScreen()
            }
            Tab("Месяц", systemImage: "calendar", value: 2) {
                MonthScreen()
            }
            Tab("Пары", systemImage: "graduationcap", value: 3) {
                ScheduleScreen()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .environmentObject(nav)
        .tint(Theme.accent)
        .onAppear { showSetup = !store.configured }
        .sheet(isPresented: $showSetup) {
            SetupView().environmentObject(store)
        }
    }
}

enum Theme {
    static let accent = Color(red: 1.0, green: 0.55, blue: 0.25)
    static let pair = Color(white: 0.55)

    static let palette: [Color] = [
        Color(red: 1.0, green: 0.55, blue: 0.25),
        Color(red: 0.35, green: 0.6, blue: 1.0),
        Color(red: 0.55, green: 0.85, blue: 0.45),
        Color(red: 0.85, green: 0.45, blue: 0.95),
        Color(red: 1.0, green: 0.4, blue: 0.5),
        Color(red: 0.3, green: 0.85, blue: 0.85),
        Color(red: 1.0, green: 0.8, blue: 0.3),
    ]

    static func color(for s: Shoot) -> Color {
        let key = s.kind.isEmpty ? s.title : s.kind.lowercased()
        var h = 0
        for u in key.unicodeScalars { h = (h &* 31 &+ Int(u.value)) & 0x7fffffff }
        return palette[h % palette.count]
    }

    static var background: some View {
        LinearGradient(colors: [Color(red: 0.08, green: 0.07, blue: 0.1), Color(red: 0.12, green: 0.08, blue: 0.06)],
                       startPoint: .top, endPoint: .bottom)
            .overlay(alignment: .topTrailing) {
                Circle().fill(accent.opacity(0.25)).frame(width: 320).blur(radius: 120).offset(x: 120, y: -120)
            }
            .overlay(alignment: .bottomLeading) {
                Circle().fill(Color.blue.opacity(0.18)).frame(width: 300).blur(radius: 120).offset(x: -120, y: 80)
            }
            .ignoresSafeArea()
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
