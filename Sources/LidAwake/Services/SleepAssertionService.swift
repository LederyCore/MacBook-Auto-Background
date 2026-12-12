import Foundation
import IOKit.pwr_mgt

/// Manages an IOKit power assertion (`kIOPMAssertionTypePreventUserIdleSystemSleep`)
/// so the Mac stays awake even when the display is dimmed or turned off.
final class SleepAssertionService {
    private var assertionID: IOPMAssertionID = 0
    private let lock = NSLock()

    var isActive: Bool {
        lock.lock()
        defer { lock.unlock() }
        return assertionID != 0
    }

    @discardableResult
    func acquire(reason: String = "LidAwake preventing idle system sleep") -> Bool {
        lock.lock()
        defer { lock.unlock() }

        if assertionID != 0 {
            return true
        }

        var newID: IOPMAssertionID = 0
        let result = IOPMAssertionCreateWithName(
            kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
            IOPMAssertionLevel(kIOPMAssertionLevelOn),
            reason as CFString,
            &newID
        )

        if result == kIOReturnSuccess {
            assertionID = newID
            return true
        }
        return false
    }

    func release() {
        lock.lock()
        let currentID = assertionID
        assertionID = 0
        lock.unlock()

        if currentID != 0 {
            IOPMAssertionRelease(currentID)
        }
    }

    deinit {
        release()
    }
}
