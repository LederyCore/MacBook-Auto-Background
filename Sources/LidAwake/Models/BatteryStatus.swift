import Foundation
import LidAwakeCore

enum PowerSourceKind: Equatable, Sendable {
    case acCharging
    case acCharged
    case battery
    case desktopNoBattery
    case unknown

    var displayText: String {
        switch self {
        case .acCharging: return "충전 중"
        case .acCharged: return "전원 연결됨"
        case .battery: return "배터리 사용 중"
        case .desktopNoBattery: return "전원 연결됨 (데스크톱)"
        case .unknown: return "전원 상태 확인 중"
        }
    }

    var isOnBatteryPower: Bool {
        self == .battery
    }
}

struct BatteryStatus: Equatable, Sendable {
    let hasBattery: Bool
    let percentage: Int
    let powerSource: PowerSourceKind
    let updatedAt: Date

    static let initial = BatteryStatus(
        hasBattery: false,
        percentage: 100,
        powerSource: .unknown,
        updatedAt: Date()
    )

    var isOnBatteryPower: Bool {
        hasBattery && powerSource.isOnBatteryPower
    }

    var reading: BatteryReading {
        BatteryReading(
            hasBattery: hasBattery,
            percentage: percentage,
            isOnBatteryPower: isOnBatteryPower
        )
    }

    var symbolName: String {
        guard hasBattery else {
            return "powerplug.fill"
        }
        if powerSource == .acCharging || powerSource == .acCharged {
            return "battery.100.bolt"
        }
        switch percentage {
        case 85...100: return "battery.100"
        case 60..<85: return "battery.75"
        case 35..<60: return "battery.50"
        case 15..<35: return "battery.25"
        default: return "battery.0"
        }
    }

    var summaryText: String {
        if hasBattery {
            return "\(percentage)% · \(powerSource.displayText)"
        }
        return powerSource.displayText
    }
}
