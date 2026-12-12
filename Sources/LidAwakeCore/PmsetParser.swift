import Foundation

public enum PmsetParser {
    /// Parses the output of `pmset -g` and returns the boolean value of `SleepDisabled`,
    /// or `nil` if the key is not present in the output.
    public static func parseSleepDisabled(from output: String) -> Bool? {
        for rawLine in output.split(whereSeparator: \.isNewline) {
            let trimmed = rawLine.trimmingCharacters(in: .whitespacesAndNewlines)
            guard trimmed.hasPrefix("SleepDisabled") else { continue }

            let components = trimmed.split(whereSeparator: { $0 == " " || $0 == "\t" })
            guard components.count >= 2, components[0] == "SleepDisabled" else { continue }

            if components[1] == "1" {
                return true
            } else if components[1] == "0" {
                return false
            }
        }
        return nil
    }
}
