/// Converts the relative capacities reported by a power source into a display value.
public enum BatteryLevel {
    public static func percentage(current: Int, maximum: Int) -> Int? {
        guard current >= 0, maximum > 0 else { return nil }
        let fraction = Double(min(current, maximum)) / Double(maximum)
        return Int((100 * fraction).rounded())
    }
}
