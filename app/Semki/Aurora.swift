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
            }.frame(maxWidth: 276, minHeight: 42, maxHeight: 42)
            .padding(.vertical, 9)
            .accessibilityLabel(Text(value))
        } else {
            Text(value).font(.system(size: 50, weight: .light))
        }
    }
}

struct MonthLight: View {
    var body: some View {
        let shape = RoundedRectangle(cornerRadius: 34, style: .continuous)
        ZStack {
            LightField(style: .ocean)
            LinearGradient(colors: [.black.opacity(0.16), Color.black.opacity(0.44), Color.black.opacity(0.36)], startPoint: .top, endPoint: .bottom)
            shape.strokeBorder(Color.indigo.opacity(0.65), lineWidth: 9).blur(radius: 16)
            shape.strokeBorder(.white.opacity(0.18))
        }.clipShape(shape).allowsHitTesting(false)
    }
}
