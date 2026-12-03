/// Converts the relative capacities reported by a power source into a display value.
public enum BatteryLevel {
    public static func percentage(current: Int, maximum: Int) -> Int? {
        guard current >= 0, maximum > 0 else { return nil }
        let fraction = Double(min(current, maximum)) / Double(maximum)
        return Int((100 * fraction).rounded())
    }
}

/// Charging status is separate from capacity, including optimized charge holds.
public enum BatteryPowerMode: Equatable, Sendable {
    case battery, pluggedIn, charging, full

    public init(actualFull: Bool, isCharging: Bool, isPluggedIn: Bool) {
        if isCharging {
            self = .charging
        } else if isPluggedIn {
            self = actualFull ? .full : .pluggedIn
        } else {
            self = .battery
        }
    }
}

public enum BatterySignal: Equatable, Sendable {
    case normal, chargingOrFull, low, critical

    public init(percentage: Int, mode: BatteryPowerMode, actualFull: Bool = false) {
        if mode == .charging || mode == .full || actualFull { self = .chargingOrFull }
        else if percentage <= 10 { self = .critical }
        else if percentage <= 20 { self = .low }
        else { self = .normal }
    }
}
