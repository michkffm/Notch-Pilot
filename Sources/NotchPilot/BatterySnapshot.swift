#if os(macOS)
import CoreFoundation
import Foundation
import IOKit.ps
import Observation
#if SWIFT_PACKAGE
import PilotCore
#endif

struct BatterySnapshot: Equatable {
    let percentage: Int
    let actualFull: Bool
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

            let actualFull = current >= maximum
            return Self(
                percentage: percentage,
                actualFull: actualFull,
                mode: BatteryPowerMode(
                    actualFull: actualFull,
                    isCharging: details[kIOPSIsChargingKey] as? Bool == true,
                    isPluggedIn: details[kIOPSPowerSourceStateKey] as? String == kIOPSACPowerValue
                )
            )
        }
        return nil
    }

    /// Subscribes on the main run loop. The returned action removes the source synchronously.
    @MainActor
    static func observe(_ update: @escaping @MainActor () -> Void) -> (@MainActor () -> Void)? {
        let context = Unmanaged.passRetained(PowerEventContext(update))
        guard let source = IOPSNotificationCreateRunLoopSource({ rawContext in
            guard let rawContext else { return }
            let box = Unmanaged<PowerEventContext>.fromOpaque(rawContext).takeUnretainedValue()
            MainActor.assumeIsolated { box.update() }
        }, context.toOpaque())?.takeRetainedValue() else {
            context.release()
            return nil
        }
        CFRunLoopAddSource(CFRunLoopGetMain(), source, CFRunLoopMode.defaultMode)
        return {
            CFRunLoopSourceInvalidate(source)
            context.release()
        }
    }
}

@MainActor
private final class PowerEventContext {
    let update: @MainActor () -> Void

    init(_ update: @escaping @MainActor () -> Void) {
        self.update = update
    }
}

@MainActor
@Observable
final class BatteryMonitor {
    static let shared = BatteryMonitor()
    private(set) var snapshot: BatterySnapshot?
    @ObservationIgnored private var panels: Set<UUID> = []
    @ObservationIgnored private var stop: (@MainActor () -> Void)?
    private let read: @MainActor () -> BatterySnapshot?
    private let observe: @MainActor (@escaping @MainActor () -> Void) -> (@MainActor () -> Void)?

    init(
        read: @escaping @MainActor () -> BatterySnapshot? = { BatterySnapshot.read() },
        observe: @escaping @MainActor (@escaping @MainActor () -> Void) -> (@MainActor () -> Void)? =
            { BatterySnapshot.observe($0) }
    ) {
        self.read = read
        self.observe = observe
    }

    func attach(_ panel: UUID) {
        guard panels.insert(panel).inserted, panels.count == 1 else { return }
        stop = observe { [weak self] in self?.refresh() }
        refresh()
    }

    func detach(_ panel: UUID) {
        guard panels.remove(panel) != nil, panels.isEmpty else { return }
        stop?()
        stop = nil
        snapshot = nil
    }

    private func refresh() {
        guard !panels.isEmpty else { return }
        let next = read()
        if next != snapshot { snapshot = next }
    }
}
#endif
