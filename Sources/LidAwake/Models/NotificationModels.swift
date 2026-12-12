import Foundation
import LidAwakeCore

enum AlertEventKind: String, Sendable {
    case lowBatteryPreWarning
    case batteryCutoff
    case timerExpired
    case test

    var title: String {
        switch self {
        case .lowBatteryPreWarning:
            return L10n.tr(en: "Low Battery Pre-Warning", ko: "배터리 부족 사전 경고")
        case .batteryCutoff:
            return L10n.tr(en: "Battery Safety Cutoff · Sleep Prevention Disabled", ko: "배터리 안전 차단 · 잠자기 방지 해제")
        case .timerExpired:
            return L10n.tr(en: "Timer Expired · Sleep Prevention Disabled", ko: "타이머 만료 · 잠자기 방지 해제")
        case .test:
            return L10n.tr(en: "LidAwake Test Notification", ko: "LidAwake 테스트 알림")
        }
    }

    var discordColor: Int {
        switch self {
        case .lowBatteryPreWarning: return 0xF59E0B // Amber
        case .batteryCutoff: return 0xEF4444        // Red
        case .timerExpired: return 0x3B82F6         // Blue
        case .test: return 0x10B981                 // Green
        }
    }

    var ntfyPriority: String {
        switch self {
        case .lowBatteryPreWarning, .batteryCutoff: return "high"
        case .timerExpired, .test: return "default"
        }
    }

    var ntfyTags: String {
        switch self {
        case .lowBatteryPreWarning: return "warning,battery"
        case .batteryCutoff: return "rotating_light,battery"
        case .timerExpired: return "hourglass,zzz"
        case .test: return "white_check_mark,computer"
        }
    }
}

struct AlertPayload: Sendable {
    let event: AlertEventKind
    let deviceName: String
    let batterySummary: String
    let batteryPercentage: Int?
    let powerStateText: String
    let detailMessage: String
    let timestamp: Date

    var formattedTimestamp: String {
        let formatter = DateFormatter()
        formatter.locale = Locale.current
        formatter.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return formatter.string(from: timestamp)
    }

    var isoTimestamp: String {
        ISO8601DateFormatter().string(from: timestamp)
    }
}

enum NotificationChannel: String, CaseIterable, Identifiable, Sendable {
    case discord
    case ntfy
    case telegram

    var id: String { rawValue }

    var displayName: String {
        switch self {
        case .discord: return "Discord"
        case .ntfy: return "ntfy (iPhone)"
        case .telegram: return "Telegram"
        }
    }
}

struct ChannelSendResult: Identifiable, Sendable {
    let id = UUID()
    let channel: NotificationChannel
    let success: Bool
    let message: String
}

struct RemoteChannelConfig: Sendable {
    let discordEnabled: Bool
    let discordWebhookURL: String
    let ntfyEnabled: Bool
    let ntfyTopicURL: String
    let ntfyAccessToken: String
    let telegramEnabled: Bool
    let telegramBotToken: String
    let telegramChatID: String

    var hasAnyActiveChannel: Bool {
        (discordEnabled && !discordWebhookURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) ||
        (ntfyEnabled && !ntfyTopicURL.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty) ||
        (telegramEnabled && !telegramBotToken.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty && !telegramChatID.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
    }
}
