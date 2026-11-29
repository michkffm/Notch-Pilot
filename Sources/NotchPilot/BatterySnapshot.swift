#if os(macOS)
import CoreFoundation
import Foundation
import IOKit.ps
#if SWIFT_PACKAGE
import PilotCore
#endif

struct BatterySnapshot: Equatable {
    let percentage: Int
    let mode: BatteryPowerMode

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
                mode: BatteryPowerMode(
                    actualFull: current >= maximum,
                    isCharging: details[kIOPSIsChargingKey] as? Bool == true,
                    isPluggedIn: details[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
                )
            )
        }
        return nil
    }

    /// A run-loop event source, active only while a panel is observing it.
    @MainActor
    static func changes() -> AsyncStream<Void> {
        let (events, continuation) = AsyncStream<Void>.makeStream(bufferingPolicy: .bufferingNewest(1))
        let box = Unmanaged.passRetained(PowerEventContext(continuation))
        let pointer = box.toOpaque()
        guard let source = IOPSNotificationCreateRunLoopSource({ rawContext in
            if let rawContext {
                Unmanaged<PowerEventContext>.fromOpaque(rawContext)
                    .takeUnretainedValue().continuation.yield()
            }
        }, pointer)?.takeRetainedValue() else {
            box.release()
            continuation.finish()
            return events
        }
        let observer = PowerEventObserver(source: source, context: box)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, CFRunLoopMode.defaultMode)
        continuation.onTermination = { _ in
            Task { @MainActor in observer.invalidate() }
        }
        return events
    }
}

private final class PowerEventContext {
    let continuation: AsyncStream<Void>.Continuation

    init(_ continuation: AsyncStream<Void>.Continuation) {
        self.continuation = continuation
    }
}

@MainActor
private final class PowerEventObserver {
    private let source: CFRunLoopSource
    private let context: Unmanaged<PowerEventContext>

    init(source: CFRunLoopSource, context: Unmanaged<PowerEventContext>) {
        self.source = source
        self.context = context
    }

    func invalidate() {
        CFRunLoopSourceInvalidate(source)
        context.release()
    }
}
#endif
