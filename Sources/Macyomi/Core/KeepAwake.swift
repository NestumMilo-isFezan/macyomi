import Foundation
import IOKit.pwr_mgt

/// Holds a power assertion that stops idle system sleep. Closing the lid
/// still sleeps the Mac. macOS drops the assertion if the app quits or crashes.
@MainActor
final class KeepAwake {
    private var assertionID: IOPMAssertionID = 0
    private(set) var isHolding = false

    func hold(_ on: Bool) {
        guard on != isHolding else { return }
        if on {
            var id = IOPMAssertionID(0)
            let result = IOPMAssertionCreateWithName(
                kIOPMAssertionTypePreventUserIdleSystemSleep as CFString,
                IOPMAssertionLevel(kIOPMAssertionLevelOn),
                "Macyomi: Suwayomi is running" as CFString,
                &id
            )
            guard result == kIOReturnSuccess else { return }
            assertionID = id
            isHolding = true
        } else {
            IOPMAssertionRelease(assertionID)
            assertionID = 0
            isHolding = false
        }
    }
}
