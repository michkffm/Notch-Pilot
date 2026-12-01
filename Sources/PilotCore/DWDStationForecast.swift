import Foundation
import ZIPFoundation
#if canImport(FoundationXML)
import FoundationXML
#endif

public struct DWDStationForecast: Sendable {
    enum Rejected: Error { case archive, document, station, series, stale }
    public let issued: Date
    static let maxArchive = 64 * 1024
    static let maxAge: TimeInterval = 12 * 3600
    public static let zone = TimeZone(identifier: "Europe/Berlin")!
    let values: [Date: Double]
    private static let station = "10637"
    private static let kmlURI = "http://www.opengis.net/kml/2.2"
    private static let dwdURI = "https://opendata.dwd.de/weather/lib/pointforecast_dwd_extension_V1_0.xsd"

    static func read(_ payload: Data, now: Date) throws -> Self {
        let maxXML = 768 * 1024
        guard (1...maxArchive).contains(payload.count) else { throw Rejected.archive }
        let archive = try Archive(data: payload, accessMode: .read)
        let list = archive.makeIterator()
        guard let entry = list.next(), list.next() == nil, entry.type == .file,
              entry.uncompressedSize > 0, entry.uncompressedSize <= UInt64(maxXML),
              entry.path.range(of: #"^MOSMIX_L_[0-9]{10}_10637\.kml$"#, options: .regularExpression) == entry.path.startIndex..<entry.path.endIndex
        else { throw Rejected.archive }

        var bytes = Data()
        bytes.reserveCapacity(Int(entry.uncompressedSize))
        let checksum = try archive.extract(entry, bufferSize: 16 * 1024, skipCRC32: false) { chunk in
            guard chunk.count <= maxXML - bytes.count else { throw Rejected.archive }
            bytes.append(chunk)
        }
        guard bytes.count == Int(entry.uncompressedSize), checksum == entry.checksum,
              let text = String(data: bytes, encoding: .utf8), !text.contains("\u{0}"),
              !text.contains("<!DOCTYPE"), !text.contains("<!ENTITY") else { throw Rejected.document }
        let xml = try XMLDocument(xmlString: text, options: [.nodeLoadExternalEntitiesNever])
        func children(_ parent: XMLNode, _ name: String, _ uri: String) -> [XMLElement] {
            (parent.children ?? []).compactMap {
                guard let element = $0 as? XMLElement, element.localName == name, element.uri == uri else { return nil }
                return element
            }
        }
        func unique(_ parent: XMLNode, _ name: String, _ uri: String) throws -> XMLElement {
            let elements = children(parent, name, uri)
            guard elements.count == 1, let element = elements.first else { throw Rejected.document }
            return element
        }
        guard let root = xml.rootElement(), root.localName == "kml", root.uri == kmlURI else { throw Rejected.document }
        let doc = try unique(root, "Document", kmlURI)
        let point = try unique(doc, "Placemark", kmlURI)
        guard try unique(point, "name", kmlURI).stringValue == station else { throw Rejected.station }
        let product = try unique(unique(doc, "ExtendedData", kmlURI), "ProductDefinition", dwdURI)
        guard try unique(product, "ProductID", dwdURI).stringValue == "MOSMIX" else { throw Rejected.document }

        let standard = ISO8601DateFormatter()
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        func utc(_ node: XMLElement) throws -> Date {
            guard let text = node.stringValue, text.hasSuffix("Z"),
                  let date = fractional.date(from: text) ?? standard.date(from: text)
            else { throw Rejected.series }
            guard date.timeIntervalSince1970.truncatingRemainder(dividingBy: 3600) == 0 else { throw Rejected.series }
            return date
        }
        let issue = try utc(unique(product, "IssueTime", dwdURI))
        guard let stamp = entry.path.split(separator: "_").dropFirst(2).first else { throw Rejected.archive }
        let issueName = DateFormatter()
        issueName.calendar = Calendar(identifier: .gregorian)
        issueName.locale = Locale(identifier: "en_US_POSIX")
        issueName.timeZone = TimeZone(secondsFromGMT: 0)
        issueName.dateFormat = "yyyyMMddHH"
        guard issueName.string(from: issue) == stamp else { throw Rejected.archive }
        guard (0..<maxAge).contains(now.timeIntervalSince(issue)) else { throw Rejected.stale }
        let steps = children(try unique(product, "ForecastTimeSteps", dwdURI), "TimeStep", dwdURI)
        guard (1...300).contains(steps.count) else { throw Rejected.series }
        let times = try steps.map(utc)
        guard let start = times.first, start > issue, start.timeIntervalSince(issue) <= 3600,
              zip(times, times.dropFirst()).allSatisfy({ $1.timeIntervalSince($0) == 3600 })
        else { throw Rejected.series }

        let metadata = try unique(point, "ExtendedData", kmlURI)
        let temperatureFields = children(metadata, "Forecast", dwdURI).filter {
            $0.attribute(forLocalName: "elementName", uri: dwdURI)?.stringValue == "TTT"
        }
        guard temperatureFields.count == 1, let field = temperatureFields.first,
              let raw = try unique(field, "value", dwdURI).stringValue else { throw Rejected.series }
        let entries = raw.split(whereSeparator: \.isWhitespace)
        guard entries.count == times.count else { throw Rejected.series }
        var values: [Date: Double] = [:]
        for (hour, entry) in zip(times, entries) where entry != "-" {
            guard let value = Double(entry), (173.15...343.15).contains(value) else { throw Rejected.series }
            values[hour] = value - 273.15
        }
        return Self(issued: issue, values: values)
    }

    public struct Day: Sendable {
        public let available: Int
        public let expected: Int
        public let range: ClosedRange<Double>?
    }

    public func localDay(offset: Int, now: Date, remainingOnly: Bool = false) -> Day? {
        guard (0...1).contains(offset) else { return nil }
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = Self.zone
        guard let date = calendar.date(byAdding: .day, value: offset, to: now),
              let day = calendar.dateInterval(of: .day, for: date) else { return nil }
        let hours = Int(day.duration / 3600)
        let slotTimes = (0..<hours).map { day.start.addingTimeInterval(Double($0) * 3600) }
            .filter { !remainingOnly || $0 >= now }
        let temperatures = slotTimes.compactMap { values[$0] }
        let range: ClosedRange<Double>?
        if temperatures.count == slotTimes.count, let low = temperatures.min(), let high = temperatures.max() {
            range = low...high
        } else { range = nil }
        return Day(available: temperatures.count, expected: slotTimes.count, range: range)
    }
}
