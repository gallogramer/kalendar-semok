import SwiftUI
import WidgetKit

/// Виды виджетов. Лежат в общей папке, чтобы приложение могло показать их для снимков экрана.
enum WStyle {
    /// акцент выбранного цвета (имя осталось от мятного)
    static var mint: Color { Looks.current.accent }
    static let amber = Color(red: 0.90, green: 0.64, blue: 0.22)
    static let pair = Color(white: 0.55)
    static let palette: [Color] = [
        Color(red: 0.62, green: 0.93, blue: 0.70), Color(red: 0.45, green: 0.85, blue: 0.90),
        Color(red: 0.90, green: 0.70, blue: 0.35), Color(red: 0.75, green: 0.70, blue: 1.00),
        Color(red: 1.00, green: 0.62, blue: 0.60), Color(red: 0.55, green: 0.75, blue: 1.00),
        Color(red: 0.95, green: 0.90, blue: 0.60),
    ]
    static func color(_ key: String) -> Color {
        var h = 0
        for u in key.unicodeScalars { h = (h &* 31 &+ Int(u.value)) & 0x7fffffff }
        return palette[h % palette.count]
    }
    static var background: some View {
        let l = Looks.current
        return ZStack {
            Color.black
            RadialGradient(colors: [l.glow.opacity(0.16), .clear], center: .topTrailing, startRadius: 0, endRadius: 220)
            ForEach(0..<12, id: \.self) { i in
                Circle().stroke(Color(red: 1, green: 0.32, blue: 0.095).opacity(0.35), lineWidth: 1)
                    .scaleEffect(0.2 + CGFloat(i) * 0.08).offset(x: 85, y: 50)
            }
        }
    }
    static func hm(_ d: Date) -> String { DateUtil.fmt("HH:mm", d) }
    static func hm(_ m: Int) -> String { DateUtil.hhmm(m) }
}

/// Стеклянный вид: телефон в прозрачном режиме или выбран «прозрачный» в настройках.
/// Тогда всё белое разной плотности — цвет даёт обои под стеклом.
private struct WGlassKey: EnvironmentKey { static let defaultValue = false }
extension EnvironmentValues {
    var wGlass: Bool {
        get { self[WGlassKey.self] }
        set { self[WGlassKey.self] = newValue }
    }
}

extension WStyle {
    static func accent(_ g: Bool) -> Color { g ? .white : mint }
    static func pill(_ g: Bool, live: Bool) -> Color { g ? .white.opacity(live ? 0.38 : 0.2) : (live ? mint : .white.opacity(0.85)) }
    static func pillText(_ g: Bool) -> Color { g ? .white : .black.opacity(0.85) }
    static func shoot(_ g: Bool, _ key: String) -> Color { g ? .white.opacity(0.85) : color(key) }
    static func pairFill(_ g: Bool) -> Color { g ? .white.opacity(0.3) : pair }
    /// прозрачные виджеты выбраны в приложении
    static var clearChosen: Bool { SharedBox.defaults?.bool(forKey: "widgetClear") ?? false }
}

/// Фон виджета: цветной или никакого (тогда телефон кладёт своё стекло).
struct WidgetBG: View {
    var body: some View {
        if WStyle.clearChosen { Color.clear } else { WStyle.background }
    }
}

/// Отсчёт: до начала — до старта, во время — до конца. Обновляется сам.
struct WCountdown: View {
    let item: WidgetSnapshot.Item
    let now: Date
    var body: some View {
        let live = now >= item.start
        let target = live ? item.end : item.start
        if !live && target.timeIntervalSince(now) > 20 * 3600 {
            Text(DateUtil.fmt("d MMM", item.start))
        } else {
            Text(timerInterval: now...max(now, target), countsDown: true)
                .monospacedDigit()
                .multilineTextAlignment(.center)
        }
    }
}

private struct NoData: View {
    var body: some View {
        VStack(spacing: 6) {
            Image(systemName: "camera").font(.title2)
            Text("Открой «Съёмки» один раз").font(.caption).multilineTextAlignment(.center).foregroundStyle(.secondary)
            Text(SharedBox.diagnosis).font(.system(size: 9)).foregroundStyle(.tertiary)
        }
    }
}

// MARK: — 1. Ближайшая съёмка

struct NextSmallView: View {
    let snap: WidgetSnapshot
    let now: Date
    @Environment(\.wGlass) private var glass
    var body: some View {
        if snap.empty { NoData() } else if let n = snap.next {
            let live = now >= n.start
            VStack(spacing: 4) {
                Text(live ? "Идёт съёмка" : "Следующая")
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(WStyle.pillText(glass))
                    .padding(.horizontal, 8).padding(.vertical, 2)
                    .background(WStyle.pill(glass, live: live), in: .capsule)
                Spacer(minLength: 0)
                WCountdown(item: n, now: now)
                    .font(.system(size: 30, weight: .thin))
                    .foregroundStyle(live ? WStyle.accent(glass) : .white)
                    .widgetAccentable()
                    .minimumScaleFactor(0.6)
                    .lineLimit(1)
                Text(n.title).font(.caption.weight(.medium)).lineLimit(2).multilineTextAlignment(.center)
                Spacer(minLength: 0)
                Text("\(WStyle.hm(n.start))–\(WStyle.hm(n.end))").font(.caption2).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            VStack(spacing: 6) {
                Image(systemName: "camera").font(.title2)
                Text("Съёмок пока нет").font(.caption).foregroundStyle(.secondary)
            }
        }
    }
}

struct NextMediumView: View {
    let snap: WidgetSnapshot
    let now: Date
    @Environment(\.wGlass) private var glass
    var body: some View {
        if snap.empty { NoData() } else if let n = snap.next {
            let live = now >= n.start
            HStack(spacing: 14) {
                VStack(spacing: 4) {
                    Text(live ? "Идёт съёмка" : "Следующая съёмка")
                        .font(.caption2.weight(.medium))
                        .foregroundStyle(WStyle.pillText(glass))
                        .padding(.horizontal, 8).padding(.vertical, 2)
                        .background(WStyle.pill(glass, live: live), in: .capsule)
                    WCountdown(item: n, now: now)
                        .font(.system(size: 36, weight: .thin))
                        .foregroundStyle(live ? WStyle.accent(glass) : .white)
                    .widgetAccentable()
                        .minimumScaleFactor(0.6)
                        .lineLimit(1)
                }
                .frame(width: 140)
                VStack(alignment: .leading, spacing: 5) {
                    Text(n.title).font(.subheadline.weight(.semibold)).lineLimit(2).foregroundStyle(.white)
                    Label(DateUtil.isToday(n.start) ? "сегодня \(WStyle.hm(n.start))–\(WStyle.hm(n.end))"
                          : DateUtil.fmt("EEEEEE d MMM", n.start) + ", \(WStyle.hm(n.start))–\(WStyle.hm(n.end))",
                          systemImage: "clock")
                    if !n.place.isEmpty { Label(n.place, systemImage: "mappin").lineLimit(1) }
                    if !snap.nextClash.isEmpty {
                        Label(snap.nextClash, systemImage: "graduationcap.fill").foregroundStyle(WStyle.amber)
                    } else if !snap.nextPairs.isEmpty {
                        Label(snap.nextPairs, systemImage: "graduationcap")
                    }
                }
                .font(.caption)
                .foregroundStyle(.secondary)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
        } else {
            Text("Съёмок пока нет").font(.callout).foregroundStyle(.secondary)
        }
    }
}

// MARK: — 2. День

struct DayView: View {
    let snap: WidgetSnapshot
    let now: Date
    let large: Bool
    @Environment(\.wGlass) private var glass
    var body: some View {
        if snap.empty { NoData() } else {
            VStack(alignment: .leading, spacing: large ? 10 : 7) {
                Text(snap.dayTitle).font(.subheadline.weight(.semibold))
                VStack(spacing: 3) {
                    DayStrip(items: snap.today, now: now).frame(height: large ? 26 : 18)
                    DayHours().frame(height: 11)
                }
                let list = large ? snap.today : snap.today.filter { !$0.isPair || snap.today.count <= 3 }
                let rows = Array(list.prefix(large ? 8 : 2))
                if rows.isEmpty {
                    Text("Ни пар, ни съёмок").font(.caption).foregroundStyle(.secondary)
                }
                ForEach(rows, id: \.self) { i in
                    HStack(spacing: 8) {
                        RoundedRectangle(cornerRadius: 2)
                            .fill(i.isPair ? WStyle.pairFill(glass) : WStyle.shoot(glass, i.colorKey))
                            .frame(width: 4, height: large ? 30 : 16)
                        Text("\(WStyle.hm(i.start))–\(WStyle.hm(i.end))").monospacedDigit()
                            .foregroundStyle(.secondary)
                        Text(i.title).lineLimit(1)
                            .foregroundStyle(i.isPair ? .secondary : .primary)
                        if large, !i.place.isEmpty {
                            Spacer(minLength: 4)
                            Text(i.place).lineLimit(1).foregroundStyle(.tertiary)
                        }
                    }
                    .font(.caption)
                    .opacity(i.end < now ? 0.45 : 1)
                }
                Spacer(minLength: 0)
                if !snap.windows.isEmpty {
                    HStack(spacing: 6) {
                        Image(systemName: "sparkles").foregroundStyle(WStyle.accent(glass)).widgetAccentable()
                        Text("Окна: " + snap.windows.prefix(large ? 4 : 2).map { "\(WStyle.hm($0.0))–\(WStyle.hm($0.1))" }
                            .joined(separator: ", "))
                            .lineLimit(1).minimumScaleFactor(0.8)
                    }
                    .font(.caption)
                    .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        }
    }
}

/// Полоска дня 8–23: пары серые, съёмки цветные, тонкая метка «сейчас».
struct DayStrip: View {
    let items: [WidgetSnapshot.Item]
    let now: Date
    @Environment(\.wGlass) private var glass

    static func pos(_ d: Date, _ w: CGFloat) -> CGFloat {
        let from = 8.0 * 60, to = 23.0 * 60
        let c = DateUtil.cal.dateComponents([.hour, .minute], from: d)
        let m = Double((c.hour ?? 0) * 60 + (c.minute ?? 0))
        return CGFloat((min(max(m, from), to) - from) / (to - from)) * w
    }
    var body: some View {
        GeometryReader { g in
            let x = { (d: Date) -> CGFloat in Self.pos(d, g.size.width) }
            ZStack(alignment: .leading) {
                Capsule().fill(.white.opacity(glass ? 0.14 : 0.08))
                ForEach(items, id: \.self) { i in
                    RoundedRectangle(cornerRadius: 4)
                        .fill(i.isPair ? WStyle.pairFill(glass).opacity(0.7) : WStyle.shoot(glass, i.colorKey))
                        .frame(width: max(3, x(i.end) - x(i.start)), height: g.size.height * (i.isPair ? 0.55 : 1))
                        .offset(x: x(i.start))
                }
                if DateUtil.isToday(now) {
                    Rectangle().fill(.white).frame(width: 1.5, height: g.size.height + 4).offset(x: x(now))
                }
            }
        }
    }
}

/// Подписи часов под полоской дня.
struct DayHours: View {
    var body: some View {
        GeometryReader { g in
            ForEach([8, 12, 16, 20], id: \.self) { h in
                let x = CGFloat(Double(h * 60 - 8 * 60) / Double(15 * 60)) * g.size.width
                Text("\(h)")
                    .font(.system(size: 9, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .fixedSize()
                    .position(x: max(5, x), y: g.size.height / 2)
            }
        }
    }
}

// MARK: — 4. Экран блокировки

struct LockRectView: View {
    let snap: WidgetSnapshot
    let now: Date
    var body: some View {
        if let n = snap.next {
            let live = now >= n.start
            VStack(alignment: .leading, spacing: 1) {
                HStack(spacing: 4) {
                    Image(systemName: "camera.fill")
                    if live {
                        Text("ещё ") + Text(timerInterval: now...max(now, n.end), countsDown: true)
                    } else if n.start.timeIntervalSince(now) < 20 * 3600 {
                        Text("через ") + Text(timerInterval: now...max(now, n.start), countsDown: true)
                    } else {
                        Text(DateUtil.fmt("EEEEEE d MMM, HH:mm", n.start))
                    }
                }
                .font(.subheadline.weight(.semibold).monospacedDigit())
                .lineLimit(1)
                Text(n.title).font(.subheadline).lineLimit(1)
                Text([WStyle.hm(n.start) + "–" + WStyle.hm(n.end), n.place].filter { !$0.isEmpty }.joined(separator: " · "))
                    .font(.caption).lineLimit(1).foregroundStyle(.secondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        } else {
            Label(snap.empty ? "Открой «Съёмки»" : "Съёмок нет", systemImage: "camera")
        }
    }
}

struct LockCircleView: View {
    let snap: WidgetSnapshot
    let now: Date
    var body: some View {
        if let n = snap.next, n.start.timeIntervalSince(now) < 12 * 3600 {
            let live = now >= n.start
            // кольцо: до начала — сколько осталось из 12 часов, во время — сколько прошло
            let frac = live ? now.timeIntervalSince(n.start) / max(1, n.end.timeIntervalSince(n.start))
                            : 1 - n.start.timeIntervalSince(now) / (12 * 3600)
            Gauge(value: min(max(frac, 0), 1)) {
                Image(systemName: "camera.fill")
            } currentValueLabel: {
                Text(timerInterval: now...max(now, live ? n.end : n.start), countsDown: true)
                    .font(.system(size: 11).monospacedDigit())
                    .minimumScaleFactor(0.5)
            }
            .gaugeStyle(.accessoryCircular)
        } else if let n = snap.next {
            VStack(spacing: 0) {
                Image(systemName: "camera.fill").font(.caption)
                Text(DateUtil.fmt("d.MM", n.start)).font(.caption2.weight(.semibold))
            }
        } else {
            Image(systemName: "camera")
        }
    }
}

// MARK: — 5. Новая съёмка

struct NewShootSmallView: View {
    @Environment(\.wGlass) private var glass
    var body: some View {
        VStack(spacing: 10) {
            Image(systemName: "plus")
                .font(.system(size: 34, weight: .light))
                .foregroundStyle(glass ? .white : .black.opacity(0.85))
                .frame(width: 70, height: 70)
                .background(glass ? Color.white.opacity(0.22) : WStyle.mint, in: .circle)
                .widgetAccentable()
            Text("Новая съёмка").font(.subheadline.weight(.medium))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct NewShootCircleView: View {
    var body: some View {
        ZStack {
            AccessoryWidgetBackground()
            Image(systemName: "plus").font(.system(size: 26, weight: .light))
        }
    }
}
