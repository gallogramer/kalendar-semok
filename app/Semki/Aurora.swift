import SwiftUI

enum Bloom: String {
    case sage, rose, ocean, ember, twilight, plum
    var tint: Color {
        switch self {
        case .sage: return Color(red: 0.64, green: 0.86, blue: 0.78)
        case .rose: return Color(red: 1, green: 0.48, blue: 0.79)
        case .ocean: return Color(red: 0.24, green: 0.47, blue: 1)
        case .ember: return Color(red: 1, green: 0.42, blue: 0.21)
        case .twilight: return Color(red: 1, green: 0.67, blue: 0.45)
        case .plum: return Color(red: 0.93, green: 0.28, blue: 0.68)
        }
    }
}

struct LightField: View {
    var style: Bloom
    var body: some View {
        GeometryReader { g in
            let w = g.size.width
            let h = g.size.height
            let tint = style.tint
            ZStack {
                switch style {
                case .twilight:
                    LinearGradient(colors: [Color(red: 0.17, green: 0.21, blue: 0.35), Color(red: 0.34, green: 0.39, blue: 0.53), Color(red: 0.58, green: 0.49, blue: 0.55), Color(red: 1, green: 0.59, blue: 0.32)], startPoint: .top, endPoint: .bottom)
                    Ellipse().fill(Color(red: 0.99, green: 0.35, blue: 0.10)).frame(width: w*0.81, height: h*0.16).blur(radius: h*0.06).offset(y: h*0.45)
                    Ellipse().fill(.black.opacity(0.94)).frame(width: w*0.52, height: h*0.105).blur(radius: h*0.047).offset(y: h*0.424)
                case .ember:
                    LinearGradient(colors: [Color(red: 0.86, green: 0.33, blue: 0.13),Color(red: 0.65, green: 0.23, blue: 0.15)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    Ellipse().fill(Color(red: 0.12, green: 0.25, blue: 0.96)).frame(width: w*0.78, height: h*0.61).blur(radius: h*0.17).offset(x: w*0.36, y: h*0.16)
                default:
                    let center: Color = style == .rose ? Color(red: 0.44, green: 0.015, blue: 0.23) : (style == .plum ? Color(red: 0.14, green: 0.01, blue: 0.13) : Color(red: 0.013, green: 0.029, blue: 0.086))
                    RadialGradient(colors: [center, center.opacity(0.94), tint.opacity(style == .rose ? 0.98 : 0.72), tint], center: UnitPoint(x: 0.46, y: style == .plum ? 0.78 : 0.55), startRadius: 0, endRadius: max(w,h)*0.78)
                    if style == .plum {
                        LinearGradient(colors: [tint, Color.indigo.opacity(0.5), .clear, .clear], startPoint: .top, endPoint: .bottom)
                    }
                    if style == .rose || style == .sage {
                        LinearGradient(colors: [.white.opacity(0.29), .clear, .clear, .white.opacity(0.20)], startPoint: .topLeading, endPoint: .bottomTrailing)
                    }
                }
            }.frame(width: w, height: h).clipped()
        }.allowsHitTesting(false)
    }
}

extension View {
    func bloom(_ style: Bloom, _ radius: CGFloat = 32) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background { LightField(style: style) }
            .clipShape(shape)
            .overlay(shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.44), .clear, style.tint.opacity(0.72)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1).allowsHitTesting(false))
            .contentShape(shape)
    }
    func aurora(_ hue: Color, radius: CGFloat = 25, power: Double = 0.34) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background {
            ZStack {
                Color(white: 0.045)
                LinearGradient(colors: [hue.opacity(power), .clear, hue.opacity(power*0.55)], startPoint: .topLeading, endPoint: .bottomTrailing)
                shape.strokeBorder(hue.opacity(0.57), lineWidth: 6).blur(radius: 11)
                shape.strokeBorder(hue.opacity(0.34), lineWidth: 0.8)
            }.clipShape(shape)
        }.contentShape(shape)
    }
}

struct Orbit: View {
    let hue: Color
    var selected = true
    var body: some View {
        GeometryReader { g in
            let r = g.size.width
            ZStack {
                hue
                LinearGradient(colors: [.white.opacity(0.88), .clear, .black.opacity(0.8), .white.opacity(0.80)], startPoint: .topLeading, endPoint: .bottomTrailing)
                Capsule().fill(Color.black.opacity(selected ? 0.35 : 0.94))
                    .frame(width: r*0.55, height: r*1.25)
                    .rotationEffect(.degrees(24)).blur(radius: r*0.16)
                Circle().strokeBorder(hue, lineWidth: r*0.10).blur(radius: r*0.085)
                if selected { Color.white.opacity(0.46) } else { Color.black.opacity(0.33) }
            }.frame(width: r, height: g.size.height).clipShape(Circle())
            .overlay(Circle().strokeBorder(.white.opacity(selected ? 0.95 : 0.22), lineWidth: selected ? 1.5 : 0.6))
        }.allowsHitTesting(false)
    }
}

struct Exposure: View {
    var body: some View { LightField(style: .plum) }
}

struct FloatingDock: View {
    @ObservedObject var nav: Nav
    let add: () -> Void
    var body: some View {
        HStack(spacing: 2) {
            item(2, "Обзор", "square.grid.2x2.fill")
            item(0, "День", "clock")
            item(1, "Период", "calendar")
            item(3, "Настройки", "slider.horizontal.3")
        }.padding(6).glassEffect(.regular, in: .capsule)
        .padding(.trailing, 70)
        .overlay(alignment: .trailing) {
            Button(action: add) {
                Image(systemName: "plus").font(.title2.weight(.medium)).foregroundStyle(.black)
                    .frame(width: 57, height: 57).background(.white, in: Circle())
                    .shadow(color: .white.opacity(0.27), radius: 12)
            }.accessibilityLabel("Новая съёмка")
        }.padding(.horizontal, 16).padding(.bottom, 3)
        .background(LinearGradient(colors: [.clear, .black.opacity(0.85)], startPoint: .top, endPoint: .bottom).ignoresSafeArea())
        .buttonStyle(.plain)
    }
    private func item(_ id: Int, _ text: String, _ icon: String) -> some View {
        Button { nav.tab = id } label: {
            Image(systemName: icon).font(.system(size: 19, weight: .regular))
                .frame(maxWidth: .infinity, minHeight: 45)
                .background(.white.opacity(nav.tab == id ? 0.23 : 0), in: Capsule())
                .foregroundStyle(.white).contentShape(Rectangle())
        }.accessibilityLabel(text).accessibilityAddTraits(nav.tab == id ? .isSelected : [])
    }
}

struct Masthead: View {
    let title: String
    let code: String
    var body: some View {
        HStack {
            Text(title).font(.system(size: 27, weight: .medium)).tracking(-0.8)
            Spacer()
            Text(code).font(.subheadline).foregroundStyle(.secondary)
        }.padding(.vertical, 5)
    }
}

struct DateCover: View {
    @EnvironmentObject var nav: Nav
    let open: () -> Void
    var body: some View {
        let d = nav.selected
        HStack {
            Button(action: open) {
                VStack(alignment: .leading, spacing: -3) {
                    Text(DateUtil.fmt("EEEE", d).capitalized).font(.system(size: 25, weight: .thin))
                    Text(DateUtil.fmt("d MMMM", d)).font(.system(size: 35, weight: .bold)).tracking(-1)
                }
            }.buttonStyle(.plain)
            Spacer()
            Button { nav.selected = DateUtil.today() } label: {
                Image(systemName: "location.fill").frame(width: 42, height: 42)
            }.accessibilityLabel("Сегодня").glassEffect(.regular.interactive(), in: .circle)
            Button(action: open) {
                Image(systemName: "calendar").frame(width: 42, height: 42)
            }.accessibilityLabel("Открыть месяц").glassEffect(.regular.interactive(), in: .circle)
        }.tint(.white)
    }
}

struct SphereStrip: View {
    @EnvironmentObject var nav: Nav
    @EnvironmentObject var store: Store
    var body: some View {
        HStack(spacing: 5) {
            ForEach(-2...2, id: \.self) { i in
                let d = DateUtil.add(i, to: nav.selected)
                let hue: Color = [Color.orange, .mint, .indigo, .pink, .cyan][i+2]
                Button { withAnimation(.snappy) { nav.selected = d } } label: {
                    ZStack {
                        Orbit(hue: hue, selected: i == 0)
                        VStack(spacing: 1) {
                            Text(DateUtil.fmt("EEEEEE", d)).font(.system(size: 10))
                            Text(DateUtil.fmt("d", d)).font(.system(size: 20, weight: .medium))
                            HStack(spacing: 2) {
                                if !store.shoots(on: d).isEmpty { Circle().frame(width: 4,height: 4) }
                                if !store.pairs(on: d).isEmpty { Capsule().frame(width: 7,height: 3) }
                            }.frame(height: 4)
                        }.foregroundStyle(i == 0 ? Color.black : Color.white)
                    }.aspectRatio(1, contentMode: .fit)
                }.buttonStyle(.plain).accessibilityLabel(DateUtil.fmt("EEEE, d MMMM", d))
            }
        }.gesture(DragGesture(minimumDistance: 30).onEnded { v in
            if abs(v.translation.width) > abs(v.translation.height) {
                withAnimation(.snappy) { nav.selected = DateUtil.add(v.translation.width < 0 ? 5 : -5, to: nav.selected) }
            }
        })
    }
}
struct DayTotals: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    var body: some View {
        let d = nav.selected
        let shoots = store.shoots(on: d)
        let pairs = store.pairs(on: d)
        let windows = store.freeWindows(on: d)
        let edits = store.edits(on: d)
        let deadlines = store.deadlines(on: d)
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                tile("Съёмки", shoots.count, .sage, shoots.compactMap { $0.startMin })
                tile("Пары", pairs.count, .rose, pairs.map { $0.startMin })
            }
            HStack(spacing: 8) {
                tile("Свободные окна", windows.count, .ocean, windows.map { $0.0 })
                tile("Монтаж и сдача", edits.count + deadlines.count, .ember, [], symbol: "film.stack")
            }
        }
    }
    private func tile(_ label: String, _ count: Int, _ style: Bloom, _ minutes: [Int], symbol: String? = nil) -> some View {
        Button { nav.tab = 0 } label: {
            VStack(alignment: .leading, spacing: 7) {
                Text(label).font(.system(size: 15, weight: .regular)).lineLimit(1).minimumScaleFactor(0.72)
                if let symbol {
                    HStack { Spacer(); Image(systemName: symbol).font(.title3.weight(.thin)) }.frame(height: 24)
                } else {
                    HourTrace(minutes: minutes, style: style).frame(height: 24)
                }
                HStack(alignment: .lastTextBaseline) {
                    Text(String(count)).font(.system(size: 36, weight: .light))
                    Spacer(minLength: 2)
                    if let m = minutes.min() {
                        Text("с " + DateUtil.hhmm(m)).font(.caption).lineLimit(1).minimumScaleFactor(0.7)
                    } else { Image(systemName: "arrow.up.right").font(.caption) }
                }
            }.foregroundStyle(.white).padding(.horizontal, 18).padding(.vertical, 14)
                .frame(maxWidth: .infinity, alignment: .leading).bloom(style, 31)
        }.buttonStyle(.plain)
    }
}

struct HourTrace: View {
    let minutes: [Int]
    let style: Bloom
    var body: some View {
        Canvas { ctx, size in
            let w = size.width
            let mid = size.height/2
            if style == .sage {
                let line = Path(roundedRect: CGRect(x: 0, y: mid-2, width: w, height: 4), cornerRadius: 2)
                ctx.fill(line, with: .linearGradient(Gradient(colors: [.white.opacity(0.15), .white, .pink]), startPoint: .zero, endPoint: CGPoint(x: w, y: 0)))
            }
            for i in 0..<24 {
                let x = (CGFloat(i)+0.5)*w/24
                let active = minutes.contains { $0/60 == i }
                if style == .rose {
                    let r: CGFloat = active ? 3.2 : 1.1
                    ctx.fill(Path(ellipseIn: CGRect(x:x-r,y:mid-r,width:r*2,height:r*2)),with:.color(.white.opacity(active ? 1 : 0.52)))
                } else if style == .ocean || active {
                    let h: CGFloat = active ? 22 : 11
                    ctx.fill(Path(roundedRect: CGRect(x:x-1,y:mid-h/2,width:2,height:h),cornerRadius:1),with:.color(active ? .yellow : .white.opacity(0.35)))
                }
            }
        }.accessibilityHidden(true)
    }
}
struct MatrixClock: View {
    let value: String
    private static let digits = [
        [14,17,17,17,17,17,14], [4,12,4,4,4,4,14], [14,17,1,2,4,8,31],
        [30,1,1,14,1,1,30], [2,6,10,18,31,2,2], [31,16,16,30,1,1,30],
        [14,16,16,30,17,17,14], [31,1,2,4,8,8,8], [14,17,17,14,17,17,14],
        [14,17,17,15,1,1,14], [0,4,4,0,4,4,0]
    ]
    var body: some View {
        if value.contains(":") {
            Canvas { context, size in
                let step = min(size.width / CGFloat(value.count * 6), size.height / 7)
                let left = (size.width - CGFloat(value.count * 6 - 1) * step) / 2
                for (i, character) in value.enumerated() {
                    let rows = Self.digits[character.wholeNumberValue ?? 10]
                    for y in 0..<7 {
                        for x in 0..<5 where rows[y] & (16 >> x) != 0 {
                            let rect = CGRect(x: left + CGFloat(i*6+x)*step, y: CGFloat(y)*step, width: step*0.74, height: step*0.74)
                            context.fill(Path(ellipseIn: rect), with: .color(.white))
                        }
                    }
                }
            }.frame(height: 42).accessibilityLabel(Text(value))
        } else {
            Text(value).font(.system(size: 42, weight: .light))
        }
    }
}
