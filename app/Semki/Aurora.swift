import SwiftUI

extension View {
    func aurora(_ hue: Color, radius: CGFloat = 26, power: Double = 0.34) -> some View {
        let shape = RoundedRectangle(cornerRadius: radius, style: .continuous)
        return background {
            ZStack {
                Color(white: 0.043).opacity(0.89)
                LinearGradient(colors: [hue.opacity(power * 0.52), .clear, hue.opacity(power * 0.28)], startPoint: .topLeading, endPoint: .bottomTrailing)
                RadialGradient(colors: [hue.opacity(power), .clear], center: UnitPoint(x: 0.84, y: 1.16), startRadius: 0, endRadius: 145)
                shape.strokeBorder(hue.opacity(power), lineWidth: 8).blur(radius: 10)
                shape.strokeBorder(LinearGradient(colors: [.white.opacity(0.29), .clear, hue.opacity(0.55)], startPoint: .topLeading, endPoint: .bottomTrailing), lineWidth: 1)
            }.clipShape(shape).allowsHitTesting(false)
        }.contentShape(shape)
    }
}

struct Orbit: View {
    let hue: Color
    var body: some View {
        Circle().fill(RadialGradient(colors: [.white, hue, .indigo], center: UnitPoint(x: 0.28, y: 0.23), startRadius: 0, endRadius: 36))
            .overlay(Circle().strokeBorder(.white.opacity(0.55)))
    }
}

struct DayTotals: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    var body: some View {
        HStack(spacing: 9) {
            tile("Съёмки", store.shoots(on: nav.selected).count, .pink, "video")
            tile("Пары", store.pairs(on: nav.selected).count, .cyan, "book")
        }
    }
    private func tile(_ title: String, _ count: Int, _ hue: Color, _ symbol: String) -> some View {
        Button { nav.tab = 0 } label: {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(title).font(.subheadline)
                    Spacer()
                    Image(systemName: "arrow.up.right").font(.caption)
                }
                HStack(alignment: .bottom) {
                    Text(String(count)).font(.system(size: 41, weight: .light)).contentTransition(.numericText())
                    Spacer()
                    Image(systemName: symbol).font(.title3.weight(.light)).padding(9)
                        .background(.white.opacity(0.12), in: Circle())
                }
            }.foregroundStyle(.white).padding(16).aurora(hue, power: 0.79)
        }.buttonStyle(.plain)
    }
}

struct Exposure: View {
    var body: some View {
        RoundedRectangle(cornerRadius: 38, style: .continuous)
            .fill(LinearGradient(colors: [Color(red: 0.18, green: 0.21, blue: 0.37), Color(red: 0.37, green: 0.29, blue: 0.44), Color(red: 0.91, green: 0.42, blue: 0.28)], startPoint: .top, endPoint: .bottom))
            .overlay {
                RadialGradient(colors: [.black.opacity(0.88), .orange.opacity(0.32), .clear], center: UnitPoint(x: 0.5, y: 1.01), startRadius: 0, endRadius: 115)
                    .scaleEffect(x: 1.5, y: 0.29, anchor: .bottom)
            }
            .clipShape(RoundedRectangle(cornerRadius: 38, style: .continuous))
            .overlay(RoundedRectangle(cornerRadius: 38, style: .continuous).strokeBorder(.white.opacity(0.22)))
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
