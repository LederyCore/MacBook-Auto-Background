import Foundation

public enum AppLanguage: String, Equatable, Sendable {
    case english = "en"
    case korean = "ko"

    /// Detects the active language from `Locale.preferredLanguages` (respecting both
    /// macOS system language and per-app overrides in System Settings).
    public static var current: AppLanguage {
        resolve(preferredLanguages: Locale.preferredLanguages)
    }

    public static func resolve(preferredLanguages: [String]) -> AppLanguage {
        for identifier in preferredLanguages {
            let normalized = identifier.lowercased()
            if normalized == "ko" || normalized.hasPrefix("ko-") || normalized.hasPrefix("ko_") {
                return .korean
            }
            if normalized == "en" || normalized.hasPrefix("en-") || normalized.hasPrefix("en_") {
                return .english
            }
        }
        return .english
    }
}

public enum L10n {
    /// Returns the Korean string when macOS prefers Korean, otherwise the English string.
    public static func tr(
        en: String,
        ko: String,
        language: AppLanguage = AppLanguage.current
    ) -> String {
        switch language {
        case .korean: return ko
        case .english: return en
        }
    }
}
