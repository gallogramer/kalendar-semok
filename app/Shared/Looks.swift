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

    /// цвет, выбранный в приложении; своё фото — мятный
    static var current: Look {
        let i = SharedBox.defaults?.integer(forKey: "look") ?? 0
        return all[(0..<all.count).contains(i) ? i : 0]
    }
}
