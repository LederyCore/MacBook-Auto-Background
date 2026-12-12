import Foundation
import SwiftUI
import LidAwakeCore

enum TimerPreset: String, CaseIterable, Identifiable {
    case indefinite
    case minutes30
    case hour1
    case hours3
    case hours6
    case custom

    var id: String { rawValue }

    var title: String {
        switch self {
        case .indefinite: return L10n.tr(en: "Indefinite", ko: "무기한")
        case .minutes30: return L10n.tr(en: "30 min", ko: "30분")
        case .hour1: return L10n.tr(en: "1 hr", ko: "1시간")
        case .hours3: return L10n.tr(en: "3 hr", ko: "3시간")
        case .hours6: return L10n.tr(en: "6 hr", ko: "6시간")
        case .custom: return L10n.tr(en: "Custom", ko: "직접 입력")
        }
    }

    func durationSeconds(customMinutes: Int) -> TimeInterval? {
        switch self {
        case .indefinite: return nil
        case .minutes30: return 30 * 60
        case .hour1: return 60 * 60
        case .hours3: return 3 * 60 * 60
        case .hours6: return 6 * 60 * 60
        case .custom: return TimeInterval(max(1, min(1440, customMinutes)) * 60)
        }
    }
}

@MainActor
final class AppSettings: ObservableObject {
    @AppStorage("selectedTimerPreset") var selectedTimerPresetRaw: String = TimerPreset.indefinite.rawValue
    @AppStorage("customTimerHours") var customTimerHours: Int = 0
    @AppStorage("customTimerMinutes") var customTimerMinutes: Int = 45
    @AppStorage("showCountdownInMenuBar") var showCountdownInMenuBar: Bool = true

    @AppStorage("batteryCutoffEnabled") var batteryCutoffEnabled: Bool = true
    @AppStorage("batteryCutoffPercent") var batteryCutoffPercent: Double = 20.0

    @AppStorage("preWarningEnabled") var preWarningEnabled: Bool = true
    @AppStorage("preWarningOffset") var preWarningOffset: Double = 10.0

    @AppStorage("remoteNotificationsEnabled") var remoteNotificationsEnabled: Bool = true
    @AppStorage("notifyOnPreWarning") var notifyOnPreWarning: Bool = true
    @AppStorage("notifyOnBatteryCutoff") var notifyOnBatteryCutoff: Bool = true
    @AppStorage("notifyOnTimerExpired") var notifyOnTimerExpired: Bool = true

    @AppStorage("discordEnabled") var discordEnabled: Bool = false
    @AppStorage("ntfyEnabled") var ntfyEnabled: Bool = false
    @AppStorage("telegramEnabled") var telegramEnabled: Bool = false

    var selectedTimerPreset: TimerPreset {
        get { TimerPreset(rawValue: selectedTimerPresetRaw) ?? .indefinite }
        set {
            selectedTimerPresetRaw = newValue.rawValue
            objectWillChange.send()
        }
    }

    var totalCustomMinutes: Int {
        max(1, min(1440, customTimerHours * 60 + customTimerMinutes))
    }

    var cutoffPercentInt: Int {
        max(5, min(50, Int(batteryCutoffPercent.rounded())))
    }

    var preWarningOffsetInt: Int {
        max(5, min(30, Int(preWarningOffset.rounded())))
    }

    var preWarningThresholdPercent: Int {
        min(95, cutoffPercentInt + preWarningOffsetInt)
    }

    var batteryPolicyConfig: BatteryPolicyConfig {
        BatteryPolicyConfig(
            cutoffEnabled: batteryCutoffEnabled,
            cutoffPercent: cutoffPercentInt,
            preWarningEnabled: preWarningEnabled,
            preWarningOffset: preWarningOffsetInt
        )
    }

    var hasAnyRemoteChannelEnabled: Bool {
        remoteNotificationsEnabled && (discordEnabled || ntfyEnabled || telegramEnabled)
    }
}
