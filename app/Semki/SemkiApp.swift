import SwiftUI

@main
struct SemkiApp: App {
    @StateObject private var store = Store()
    @Environment(\.scenePhase) private var phase

    init() {
        // для снимков экрана: -demoLook N выбирает цвет фона
        if let v = UserDefaults.standard.string(forKey: "demoLook"), let i = Int(v) {
            UserDefaults.standard.set(i, forKey: "look")
        }
        // для снимков экрана: -demoPhoto YES кладёт на фон пробную картинку
        if UserDefaults.standard.bool(forKey: "demoPhoto") {
            let size = CGSize(width: 1200, height: 2600)
            let img = UIGraphicsImageRenderer(size: size).image { ctx in
                let cg = ctx.cgContext
                let colors = [UIColor(red: 0.95, green: 0.55, blue: 0.30, alpha: 1).cgColor,
                              UIColor(red: 0.35, green: 0.20, blue: 0.55, alpha: 1).cgColor,
                              UIColor(red: 0.05, green: 0.10, blue: 0.25, alpha: 1).cgColor] as CFArray
                let g = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: [0, 0.5, 1])!
                cg.drawLinearGradient(g, start: .zero, end: CGPoint(x: size.width, y: size.height), options: [])
                UIColor(white: 1, alpha: 0.9).setFill()
                cg.fillEllipse(in: CGRect(x: 700, y: 350, width: 260, height: 260))
                UIColor(white: 0, alpha: 0.85).setFill()
                cg.fill(CGRect(x: 0, y: 1900, width: size.width, height: 700))
            }
            if let d = img.jpegData(compressionQuality: 0.9), PhotoBackground.save(d) {
                UserDefaults.standard.set(Date().timeIntervalSince1970, forKey: "photoStamp")
                UserDefaults.standard.set(PhotoBackground.photoIndex, forKey: "look")
            }
        }
    }

    var body: some Scene {
        WindowGroup {
            Group {
                if UserDefaults.standard.bool(forKey: "widgetPreview") { WidgetPreview() }
                else if UserDefaults.standard.bool(forKey: "livePreview") { LivePreview() } else { RootView() }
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
    @Published var tab: Int = { let t = Prefs.int("startTab", 2); return [0, 1, 2, 3].contains(t) ? t : 2 }()
}

struct RootView: View {
    @EnvironmentObject var store: Store
    @StateObject private var nav = Nav()
    @State private var showSetup = false
    @AppStorage("look") private var look = 0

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
            Tab("Настройки", systemImage: "gearshape", value: 3) {
                SettingsScreen()
            }
        }
        .tabBarMinimizeBehavior(.onScrollDown)
        .environment(\.timeZone, DateUtil.cal.timeZone)
        .environment(\.calendar, DateUtil.cal)
        .environmentObject(nav)
        .id(look)
        .tint(Theme.accent)
        .fontWeight(.light)
        .preferredColorScheme(.dark)
        .onAppear { showSetup = !store.configured }
        .onOpenURL { url in
            switch url.host {
            case "new":
                nav.tab = 2
                UserDefaults.standard.set(true, forKey: "openNew")
                NotificationCenter.default.post(name: .openNewShoot, object: nil)
            case "day":
                nav.selected = DateUtil.today(); nav.tab = 0
            default:
                nav.selected = DateUtil.today(); nav.tab = 2
            }
        }
        .sheet(isPresented: $showSetup) {
            SetupView().environmentObject(store)
        }
    }
}

enum Theme {
    static let looks: [Look] = [
        Look(name: "Мята", accent: Color(red: 0.62, green: 0.93, blue: 0.70), glow: Color(red: 0.20, green: 0.62, blue: 0.55),
             deep: Color(red: 0.05, green: 0.35, blue: 0.30), base: Color(red: 0.01, green: 0.04, blue: 0.04)),
        Look(name: "Океан", accent: Color(red: 0.55, green: 0.80, blue: 1.00), glow: Color(red: 0.16, green: 0.42, blue: 0.80),
             deep: Color(red: 0.05, green: 0.16, blue: 0.42), base: Color(red: 0.01, green: 0.02, blue: 0.06)),
        Look(name: "Закат", accent: Color(red: 1.00, green: 0.72, blue: 0.45), glow: Color(red: 0.85, green: 0.38, blue: 0.20),
             deep: Color(red: 0.42, green: 0.10, blue: 0.12), base: Color(red: 0.05, green: 0.02, blue: 0.02)),
        Look(name: "Сирень", accent: Color(red: 0.82, green: 0.72, blue: 1.00), glow: Color(red: 0.50, green: 0.32, blue: 0.85),
             deep: Color(red: 0.24, green: 0.10, blue: 0.40), base: Color(red: 0.03, green: 0.02, blue: 0.06)),
        Look(name: "Графит", accent: Color(red: 0.88, green: 0.88, blue: 0.90), glow: Color(red: 0.38, green: 0.40, blue: 0.44),
             deep: Color(red: 0.16, green: 0.17, blue: 0.19), base: Color(red: 0.02, green: 0.02, blue: 0.03)),
    ]
    /// при своём фото акцент мятный
    static var look: Look {
        let i = Prefs.int("look", 0)
        return looks[(0..<looks.count).contains(i) ? i : 0]
    }
    /// акцент кнопок — по выбранному фону
    static var accent: Color { look.accent }
    /// янтарный — круглая кнопка паузы
    static let amber = Color(red: 0.78, green: 0.55, blue: 0.16)
    static var teal: Color { look.glow }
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
    @AppStorage("look") private var lookIndex = 0
    @AppStorage("still") private var still = false
    @AppStorage("glowLevel") private var glowLevel = 1.0
    @AppStorage("photoStamp") private var photoStamp = 0.0
    @AppStorage("photoBlur") private var photoBlur = 0.0
    @AppStorage("photoDim") private var photoDim = 0.45
    var body: some View {
        if lookIndex == PhotoBackground.photoIndex, let img = PhotoBackground.image(stamp: photoStamp) {
            GeometryReader { g in
                Image(uiImage: img)
                    .resizable()
                    .scaledToFill()
                    .frame(width: g.size.width, height: g.size.height)
                    .clipped()
                    .blur(radius: photoBlur)
                    .overlay(Color.black.opacity(photoDim))
                    .overlay(LinearGradient(colors: [.clear, .black.opacity(0.5)], startPoint: .center, endPoint: .bottom))
            }
            .ignoresSafeArea()
            .allowsHitTesting(false)
        } else {
            leaks
        }
    }

    @ViewBuilder private var leaks: some View {
        let l = Theme.looks[(0..<Theme.looks.count).contains(lookIndex) ? lookIndex : 0]
        let k = min(max(glowLevel, 0.2), 1.4)
        TimelineView(.animation(minimumInterval: 1 / 20, paused: still)) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            GeometryReader { g in
                let w = g.size.width, h = g.size.height
                ZStack {
                    l.base
                    beam(l, k, width: w * 0.42, length: h * 1.6, angle: 38 + sin(t / 9) * 4)
                        .offset(x: w * 0.18 + CGFloat(sin(t / 7)) * 14, y: -h * 0.05)
                    beam(l, k, width: w * 0.34, length: h * 1.5, angle: -42 + cos(t / 11) * 4)
                        .offset(x: -w * 0.12, y: h * 0.05 + CGFloat(cos(t / 8)) * 18)
                    Group {
                    Circle()
                        .fill(l.glow.opacity(0.55))
                        .frame(width: w * 1.1)
                        .blur(radius: 120)
                        .offset(x: w * 0.3, y: -h * 0.32)
                    Circle()
                        .fill(l.deep.opacity(0.7))
                        .frame(width: w)
                        .blur(radius: 110)
                        .offset(x: -w * 0.35, y: h * 0.38)
                    }
                    .opacity(min(k, 1))
                    LinearGradient(colors: [.clear, .black.opacity(0.55)], startPoint: .center, endPoint: .bottom)
                }
                .frame(width: w, height: h)
            }
        }
        .ignoresSafeArea()
        .allowsHitTesting(false)
    }

    private func beam(_ l: Look, _ k: Double, width: CGFloat, length: CGFloat, angle: Double) -> some View {
        Capsule()
            .fill(LinearGradient(colors: [.clear, l.glow.opacity(0.7), l.accent.opacity(0.85),
                                          l.glow.opacity(0.7), .clear],
                                 startPoint: .leading, endPoint: .trailing))
            .frame(width: width, height: length)
            .blur(radius: 46)
            .rotationEffect(.degrees(angle))
            .opacity(0.55 * k)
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

