import SwiftUI

enum PrintStyle {
    static let paper = Color(red: 0.963, green: 0.954, blue: 0.924)
    static let ink = Color(white: 0.075)
    static let vermilion = Color(red: 1, green: 0.32, blue: 0.095)
}

extension View {
    func aurora(_ hue: Color, radius: CGFloat = 12, power: Double = 0.34) -> some View {
        let shape = RoundedRectangle(cornerRadius: min(radius, 12))
        return background {
            shape.fill(Color.white.opacity(0.90))
                .overlay(shape.fill(hue.opacity(power * 0.32)))
                .overlay(shape.strokeBorder(.black.opacity(0.08)))
        }.contentShape(shape)
    }
}

struct Orbit: View {
    let hue: Color
    var body: some View { Circle().fill(PrintStyle.vermilion) }
}

struct Exposure: View {
    var body: some View { Rectangle().fill(PrintStyle.vermilion.opacity(0.18)) }
}

struct PrintDock: View {
    @ObservedObject var nav: Nav
    let add: () -> Void
    var body: some View {
        HStack(spacing: 0) {
            item(2, "Обзор", "square.grid.2x2.fill")
            item(0, "День", "clock")
            Button(action: add) {
                Image(systemName: "plus").font(.title2.bold()).foregroundStyle(.black)
                    .frame(width: 50, height: 50).background(PrintStyle.vermilion, in: Circle())
            }.accessibilityLabel("Новая съёмка")
            item(1, "Период", "calendar")
            item(3, "Настройки", "slider.horizontal.3")
        }
        .padding(.vertical, 9).padding(.horizontal, 6)
        .background(PrintStyle.ink.ignoresSafeArea(edges: .bottom))
        .buttonStyle(.plain)
    }
    private func item(_ id: Int, _ text: String, _ icon: String) -> some View {
        Button { nav.tab = id } label: {
            VStack(spacing: 5) {
                Image(systemName: icon).font(.system(size: 19, weight: .medium))
                Text(text).font(.system(size: 11, weight: .medium)).lineLimit(1).minimumScaleFactor(0.78)
            }.frame(maxWidth: .infinity, minHeight: 46).contentShape(Rectangle())
                .foregroundStyle(nav.tab == id ? PrintStyle.vermilion : Color.white.opacity(0.82))
        }.accessibilityAddTraits(nav.tab == id ? .isSelected : [])
    }
}

struct Masthead: View {
    let title: String
    let code: String
    var body: some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title).font(.system(size: 39, weight: .bold, design: .serif)).tracking(-1.5)
                .lineLimit(1).minimumScaleFactor(0.7)
            Spacer()
            Text(code).font(.system(.caption, design: .monospaced).bold()).foregroundStyle(Theme.accent)
        }.padding(.bottom, 9).overlay(alignment: .bottom) { Rectangle().frame(height: 2) }
    }
}

struct DateCover: View {
    @EnvironmentObject var nav: Nav
    let open: () -> Void
    var body: some View {
        let d = nav.selected
        VStack(spacing: 4) {
            HStack {
                Image(systemName: "camera.aperture").foregroundStyle(Theme.accent)
                Text("КАДР").tracking(3).bold()
                Spacer()
                Button("Сегодня") { nav.selected = DateUtil.today() }
                    .font(.subheadline.weight(.semibold))
                Button(action: open) {
                    Image(systemName: "calendar").frame(width: 40, height: 40)
                        .background(PrintStyle.ink, in: Circle()).foregroundStyle(.white)
                }.accessibilityLabel("Открыть месяц")
            }
            Button(action: open) {
                HStack(spacing: 14) {
                    Text(DateUtil.fmt("dd", d)).font(.system(size: 88, weight: .bold, design: .serif)).tracking(-5)
                    VStack(alignment: .leading, spacing: 2) {
                        Text(DateUtil.fmt("MMMM", d)).font(.system(size: 29, weight: .medium, design: .serif))
                        Text(DateUtil.fmt("EEEE", d).capitalized).font(.subheadline)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.down")
                }.lineLimit(1).minimumScaleFactor(0.65)
            }.buttonStyle(.plain)
        }
    }
}

struct Reel: View {
    var body: some View {
        Canvas { ctx, size in
            let center = CGPoint(x: size.width * 0.94, y: size.height * 0.52)
            for i in 0..<27 {
                let radius = CGFloat(i) * 5 + 16
                let rect = CGRect(x: center.x-radius, y: center.y-radius, width: radius*2, height: radius*2)
                ctx.stroke(Path(ellipseIn: rect), with: .color(PrintStyle.vermilion), lineWidth: i % 6 == 0 ? 4 : 1.4)
            }
        }.mask(LinearGradient(colors: [.clear, .clear, .white], startPoint: .leading, endPoint: .trailing))
        .allowsHitTesting(false)
    }
}

struct DayTotals: View {
    @EnvironmentObject var store: Store
    @EnvironmentObject var nav: Nav
    var body: some View {
        Button { nav.tab = 0 } label: {
            HStack {
                Text("Съёмки  \(store.shoots(on: nav.selected).count)")
                Spacer()
                Text("Пары  \(store.pairs(on: nav.selected).count)")
                Image(systemName: "arrow.up.right")
            }.font(.system(.subheadline, design: .monospaced).weight(.medium))
                .padding(.vertical, 10).overlay(alignment: .bottom) { Divider() }
        }.buttonStyle(.plain)
    }
}
