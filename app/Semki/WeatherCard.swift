import SwiftUI

/// Погода на время съёмки — стеклянная карточка: небо под погоду, объёмный матовый значок,
/// крупная тонкая цифра и минимум/максимум дня.
struct WeatherCard: View {
    let w: Weather

    private var kind: String { w.kind ?? "cloud" }
    private var night: Bool { w.day == false }
    private var photo: String {
        if night && (kind == "sun" || kind == "partly") { return "night" }
        return kind == "drizzle" ? "rain" : kind
    }

    var body: some View {
        // размеры сняты с референсов (кадр 1200×1500) и заданы долями ширины W
        GeometryReader { g in
            let W = g.size.width, H = g.size.height
            let cw = W * 0.325, ch = W * 0.554
            ZStack {
                Text(w.word.uppercased())
                    .font(.system(size: max(W * 0.033, 13), weight: .bold))
                    .tracking(0.3)
                    .position(x: W / 2, y: H * 0.131)
                card(W: W, cw: cw, ch: ch)
                    .position(x: W / 2, y: H * 0.486)
                Text("Погода на съёмке")
                    .font(.system(size: max(W * 0.032, 13), weight: .bold))
                    .position(x: W / 2, y: H * 0.748)
                Text(details)
                    .font(.system(size: max(W * 0.016, 9)))
                    .multilineTextAlignment(.center)
                    .lineSpacing(1)
                    .frame(width: W * 0.8)
                    .position(x: W / 2, y: H * 0.955)
            }
            .foregroundStyle(.white)
            .frame(width: W, height: H)
            .background {
                Image(uiImage: UIImage(named: "wx_\(photo).jpg") ?? UIImage())
                    .resizable().scaledToFill()
                    .frame(width: W, height: H).clipped()
            }
        }
        .aspectRatio(0.8, contentMode: .fit)
        .clipShape(.rect(cornerRadius: 28))
    }

    /// матовая стеклянная карточка: настоящее стекло системы (блики, объём, преломление фона)
    private func card(W: CGFloat, cw: CGFloat, ch: CGFloat) -> some View {
        let inset = W * 0.0067, winH = W * 0.263
        return GlassEffectContainer {
            ZStack(alignment: .top) {
                // окно со значком — стекло темнее и плотнее
                ZStack(alignment: .topLeading) {
                    WeatherIcon(kind: kind, night: night, size: W * iconShare)
                        .frame(width: cw - 2 * inset, height: winH)
                        .offset(y: winH * 0.06)
                    Text("На улице")
                        .font(.system(size: max(W * 0.02, 9), weight: .bold))
                        .padding(.leading, W * 0.034).padding(.top, W * 0.03)
                }
                .frame(width: cw - 2 * inset, height: winH)
                .clipShape(.rect(cornerRadius: W * 0.042))
                .glassEffect(.regular.tint(.black.opacity(0.32)), in: .rect(cornerRadius: W * 0.042))
                .modifier(GlassRim(radius: W * 0.042, depth: 4, dark: true))
                .padding(.top, inset + 3)

                Text(deg(w.temp))
                    .font(.system(size: W * 0.125, weight: .thin))
                    .monospacedDigit()
                    .position(x: cw / 2, y: W * 0.382)
                if let lo = w.lo, let hi = w.hi {
                    Text("мин \(deg(lo))   макс \(deg(hi))")
                        .font(.system(size: max(W * 0.02, 9)))
                        .position(x: cw / 2, y: W * 0.515)
                }
            }
            .frame(width: cw, height: ch)
            .glassEffect(.clear.tint(.white.opacity(0.04)), in: .rect(cornerRadius: W * 0.05))
            .modifier(GlassRim(radius: W * 0.05, depth: 6, dark: false))
        }
    }

    /// ширина значка в долях W (сняты с референсов: облако ~0.21, солнце ~0.12)
    private var iconShare: CGFloat {
        switch kind {
        case "sun": return night ? 0.12 : 0.125
        case "snow": return 0.17
        case "fog": return 0.17
        default: return 0.2
        }
    }

    private var details: String {
        var p = ["на \(w.hour)", "ощущается \(deg(w.feels))", "ветер \(w.wind) м/с"]
        if let r = w.rain, r > 0 { p.append("осадки \(r)%") }
        return p.joined(separator: " · ")
    }

    private func deg(_ t: Int) -> String { "\(t)°" }
}

/// Объёмная кромка толстого стекла: яркий скос сверху-слева, тень снизу-справа,
/// блики внутри и видимая толщина пластины снизу.
struct GlassRim: ViewModifier {
    let radius: CGFloat
    var depth: CGFloat = 6
    var dark = false

    func body(content: Content) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        content
            // толщина пластины снизу
            .background {
                ZStack {
                    shape.fill(Color(white: 0.75).opacity(0.35)).offset(y: depth)
                    shape.fill(Color(white: 0.95).opacity(0.5)).offset(y: depth * 0.5)
                }
                .shadow(color: .black.opacity(0.35), radius: depth * 3, y: depth * 3)
            }
            // скос кромки: светлый сверху-слева, тёмный снизу-справа
            .overlay {
                shape.strokeBorder(
                    AngularGradient(stops: [
                        .init(color: .white.opacity(0.95), location: 0.0),
                        .init(color: .white.opacity(0.15), location: 0.18),
                        .init(color: .white.opacity(0.05), location: 0.35),
                        .init(color: .white.opacity(0.6), location: 0.5),
                        .init(color: .white.opacity(0.1), location: 0.68),
                        .init(color: .white.opacity(0.25), location: 0.85),
                        .init(color: .white.opacity(0.95), location: 1.0),
                    ], center: .center, angle: .degrees(215)),
                    lineWidth: 2.5)
            }
            // внутренний объём: светлая фаска сверху и тень снизу
            .overlay {
                ZStack {
                    shape.stroke(.white.opacity(0.7), lineWidth: 6).blur(radius: 4).offset(x: 3, y: 4).mask(shape)
                    shape.stroke(.black.opacity(dark ? 0.45 : 0.3), lineWidth: 10).blur(radius: 8).offset(x: -4, y: -6).mask(shape)
                    // блик сверху слева и отражение снизу справа
                    shape.fill(RadialGradient(colors: [.white.opacity(0.5), .clear], center: UnitPoint(x: 0.22, y: 0.0),
                                              startRadius: 0, endRadius: radius * 3.2))
                    shape.fill(RadialGradient(colors: [.white.opacity(0.25), .clear], center: UnitPoint(x: 0.85, y: 1.0),
                                              startRadius: 0, endRadius: radius * 2.6))
                }
                .allowsHitTesting(false)
            }
    }
}

/// Небо под погоду: градиент и размытые облака.
private struct Sky: View {
    /// один цвет-оттенок погоды для стекла
    static func tint(_ kind: String, _ night: Bool) -> Color {
        Sky(kind: kind, night: night).colors[0]
    }

    let kind: String
    let night: Bool

    var colors: [Color] {
        if night && (kind == "sun" || kind == "partly") { return [hex(0x0E1630), hex(0x2B3A5C)] }
        switch kind {
        case "sun": return [hex(0x2F6DB8), hex(0x8DB8E6)]
        case "partly": return [hex(0x46739F), hex(0xA9C2DB)]
        case "fog": return [hex(0x6E6656), hex(0xB8AE98)]
        case "drizzle", "rain": return [hex(0x34494C), hex(0x86A09F)]
        case "snow": return [hex(0x5F6F8C), hex(0xB9C5D8)]
        case "storm": return [hex(0x0D121B), hex(0x37424F)]
        default: return night ? [hex(0x1C222B), hex(0x4A525C)] : [hex(0x4B535E), hex(0x98A1AB)]
        }
    }

    var body: some View {
        ZStack {
            LinearGradient(colors: colors, startPoint: .top, endPoint: .bottom)
            // мягкие облака/дымка на фоне
            Ellipse().fill(.white.opacity(kind == "sun" ? 0.35 : 0.18))
                .frame(width: 260, height: 120).blur(radius: 40).offset(x: -90, y: 150)
            Ellipse().fill(.white.opacity(kind == "storm" ? 0.10 : 0.22))
                .frame(width: 220, height: 110).blur(radius: 45).offset(x: 110, y: 40)
            if kind == "storm" {
                Ellipse().fill(hex(0xBFD8FF).opacity(0.25)).frame(width: 90, height: 300).blur(radius: 30).offset(x: 40)
            }
        }
    }
}

/// Объёмные стеклянные значки погоды (картинки wxi_*.png с прозрачным фоном).
struct WeatherIcon: View {
    let kind: String
    var night = false
    var size: CGFloat = 120

    private var name: String {
        switch kind {
        case "sun": return night ? "night" : "sun"
        case "partly": return night ? "night" : "partly"
        case "drizzle": return "rain"
        case "cloud", "fog", "rain", "snow", "storm": return kind
        default: return "cloud"
        }
    }

    var body: some View {
        Image(uiImage: UIImage(named: "wxi_\(name).png") ?? UIImage())
            .resizable()
            .scaledToFit()
            .frame(width: size, height: size)
            .modifier(Float())
    }
}

/// лёгкое покачивание значка
private struct Float: ViewModifier {
    func body(content: Content) -> some View {
        content.phaseAnimator([0.0, 1.0]) { c, p in
            c.offset(y: -4 + 8 * p)
        } animation: { _ in .easeInOut(duration: 3) }
    }
}

/// Облако из кругов: матовое, светлее сверху, с мягкой тенью.
private struct FrostCloud: View {
    var body: some View {
        CloudShape()
            .fill(LinearGradient(colors: [.white.opacity(0.97), hex(0xC9D3E0).opacity(0.92), hex(0x93A2B8).opacity(0.9)],
                                 startPoint: .top, endPoint: .bottom))
            .overlay(CloudShape().fill(.white.opacity(0.35)).blur(radius: 6).mask(CloudShape()).offset(y: -6))
            .shadow(color: .black.opacity(0.25), radius: 10, y: 6)
    }
}

private struct CloudShape: Shape {
    func path(in r: CGRect) -> Path {
        let w = r.width, h = r.height
        var p = Path()
        p.addRoundedRect(in: CGRect(x: r.minX, y: r.minY + h * 0.5, width: w, height: h * 0.5),
                         cornerSize: CGSize(width: h * 0.25, height: h * 0.25))
        p.addEllipse(in: CGRect(x: r.minX + w * 0.08, y: r.minY + h * 0.32, width: w * 0.36, height: h * 0.6))
        p.addEllipse(in: CGRect(x: r.minX + w * 0.28, y: r.minY, width: w * 0.5, height: h * 0.85))
        p.addEllipse(in: CGRect(x: r.minX + w * 0.58, y: r.minY + h * 0.28, width: w * 0.34, height: h * 0.6))
        return p
    }
}

private struct Sun: View {
    let size: CGFloat
    var body: some View {
        Circle()
            .fill(RadialGradient(colors: [hex(0xFFC34A), hex(0xFF9A2E), hex(0xF26A1B)],
                                 center: .init(x: 0.35, y: 0.3), startRadius: 2, endRadius: size * 0.7))
            .frame(width: size, height: size)
            .background(Circle().fill(hex(0xFFB347)).blur(radius: 18).opacity(0.8))
    }
}

private struct Moon: View {
    let size: CGFloat
    var body: some View {
        Circle()
            .fill(RadialGradient(colors: [hex(0xFFF6D8), hex(0xE6D9A8)], center: .init(x: 0.35, y: 0.3),
                                 startRadius: 2, endRadius: size * 0.7))
            .frame(width: size, height: size)
            .mask(Circle().frame(width: size, height: size)
                .overlay(Circle().frame(width: size * 0.8).offset(x: size * 0.32, y: -size * 0.2).blendMode(.destinationOut))
                .compositingGroup())
            .background(Circle().fill(hex(0xFFF0B0)).blur(radius: 16).opacity(0.45))
    }
}

/// Капли: падают по кругу.
private struct Drops: View {
    let count: Int
    let color: Color
    var body: some View {
        TimelineView(.animation) { tl in
            let t = tl.date.timeIntervalSinceReferenceDate
            HStack(spacing: 10) {
                ForEach(0..<count, id: \.self) { i in
                    let ph = (t * 1.4 + Double(i) * 0.37).truncatingRemainder(dividingBy: 1)
                    Capsule()
                        .fill(LinearGradient(colors: [color.opacity(0.1), color], startPoint: .top, endPoint: .bottom))
                        .frame(width: 4, height: 18)
                        .rotationEffect(.degrees(12))
                        .offset(y: ph * 22)
                        .opacity(1 - ph * 0.7)
                }
            }
            .shadow(color: color.opacity(0.6), radius: 4)
        }
    }
}

private struct Flake: View {
    let size: CGFloat
    var body: some View {
        Image(systemName: "snowflake")
            .font(.system(size: size, weight: .semibold))
            .foregroundStyle(LinearGradient(colors: [hex(0x9DC3FF), hex(0x3D6CF0)], startPoint: .top, endPoint: .bottom))
            .shadow(color: hex(0x5B8CFF).opacity(0.6), radius: 8)
    }
}

/// Туман/дымка — матовые полоски.
private struct Fog: View {
    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) { bar(36); bar(100) }
            bar(190)
            bar(140)
        }
    }

    private func bar(_ w: CGFloat) -> some View {
        Capsule()
            .fill(LinearGradient(colors: [hex(0xF4E6C2).opacity(0.95), hex(0xC9B78E).opacity(0.85)], startPoint: .top, endPoint: .bottom))
            .frame(width: w, height: 22)
            .overlay(Capsule().stroke(.white.opacity(0.5), lineWidth: 1))
            .shadow(color: .black.opacity(0.2), radius: 6, y: 3)
    }
}

private func hex(_ v: UInt32) -> Color {
    Color(red: Double((v >> 16) & 0xff) / 255, green: Double((v >> 8) & 0xff) / 255, blue: Double(v & 0xff) / 255)
}
