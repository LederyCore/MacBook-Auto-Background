import Foundation

public struct BatteryPolicyConfig: Equatable, Sendable {
    public let cutoffEnabled: Bool
    public let cutoffPercent: Int
    public let preWarningEnabled: Bool
    public let preWarningOffset: Int

    public init(
        cutoffEnabled: Bool,
        cutoffPercent: Int,
        preWarningEnabled: Bool,
        preWarningOffset: Int
    ) {
        self.cutoffEnabled = cutoffEnabled
        self.cutoffPercent = max(5, min(50, cutoffPercent))
        self.preWarningEnabled = preWarningEnabled
        self.preWarningOffset = max(5, min(30, preWarningOffset))
    }

    public var preWarningThreshold: Int {
        min(95, cutoffPercent + preWarningOffset)
    }
}

public struct BatteryReading: Equatable, Sendable {
    public let hasBattery: Bool
    public let percentage: Int
    public let isOnBatteryPower: Bool

    public init(hasBattery: Bool, percentage: Int, isOnBatteryPower: Bool) {
        self.hasBattery = hasBattery
        self.percentage = max(0, min(100, percentage))
        self.isOnBatteryPower = isOnBatteryPower
    }
}

public enum BatteryPolicyAction: Equatable, Sendable {
    case none
    case sendPreWarning(warningThreshold: Int, cutoffThreshold: Int)
    case triggerCutoff(threshold: Int, shouldNotify: Bool)
}

/// Evaluates battery safety thresholds with hysteresis and duplicate-alert suppression.
public struct BatterySafetyEvaluator: Sendable {
    public private(set) var hasSentPreWarning: Bool = false
    public private(set) var hasSentCutoffAlert: Bool = false

    private let hysteresisMargin: Int

    public init(hysteresisMargin: Int = 2) {
        self.hysteresisMargin = max(1, hysteresisMargin)
    }

    public mutating func resetForNewSession() {
        hasSentPreWarning = false
        hasSentCutoffAlert = false
    }

    public mutating func evaluate(
        reading: BatteryReading,
        isAwakeActive: Bool,
        config: BatteryPolicyConfig
    ) -> BatteryPolicyAction {
        guard reading.hasBattery else {
            return .none
        }

        // Reset alert latches when AC power is reconnected.
        if !reading.isOnBatteryPower {
            hasSentPreWarning = false
            hasSentCutoffAlert = false
            return .none
        }

        // Reset latches if battery recovers above threshold + hysteresis.
        if reading.percentage > config.preWarningThreshold + hysteresisMargin {
            hasSentPreWarning = false
        }
        if reading.percentage > config.cutoffPercent + hysteresisMargin {
            hasSentCutoffAlert = false
        }

        guard isAwakeActive, config.cutoffEnabled else {
            return .none
        }

        if reading.percentage <= config.cutoffPercent {
            let shouldNotify = !hasSentCutoffAlert
            hasSentCutoffAlert = true
            // Suppress subsequent pre-warning once cutoff has been reached.
            hasSentPreWarning = true
            return .triggerCutoff(threshold: config.cutoffPercent, shouldNotify: shouldNotify)
        }

        if config.preWarningEnabled,
           reading.percentage <= config.preWarningThreshold,
           !hasSentPreWarning {
            hasSentPreWarning = true
            return .sendPreWarning(
                warningThreshold: config.preWarningThreshold,
                cutoffThreshold: config.cutoffPercent
            )
        }

        return .none
    }
}
