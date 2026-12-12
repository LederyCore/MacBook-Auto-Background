import Foundation

public enum SudoersConfig {
    public static let filePath = "/etc/sudoers.d/lidawake"
    public static let pmsetPath = "/usr/bin/pmset"

    /// Validates that a macOS short username contains only safe characters for a sudoers entry.
    public static func isValidUsername(_ username: String) -> Bool {
        guard !username.isEmpty, username.count <= 64 else { return false }
        return username.unicodeScalars.allSatisfy { scalar in
            let v = scalar.value
            let isUpper = v >= 65 && v <= 90
            let isLower = v >= 97 && v <= 122
            let isDigit = v >= 48 && v <= 57
            let isAllowedPunct = v == 46 || v == 95 || v == 45 // . _ -
            return isUpper || isLower || isDigit || isAllowedPunct
        }
    }

    /// Generates a minimal, least-privilege sudoers rule allowing only `pmset -a disablesleep 0` and `1`.
    public static func ruleContent(forUsername username: String) -> String? {
        guard isValidUsername(username) else { return nil }
        return """
        # Managed by LidAwake
        # Allows toggling macOS lid-close sleep prevention without prompting for a password.
        \(username) ALL=(root) NOPASSWD: \(pmsetPath) -a disablesleep 0, \(pmsetPath) -a disablesleep 1

        """
    }
}
