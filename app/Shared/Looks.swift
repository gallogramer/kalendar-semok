import SwiftUI

/// Цвет фона: основа, свечение бликов и акцент кнопок.
struct Look {
    let name: String
    let accent: Color
    let glow: Color
    let deep: Color
    let base: Color
}

enum Looks {
    static let all: [Look] = [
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

    /// «Свой цвет» — любой оттенок, выбранный ползунками
    static let customIndex = 50
    static let defaultHSB = "0.45,0.60,0.85"

    static func hsb(_ s: String) -> (Double, Double, Double) {
        let p = s.split(separator: ",").compactMap { Double($0) }
        guard p.count == 3 else { return (0.45, 0.6, 0.85) }
        return (min(max(p[0], 0), 1), min(max(p[1], 0), 1), min(max(p[2], 0), 1))
    }

    /// Вся палитра фона из одного цвета: светлый акцент, свечение, глубина и почти чёрная основа того же оттенка.
    static func custom(_ s: String) -> Look {
        let (h, sat, b) = hsb(s)
        return Look(name: "Свой",
                    accent: Color(hue: h, saturation: sat * 0.55, brightness: 0.55 + b * 0.45),
                    glow: Color(hue: h, saturation: min(sat * 0.9, 1), brightness: 0.25 + b * 0.55),
                    deep: Color(hue: h, saturation: min(sat * 0.95, 1), brightness: 0.08 + b * 0.32),
                    base: Color(hue: h, saturation: sat * 0.6, brightness: 0.02 + b * 0.04))
    }

    static func look(_ i: Int, hsb: String) -> Look {
        if i == customIndex { return custom(hsb) }
        return all[(0..<all.count).contains(i) ? i : 0]
    }

    /// цвет, выбранный в приложении; своё фото — мятный
    static var current: Look {
        let i = SharedBox.defaults?.integer(forKey: "look") ?? 0
        return look(i, hsb: SharedBox.defaults?.string(forKey: "customHSB") ?? defaultHSB)
    }
}

/// Цвет в виде «#RRGGBB» — так цвета съёмок и групп хранятся на сервере.
extension Color {
    init?(hex: String) {
        var h = hex.trimmingCharacters(in: .whitespaces)
        if h.hasPrefix("#") { h.removeFirst() }
        guard h.count == 6, let v = UInt32(h, radix: 16) else { return nil }
        self.init(red: Double((v >> 16) & 0xff) / 255, green: Double((v >> 8) & 0xff) / 255, blue: Double(v & 0xff) / 255)
    }

    var hex: String {
        let u = UIColor(self)
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 0
        u.getRed(&r, green: &g, blue: &b, alpha: &a)
        func c(_ x: CGFloat) -> Int { Int((min(max(x, 0), 1) * 255).rounded()) }
        return String(format: "#%02X%02X%02X", c(r), c(g), c(b))
    }
}
