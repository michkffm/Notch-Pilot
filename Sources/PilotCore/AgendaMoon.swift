import Foundation

public enum AgendaMoon: Int, Equatable, Sendable {
    case newMoon, waxingCrescent, firstQuarter, waxingGibbous
    case fullMoon, waningGibbous, lastQuarter, waningCrescent

    private static let reference = Date(timeIntervalSince1970: 947_182_440) // 2000-01-06 18:14 UTC
    private static let synodicMonth = 29.530588853 * 86_400

    // MJD in Terrestrial Time, U.S. Naval Observatory Circular 169.
    // Times converted with about 69 s TT–UTC; the cards show dates, not instants.
    private static let primaryTimesTT: [Double] = [
        61058.8286, 61066.2003, 61072.9239, 61080.5307,
        61088.5016, 61095.5200, 61102.4855, 61110.4025,
        61118.0588, 61124.8048, 61132.0924, 61140.2033,
        61147.4950, 61154.1062, 61161.7252, 61169.8831,
        61176.8348, 61183.4668, 61191.3655, 61199.4178,
        61206.1218, 61212.9143, 61220.9985, 61228.8126,
        61235.4061, 61242.4630, 61250.6089, 61258.0990,
        61264.7347, 61272.1163, 61280.1803, 61287.3280,
        61294.1446, 61301.8645, 61309.7015, 61316.5599,
        61323.6606, 61331.6763, 61339.1756, 61345.8539,
        61353.2939, 61361.4923, 61368.6213, 61375.2568,
        61383.0368, 61391.2387, 61398.0621, 61404.7921,
        61412.8511, 61420.8581, 61427.5129, 61434.4560,
        61442.6648, 61450.3330, 61456.9756, 61464.2206,
        61472.3962, 61479.6850, 61486.4479, 61494.0383,
        61501.9946, 61508.9568, 61515.9363, 61523.8465,
        61531.4581, 61538.1980, 61545.4585, 61553.5827,
        61560.8205, 61567.4565, 61575.0316, 61583.2052,
        61590.1272, 61596.7779, 61604.6570, 61612.7056,
        61619.4211, 61626.2051, 61634.3124, 61642.1031,
        61648.7377, 61655.7726, 61663.9616, 61671.4317,
        61678.1092, 61685.4921, 61693.5751, 61700.7294,
        61707.5679, 61715.3341, 61723.1438, 61730.0343,
        61737.1428, 61745.2245, 61752.6735, 61759.3834,
        61766.8427, 61775.0705, 61782.1696, 61788.8105,
        61796.6345, 61804.7997, 61811.6284, 61818.3397,
        61826.4434, 61834.3774, 61841.0467, 61847.9750,
        61856.1892, 61863.8032, 61870.4360, 61877.6931,
        61885.8250, 61892.3179, 61899.8265, 61907.4474,
        61915.3454,
    ]
    private static let marks = primaryTimesTT.enumerated().map { i, mjd in
        (Date(timeIntervalSince1970: (mjd - 40_587) * 86_400 - 69.184),
         AgendaMoon(rawValue: (i % 4) * 2) ?? .newMoon)
    }

    public static func phase(on date: Date, calendar: Calendar = .autoupdatingCurrent) -> AgendaMoon {
        guard let interval = calendar.dateInterval(of: .day, for: date) else { return .newMoon }
        if let main = marks.first(where: { $0.0 >= interval.start && $0.0 < interval.end }) { return main.1 }
        let noon = interval.start.addingTimeInterval(interval.duration / 2)
        if let first = marks.first, let last = marks.last, (first.0...last.0).contains(noon),
           let prior = marks.last(where: { $0.0 < noon }) {
            return AgendaMoon(rawValue: (prior.1.rawValue + 1) % 8) ?? .newMoon
        }
        // Outside the bundled ephemeris, show a mean-cycle estimate.
        let fraction = noon.timeIntervalSince(reference) / synodicMonth
        let octant = Int(((fraction - floor(fraction)) * 8).rounded()) % 8
        return AgendaMoon(rawValue: octant) ?? .newMoon
    }

    public static func hasEphemeris(on date: Date, calendar: Calendar = .autoupdatingCurrent) -> Bool {
        guard let first = marks.first, let last = marks.last else { return false }
        return calendar.startOfDay(for: first.0) <= calendar.startOfDay(for: date) &&
            calendar.startOfDay(for: date) <= calendar.startOfDay(for: last.0)
    }
}
