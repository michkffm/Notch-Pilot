#if os(macOS)
import Foundation
import IOKit.ps
#if SWIFT_PACKAGE
import PilotCore
#endif

struct BatterySnapshot: Equatable {
    let percentage: Int
    let isCharging: Bool
    let isPluggedIn: Bool

    /// Read the built-in battery on demand. An external UPS is not a laptop battery.
    static func read() -> Self? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let sources = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [AnyObject]
        else { return nil }

        for source in sources {
            guard let details = IOPSGetPowerSourceDescription(info, source)?
                .takeUnretainedValue() as? [String: Any],
                details[kIOPSTypeKey] as? String == kIOPSInternalBatteryType,
                details[kIOPSIsPresentKey] as? Bool != false,
                let current = details[kIOPSCurrentCapacityKey] as? Int,
                let maximum = details[kIOPSMaxCapacityKey] as? Int,
                let percentage = BatteryLevel.percentage(current: current, maximum: maximum)
            else { continue }

            return Self(
                percentage: percentage,
                isCharging: details[kIOPSIsChargingKey] as? Bool == true,
                isPluggedIn: details[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
            )
        }
        return nil
    }
}
#endif
