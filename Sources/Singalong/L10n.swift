import Foundation

/// UI language. `.system` follows the macOS preferred language (Spanish if it starts with "es", otherwise English).
enum AppLanguage: String, CaseIterable {
    case system, en, es
}

enum L10n {
    static var language: AppLanguage {
        get { AppLanguage(rawValue: UserDefaults.standard.string(forKey: "language") ?? "") ?? .system }
        set { UserDefaults.standard.set(newValue.rawValue, forKey: "language") }
    }

    static var isSpanish: Bool {
        switch language {
        case .es: return true
        case .en: return false
        case .system: return Locale.preferredLanguages.first?.lowercased().hasPrefix("es") ?? false
        }
    }

    /// Picks the English or Spanish variant of a UI string.
    static func t(_ en: String, _ es: String) -> String { isSpanish ? es : en }
}
