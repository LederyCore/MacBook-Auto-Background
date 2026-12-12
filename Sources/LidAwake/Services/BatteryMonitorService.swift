import Foundation
import IOKit.ps

/// Monitors macOS battery level and AC/Battery power state using IOKit RunLoop notifications
/// combined with a lightweight periodic fallback timer.
final class BatteryMonitorService {
    private var runLoopSource: CFRunLoopSource?
    private var pollingTimer: Timer?
    private var onUpdate: ((BatteryStatus) -> Void)?

    func start(onUpdate: @escaping (BatteryStatus) -> Void) {
        stop()
        self.onUpdate = onUpdate

        // Immediate initial read
        let initial = readCurrentStatus()
        onUpdate(initial)

        // Event-driven IOKit power source notification
        let context = Unmanaged.passUnretained(self).toOpaque()
        if let source = IOPSNotificationCreateRunLoopSource({ contextPtr in
            guard let contextPtr else { return }
            let service = Unmanaged<BatteryMonitorService>.fromOpaque(contextPtr).takeUnretainedValue()
            DispatchQueue.main.async {
                service.emitCurrentStatus()
            }
        }, context)?.takeRetainedValue() {
            runLoopSource = source
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        }

        // Periodic fallback polling every 30 seconds
        let timer = Timer(timeInterval: 30.0, repeats: true) { [weak self] _ in
            self?.emitCurrentStatus()
        }
        RunLoop.main.add(timer, forMode: .common)
        pollingTimer = timer
    }

    func stop() {
        pollingTimer?.invalidate()
        pollingTimer = nil

        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
            runLoopSource = nil
        }
        onUpdate = nil
    }

    func emitCurrentStatus() {
        let status = readCurrentStatus()
        onUpdate?(status)
    }

    func readCurrentStatus() -> BatteryStatus {
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] else {
            return BatteryStatus(
                hasBattery: false,
                percentage: 100,
                powerSource: .desktopNoBattery,
                updatedAt: Date()
            )
        }

        var internalBatteryDesc: [String: Any]?
        var fallbackBatteryDesc: [String: Any]?

        for source in list {
            guard let desc = IOPSGetPowerSourceDescription(snapshot, source)?.takeUnretainedValue() as? [String: Any] else {
                continue
            }
            let type = desc[kIOPSTypeKey as String] as? String
            if type == (kIOPSInternalBatteryType as String) {
                internalBatteryDesc = desc
                break
            }
            if desc[kIOPSCurrentCapacityKey as String] != nil {
                fallbackBatteryDesc = desc
            }
        }

        guard let desc = internalBatteryDesc ?? fallbackBatteryDesc else {
            return BatteryStatus(
                hasBattery: false,
                percentage: 100,
                powerSource: .desktopNoBattery,
                updatedAt: Date()
            )
        }

        let currentCapacity = desc[kIOPSCurrentCapacityKey as String] as? Int ?? 0
        let maxCapacity = desc[kIOPSMaxCapacityKey as String] as? Int ?? 100
        let percentage: Int
        if maxCapacity > 0 {
            percentage = max(0, min(100, Int((Double(currentCapacity) / Double(maxCapacity) * 100.0).rounded())))
        } else {
            percentage = max(0, min(100, currentCapacity))
        }

        let powerStateRaw = desc[kIOPSPowerSourceStateKey as String] as? String
        let isCharging = desc[kIOPSIsChargingKey as String] as? Bool ?? false

        let powerSource: PowerSourceKind
        if powerStateRaw == (kIOPSACPowerValue as String) {
            powerSource = isCharging ? .acCharging : .acCharged
        } else if powerStateRaw == (kIOPSBatteryPowerValue as String) {
            powerSource = .battery
        } else {
            powerSource = .unknown
        }

        return BatteryStatus(
            hasBattery: true,
            percentage: percentage,
            powerSource: powerSource,
            updatedAt: Date()
        )
    }

    deinit {
        stop()
    }
}
