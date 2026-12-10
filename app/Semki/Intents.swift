import AppIntents
import Foundation

extension Notification.Name {
    static let openNewShoot = Notification.Name("openNewShoot")
}

/// «Новая съёмка» — можно повесить на кнопку действия iPhone, в Пункт управления или сказать Siri.
struct NewShootIntent: AppIntent {
    static let title: LocalizedStringResource = "Новая съёмка"
    static let description = IntentDescription("Открывает карточку новой съёмки")
    static let openAppWhenRun = true

    @MainActor
    func perform() async throws -> some IntentResult {
        UserDefaults.standard.set(true, forKey: "openNew")
        NotificationCenter.default.post(name: .openNewShoot, object: nil)
        return .result()
    }
}

struct SemkiShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(intent: NewShootIntent(),
                    phrases: ["Новая съёмка в \(.applicationName)", "Добавь съёмку в \(.applicationName)"],
                    shortTitle: "Новая съёмка",
                    systemImageName: "camera.fill")
    }
}
