import SwiftUI
import WebKit
import Combine

@main
struct PulseApp: App {
    @StateObject private var music = Music()
    var body: some Scene {
        WindowGroup { Root().environmentObject(music).preferredColorScheme(.dark).tint(.white) }
    }
}

struct Wave: View {
    let moving: Bool
    @Environment(\.accessibilityReduceMotion) var reduced
    var body: some View {
        TimelineView(.animation(minimumInterval: 1/24, paused: reduced || !moving)) { tl in
            Canvas { ctx, size in
                let phase = tl.date.timeIntervalSinceReferenceDate * 1.8
                for i in 0..<94 {
                    let t = Double(i)/93
                    let amp = sin(.pi*t) * (0.55 + 0.25*sin(17*t+phase) + 0.2*cos(29*t-phase))
                    for j in -7...7 {
                        let y = 0.5 + Double(j) * amp/16 + 0.09*sin(10*t+phase)
                        let r = CGFloat(j == 0 ? 1.05 : 0.72)
                        let rect = CGRect(x:CGFloat(t)*(size.width-2),y:CGFloat(y)*size.height,width:2*r,height:2*r)
                        ctx.fill(Path(ellipseIn: rect),with:.color(.white.opacity(0.85-0.08*Double(abs(j)))))
                    }
                }
            }
        }.accessibilityHidden(true)
    }
}

struct Root: View {
    @EnvironmentObject var m: Music
    @Environment(\.scenePhase) var phase
    @AppStorage("palette") var palette = 0
    @State private var help = false
    private let timer = Timer.publish(every: 1.2, on: .main, in: .common).autoconnect()
    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()
            VStack(spacing:0) {
                browserTools
                ZStack {
                    WebSurface(view:m.site)
                    if let w = m.popup { WebSurface(view:w).id(ObjectIdentifier(w)) }
                    if let err = m.error {
                        VStack(spacing:22) {
                            Image(systemName:"wifi.exclamationmark").font(.largeTitle)
                            Text(err).multilineTextAlignment(.center)
                            Button("Повторить") { m.error = nil; m.active.load(URLRequest(url:m.active.url ?? Music.home)) }.buttonStyle(.glass)
                            Link("Открыть Яндекс Музыку", destination:Music.home)
                        }.padding(26).frame(maxWidth:.infinity,maxHeight:.infinity).background(.black)
                    }
                }
            }.allowsHitTesting(m.browser).accessibilityHidden(!m.browser)
            if !m.browser {
                Home(palette:$palette,help:$help).background(Color.black.ignoresSafeArea())
                if m.player { Player().background(Color.black.ignoresSafeArea()).transition(.move(edge:.bottom)) }
            }
        }.buttonStyle(.plain)
        .sheet(isPresented:$m.search) { Search().presentationDetents([.medium,.large]) }
        .sheet(isPresented:$help) { Help().presentationDetents([.large]) }
        .onReceive(timer) { _ in if phase == .active { m.refresh() } }
        .onAppear {
            if CommandLine.arguments.contains("-player") { m.player = true }
            if CommandLine.arguments.contains("-find") { m.search = true }
            if CommandLine.arguments.contains("-info") { help = true }
        }
    }
    private var browserTools: some View {
        HStack(spacing: 13) {
            Button { if m.popup != nil { m.closePopup() } else { m.browser = false } } label: {
                Image(systemName:m.popup == nil ? "chevron.down" : "xmark").frame(width:36,height:40)
            }.accessibilityLabel("Свернуть")
            VStack(alignment:.leading,spacing:2) {
                Text(m.popup == nil ? m.pageName : "Яндекс ID").font(.headline)
                Text(m.host).font(.caption2).foregroundStyle(.secondary)
            }.lineLimit(1).minimumScaleFactor(0.7)
            Spacer()
            if m.loading { ProgressView().controlSize(.small) }
            Button { if m.active.canGoBack { m.active.goBack() } else { m.browser = false } } label: {
                Image(systemName:"chevron.left").frame(width:32,height:40)
            }.accessibilityLabel("Назад")
            Menu {
                Button("Главная Яндекс Музыки",systemImage:"house") { m.site.load(URLRequest(url: Music.home)) }
                Button("Обновить",systemImage:"arrow.clockwise") { m.active.reload() }
                Button(m.original ? "Оформление Пульса" : "Исходное оформление",systemImage:"paintpalette") { m.original.toggle(); m.refresh() }
                Link("Открыть Яндекс Музыку отдельно",destination:Music.home)
            } label: { Image(systemName:"ellipsis.circle").font(.title2).frame(width:38,height:40) }
        }.padding(.horizontal,12).padding(.vertical,6).background(.black)
    }
}

struct Home: View {
    @EnvironmentObject var m: Music
    @Binding var palette: Int
    @Binding var help: Bool
    let styles: [Bloom] = [.twilight,.plum,.ocean,.sage,.ember]
    let names = ["Закат","Неон","Океан","Мята","Огонь"]
    var body: some View {
        ScrollView(showsIndicators:false) {
            VStack(spacing:12) {
                HStack(spacing:10) {
                    VStack(alignment:.leading,spacing:0) {
                        Text("Яндекс Музыка").font(.system(size:17,weight:.light)).foregroundStyle(.secondary)
                        Text("Пульс").font(.system(size:42,weight:.bold)).tracking(-1.6)
                    }
                    Spacer()
                    Button { help = true } label: { Image(systemName:"ellipsis").frame(width:42,height:42) }
                        .glassEffect(.regular.interactive(),in:.circle).accessibilityLabel("Об этом приложении")
                    Button { m.open("profile") } label: { Image(systemName:"person").frame(width:42,height:42) }
                        .glassEffect(.regular.interactive(),in:.circle).accessibilityLabel("Яндекс ID")
                }.padding(.bottom,6)
                hero
                HStack(spacing:8) {
                    tile("Коллекция","heart",.sage) { m.open("library") }
                    tile("Поиск","magnifyingglass",.rose) { m.search = true }
                }
                HStack(spacing:8) {
                    tile("Книги и подкасты","books.vertical",.ocean) { m.open("books") }
                    tile("Плеер","waveform",.ember) { withAnimation(.snappy) { m.player = true } }
                }
                HStack {
                    Text("Цвет волны").font(.title3.weight(.medium))
                    Spacer()
                    Text(names[palette]).font(.subheadline).foregroundStyle(.secondary)
                }.padding(.top,10)
                HStack(spacing:10) {
                    ForEach(styles.indices,id:\.self) { i in
                        Button { palette = i } label: {
                            Orbit(hue:styles[i].tint,selected:palette == i).aspectRatio(1,contentMode:.fit)
                                .overlay { if palette == i { Image(systemName:"checkmark").foregroundStyle(.black) } }
                        }.accessibilityLabel(names[i])
                    }
                }
                Button { m.open("site") } label: {
                    Label("Открыть Яндекс Музыку",systemImage:"arrow.up.right").font(.subheadline)
                        .frame(maxWidth:.infinity).padding(.vertical,15)
                }.glassEffect(.regular.interactive(),in:.capsule).padding(.top,8)
            }.padding(.horizontal,17).padding(.vertical,12)
        }.safeAreaInset(edge:.bottom) {
            if !m.track.title.isEmpty { Mini() }
        }
    }
    var hero: some View {
        VStack(alignment:.leading, spacing:9) {
            HStack {
                Text(m.track.playing ? "Сейчас играет" : "Персональная станция").font(.subheadline)
                Spacer()
                Image(systemName:"arrow.up.right")
            }.foregroundStyle(.white.opacity(0.87))
            Text(m.track.title.isEmpty ? "Моя волна" : m.track.title)
                .font(.system(size:34,weight:.medium)).tracking(-1.2).lineLimit(2).minimumScaleFactor(0.67)
            if !m.track.artist.isEmpty { Text(m.track.artist).font(.subheadline).lineLimit(1) }
            Wave(moving:m.track.playing).frame(height:74)
            HStack {
                Spacer()
                Button {
                    if m.track.ready && !m.track.title.isEmpty { m.command("toggle") } else { m.open("wave") }
                } label: {
                    Label(m.track.playing ? "Пауза" : "Слушать",systemImage:m.track.playing ? "pause.fill" : "play.fill")
                        .font(.callout.weight(.medium)).padding(.horizontal,22).frame(height:47)
                }.glassEffect(.regular.interactive(),in:.capsule)
                Spacer()
            }
        }.padding(23).frame(maxWidth:.infinity,alignment:.leading)
        .bloom(styles[palette],43)
        .onTapGesture { m.open("wave") }
    }
    private func tile(_ title:String,_ icon:String,_ style:Bloom,action:@escaping ()->Void)->some View {
        Button(action:action) {
            VStack(alignment:.leading,spacing:21) {
                Text(title).font(.system(size:16,weight:.medium)).lineLimit(1).minimumScaleFactor(0.71)
                HStack(alignment:.bottom) {
                    Image(systemName:icon).font(.system(size:32,weight:.light))
                    Spacer()
                    Image(systemName:"arrow.up.right").font(.footnote)
                }
            }.padding(18).frame(maxWidth:.infinity,minHeight:121,alignment:.leading).bloom(style,32)
        }
    }
}

struct Mini: View {
    @EnvironmentObject var m: Music
    var body: some View {
        HStack {
            Button { m.player = true } label: {
                HStack {
                    Image(systemName:"waveform").frame(width:35)
                    VStack(alignment:.leading) {
                        Text(m.track.title).font(.subheadline.bold())
                        Text(m.track.artist).font(.caption).foregroundStyle(.secondary)
                    }.lineLimit(1)
                    Spacer()
                }
            }
            Button { m.command("toggle") } label: { Image(systemName:m.track.playing ? "pause.fill" : "play.fill").frame(width:42,height:46) }
            Button { m.command("next") } label: { Image(systemName:"forward.fill").frame(width:40,height:46) }
        }.padding(8).glassEffect(.regular,in:.capsule).padding(.horizontal,16)
    }
}

struct Player: View {
    @EnvironmentObject var m: Music
    var body: some View {
        VStack(spacing:18) {
            HStack {
                Button { withAnimation(.snappy) { m.player = false } } label: { Image(systemName:"chevron.down").frame(width:44,height:44) }.glassEffect(.regular,in:.circle)
                Spacer()
                Text("Плеер").font(.headline)
                Spacer()
                Button { m.open("site") } label: { Image(systemName:"arrow.up.right").frame(width:44,height:44) }.glassEffect(.regular,in:.circle)
            }
            Spacer(minLength:0)
            ZStack {
                LightField(style:.plum)
                if let url = m.track.cover {
                    AsyncImage(url:url) { phase in
                        if let image = phase.image { image.resizable().scaledToFill() }
                        else { Wave(moving:m.track.playing).padding(22) }
                    }
                } else { Wave(moving:m.track.playing).padding(22) }
            }.aspectRatio(1, contentMode:.fit).clipShape(RoundedRectangle(cornerRadius:42))
            Text(m.track.title.isEmpty ? "Выбери музыку" : m.track.title).font(.title.weight(.medium)).lineLimit(2).multilineTextAlignment(.center)
            if m.track.title.isEmpty {
                Text("Запусти трек в Яндекс Музыке, затем сверни страницу стрелкой вниз.").font(.subheadline).foregroundStyle(.secondary).multilineTextAlignment(.center)
                Button("Открыть музыку") { m.open("site") }.buttonStyle(.glass).controlSize(.large)
            } else {
                Text(m.track.artist).foregroundStyle(.secondary).lineLimit(1)
                ProgressView(value:m.track.progress).tint(.white)
                Text(m.track.time).font(.caption.monospacedDigit())
                HStack(spacing:30) {
                    Button { m.command("prev") } label: { Image(systemName:"backward.fill") }
                    Button { m.command("toggle") } label: {
                        Image(systemName:m.track.playing ? "pause.fill" : "play.fill").frame(width:72,height:72).background(.white,in:.circle).foregroundStyle(.black)
                    }
                    Button { m.command("next") } label: { Image(systemName:"forward.fill") }
                }.font(.title2)
                Button("Нравится",systemImage:"heart") { m.command("like") }.buttonStyle(.glass)
            }
            Spacer(minLength:0)
        }.padding(.horizontal,24).padding(.vertical,8)
    }
}

struct Search: View {
    @EnvironmentObject var m: Music
    var body: some View {
        VStack(alignment:.leading, spacing:20) {
            Text("Поиск").font(.largeTitle.bold())
            HStack {
                Image(systemName:"magnifyingglass")
                TextField("Трек, альбом или артист",text:$m.term).submitLabel(.search).onSubmit { submit() }
            }.padding(20).bloom(.plum,27)
            Button("Искать в Яндекс Музыке") { submit() }.buttonStyle(.glass).controlSize(.large)
            Spacer()
        }.padding(22).padding(.top,20).presentationDragIndicator(.visible)
    }
    func submit() { m.open(m.term.trimmingCharacters(in:.whitespacesAndNewlines).isEmpty ? "search" : "query") }
}

struct Help: View {
    @EnvironmentObject var m: Music
    @Environment(\.dismiss) var dismiss
    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment:.leading,spacing:20) {
                    Text("Подключение").font(.largeTitle.bold())
                    Text("Пульс — неофициальный клиент. Каталог, аккаунт и звук предоставляет веб-версия Яндекс Музыки.")
                    Text("Открой профиль и войди на странице Яндекса. Для смены аккаунта используй меню профиля на сайте. Доступ зависит от региона, подписки и поддержки веб-плеера на устройстве.")
                    Button("Открыть профиль") { dismiss(); m.open("profile") }.buttonStyle(.glass)
                    Text("Управление").font(.title2.bold())
                    Text("Стрелка вниз возвращает на главный экран. Если плеер сайта не передал название или кнопки, продолжай слушать на его странице. Через меню можно отключить оформление или открыть официальный сервис отдельно.")
                    Link("Яндекс Музыка",destination:Music.home).underline()
                }.padding(22)
            }.toolbar { Button("Готово") { dismiss() } }
        }
    }
}
