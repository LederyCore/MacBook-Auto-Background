import Foundation

public enum TimeFormatting {
    /// Compact menu bar countdown format (e.g. "1:29" for 1h 29m, "0:45" for 45m, "45s" under 1 minute).
    public static func formatMenuBarCountdown(seconds: TimeInterval) -> String {
        let clamped = max(0, Int(ceil(seconds)))
        if clamped < 60 {
            return "\(clamped)s"
        }
        let totalMinutes = Int(ceil(Double(clamped) / 60.0))
        let hours = totalMinutes / 60
        let minutes = totalMinutes % 60
        return String(format: "%d:%02d", hours, minutes)
    }

    /// Detailed popover countdown format (HH:MM:SS).
    public static func formatDetailedCountdown(seconds: TimeInterval) -> String {
        let clamped = max(0, Int(ceil(seconds)))
        let hours = clamped / 3600
        let minutes = (clamped % 3600) / 60
        let secs = clamped % 60
        return String(format: "%02d:%02d:%02d", hours, minutes, secs)
    }

    /// Human-readable localized duration label (e.g. "30m" / "30분", "1h 30m" / "1시간 30분").
    public static func formatDurationMinutes(
        _ totalMinutes: Int,
        language: AppLanguage = AppLanguage.current
    ) -> String {
        let safe = max(1, totalMinutes)
        let hours = safe / 60
        let minutes = safe % 60
        switch language {
        case .korean:
            if hours > 0 && minutes > 0 {
                return "\(hours)시간 \(minutes)분"
            } else if hours > 0 {
                return "\(hours)시간"
            } else {
                return "\(minutes)분"
            }
        case .english:
            if hours > 0 && minutes > 0 {
                return "\(hours)h \(minutes)m"
            } else if hours > 0 {
                return "\(hours)h"
            } else {
                return "\(minutes)m"
            }
        }
    }
}
