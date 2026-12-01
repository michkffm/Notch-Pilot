import Foundation
import XCTest
import ZIPFoundation
@testable import PilotCore

final class AgendaWeatherTests: XCTestCase {
    private static let issue = ISO8601DateFormatter().date(from: "2026-11-29T21:00:00Z")!
    fileprivate static let now = issue.addingTimeInterval(6 * 3600)
    fileprivate static let modified = "Sun, 29 Nov 2026 22:00:00 GMT"
    fileprivate static let tag = #""fixture-10637""#

    fileprivate static func body(missingIndex: Int? = nil) throws -> Data {
        let iso = ISO8601DateFormatter()
        let times = (1...60).map {
            "<dwd:TimeStep>\(iso.string(from: issue.addingTimeInterval(Double($0) * 3600)))</dwd:TimeStep>"
        }.joined()
        let values = (1...60).map { $0 == missingIndex ? "-" : "275.15" }.joined(separator: " ")
        let xml = """
            <kml xmlns="http://www.opengis.net/kml/2.2" xmlns:dwd="https://opendata.dwd.de/weather/lib/pointforecast_dwd_extension_V1_0.xsd">
              <Document><ExtendedData><dwd:ProductDefinition><dwd:ProductID>MOSMIX</dwd:ProductID>
                <dwd:IssueTime>2026-11-29T21:00:00Z</dwd:IssueTime>
                <dwd:ForecastTimeSteps>\(times)</dwd:ForecastTimeSteps>
              </dwd:ProductDefinition></ExtendedData>
              <Placemark><name>10637</name><ExtendedData>
                <dwd:Forecast dwd:elementName="TTT"><dwd:value>\(values)</dwd:value></dwd:Forecast>
              </ExtendedData></Placemark></Document>
            </kml>
            """
        let bytes = Data(xml.utf8)
        let archive = try Archive(accessMode: .create)
        try archive.addEntry(with: "MOSMIX_L_2026112921_10637.kml", type: .file,
                             uncompressedSize: Int64(bytes.count), compressionMethod: .deflate) { pos, size in
            let start = Int(pos)
            return bytes.subdata(in: start..<(start + size))
        }
        return try XCTUnwrap(archive.data)
    }

    private static func response() throws -> AgendaWeatherSnapshot {
        try AgendaWeatherHTTP.snapshot(status: 200, cacheControl: "max-age=900", age: "30",
            etag: tag, modified: modified, data: body(), previous: nil, now: now)
    }

    func testResponseUsesRemainingMaxAgeAndExactValidators() throws {
        let original = try Self.response()
        XCTAssertEqual(original.expires.timeIntervalSince(Self.now), 870)
        XCTAssertEqual(original.lastModified, Self.modified)
        XCTAssertEqual(original.etag, Self.tag)
        let remaining = try XCTUnwrap(original.forecast.localDay(offset: 0, now: Self.now, remainingOnly: true))
        XCTAssertEqual(remaining.available, 20)
        XCTAssertEqual(remaining.range?.lowerBound, 2)
        let renewed = try AgendaWeatherHTTP.snapshot(status: 304, data: Data(), previous: original, now: original.expires)
        XCTAssertEqual(renewed.lastModified, Self.modified)
        XCTAssertEqual(renewed.etag, Self.tag)
        XCTAssertGreaterThan(renewed.expires, original.expires)
        XCTAssertThrowsError(try AgendaWeatherHTTP.snapshot(status: 304, data: Data(), previous: nil, now: Self.now))
        XCTAssertThrowsError(try AgendaWeatherHTTP.snapshot(status: 200, cacheControl: "no-store",
            data: Self.body(), previous: nil, now: Self.now))
    }

    func testRevalidationDoesNotExtendDisplayAgeOrShortenProviderCooldown() throws {
        let original = try Self.response()
        let hardLimit = original.forecast.issued.addingTimeInterval(DWDStationForecast.maxAge)
        let renewed = try AgendaWeatherHTTP.snapshot(status: 304, expires: "Mon, 30 Nov 2026 10:00:00 GMT",
            data: Data(), previous: original, now: hardLimit.addingTimeInterval(30))
        XCTAssertEqual(renewed.expires, hardLimit)
        XCTAssertGreaterThan(renewed.requestAfter, renewed.expires)
    }

    func testMissingHourlyValueWithholdsRange() throws {
        let forecast = try DWDStationForecast.read(Self.body(missingIndex: 12), now: Self.now)
        let incomplete = try XCTUnwrap(forecast.localDay(offset: 0, now: Self.now, remainingOnly: true))
        XCTAssertEqual(incomplete.available, 19)
        XCTAssertNil(incomplete.range)
        XCTAssertNotNil(forecast.localDay(offset: 1, now: Self.now)?.range)
    }

    func testRetryAfterHonorsHeaderAndBounds() {
        XCTAssertEqual(AgendaWeatherHTTP.Retry(header: "480", now: Self.now).delay, 480)
        XCTAssertEqual(AgendaWeatherHTTP.Retry(header: "5", now: Self.now).delay, 120)
        XCTAssertEqual(AgendaWeatherHTTP.Retry(header: "9223372036854775807", now: Self.now).delay, 86400)
        XCTAssertEqual(AgendaWeatherHTTP.Retry(header: "Mon, 30 Nov 2026 03:10:00 GMT", now: Self.now).delay, 600)
    }

    #if os(macOS)
    private func fixtureSession() -> URLSession {
        let config = URLSessionConfiguration.ephemeral
        config.protocolClasses = [WeatherFixtureProtocol.self]
        config.urlCache = nil
        return URLSession(configuration: config)
    }

    func testNativeHTTPGetAndConditionalGetWithoutNetwork() async throws {
        let session = fixtureSession()
        defer { session.invalidateAndCancel() }
        let endpoint = URL(string: "https://notch-weather-test.invalid/forecast")!
        let first = try await AgendaWeatherTransport.fetch(session: session, endpoint: endpoint, previous: nil,
                                                            now: { Self.now })
        XCTAssertEqual(first.etag, Self.tag)
        XCTAssertEqual(first.lastModified, Self.modified)
        let second = try await AgendaWeatherTransport.fetch(session: session, endpoint: endpoint, previous: first,
                                                             now: { Self.now.addingTimeInterval(900) })
        XCTAssertEqual(second.forecast.issued, first.forecast.issued)
        XCTAssertGreaterThan(second.expires, first.expires)
    }

    func testNativeHTTPChecksMIMEAndBothSizeLimits() async throws {
        let session = fixtureSession()
        defer { session.invalidateAndCancel() }
        for path in ["bad-mime", "large-length", "large-stream", "foreign-url"] {
            let endpoint = URL(string: "https://notch-weather-test.invalid/" + path)!
            do {
                _ = try await AgendaWeatherTransport.fetch(session: session, endpoint: endpoint,
                                                            previous: nil, now: { Self.now })
                XCTFail(path + " should not be accepted")
            } catch AgendaWeatherHTTP.Invalid.response {} catch {
                XCTFail(path + ": unexpected error: " + String(describing: error))
            }
        }
    }

    func testNativeHTTPHandlesServerThrottlingWithoutNetwork() async throws {
        let session = fixtureSession()
        defer { session.invalidateAndCancel() }
        let endpoint = URL(string: "https://notch-weather-test.invalid/limit")!
        do {
            _ = try await AgendaWeatherTransport.fetch(session: session, endpoint: endpoint,
                                                        previous: nil, now: { Self.now })
            XCTFail("Server 429 should be deferred")
        } catch let retry as AgendaWeatherHTTP.Retry {
            XCTAssertEqual(retry.delay, 480)
        }
    }
    #endif

    func testClosingOneViewerDoesNotCancelOtherViewer() async throws {
        let source = WeatherTestSource()
        let sample = try Self.response()
        let store = AgendaWeatherStore(now: { Self.now }) { _ in try await source.query(sample) }
        let first = Task { await store.visibleForecast() }
        let second = Task { await store.visibleForecast() }
        for _ in 0..<200 {
            if await store.waiterCount == 2 { break }
            try await Task.sleep(for: .milliseconds(2))
        }
        let count = await store.waiterCount
        XCTAssertEqual(count, 2)
        first.cancel()
        let firstResult = await first.value
        XCTAssertNil(firstResult)
        let secondResult = await second.value
        XCTAssertNotNil(secondResult)
        let cached = await store.visibleForecast()
        XCTAssertNotNil(cached)
        let calls = await source.calls
        let cancelled = await source.cancelled
        XCTAssertEqual(calls, 1)
        XCTAssertEqual(cancelled, 0)
    }

    func testLastViewerCancelsAndNextViewerCanFetch() async throws {
        let source = WeatherTestSource()
        let sample = try Self.response()
        let store = AgendaWeatherStore(now: { Self.now }) { _ in try await source.query(sample) }
        let first = Task { await store.visibleForecast() }
        for _ in 0..<200 {
            if await source.calls == 1 { break }
            try await Task.sleep(for: .milliseconds(2))
        }
        let callsAtClose = await source.calls
        XCTAssertEqual(callsAtClose, 1)
        first.cancel()
        let empty = await first.value
        XCTAssertNil(empty)
        let newResult = await store.visibleForecast()
        XCTAssertNotNil(newResult)
        let calls = await source.calls
        let cancelled = await source.cancelled
        XCTAssertEqual(calls, 2)
        XCTAssertEqual(cancelled, 1)
    }
}

private actor WeatherTestSource {
    private(set) var calls = 0
    private(set) var cancelled = 0

    func query(_ sample: AgendaWeatherSnapshot) async throws -> AgendaWeatherSnapshot {
        calls += 1
        do { try await Task.sleep(for: .milliseconds(650)) }
        catch { cancelled += 1; throw error }
        return sample
    }
}

#if os(macOS)
private final class WeatherFixtureProtocol: URLProtocol, @unchecked Sendable {
    override class func canInit(with request: URLRequest) -> Bool {
        request.url?.host == "notch-weather-test.invalid"
    }

    override class func canonicalRequest(for request: URLRequest) -> URLRequest { request }

    override func startLoading() {
        do {
            guard let url = request.url, request.httpMethod == "GET",
                  request.value(forHTTPHeaderField: "User-Agent")?.hasPrefix("Notch-Pilot/") == true else {
                throw URLError(.badURL)
            }
            var responseURL = url
            var status = 200
            var headers = ["Content-Type": "application/vnd.google-earth.kmz"]
            var bytes = Data()
            switch url.path {
            case "/forecast":
                if let tag = request.value(forHTTPHeaderField: "If-None-Match") {
                    guard tag == AgendaWeatherTests.tag,
                          request.value(forHTTPHeaderField: "If-Modified-Since") == AgendaWeatherTests.modified else {
                        throw URLError(.badServerResponse)
                    }
                    status = 304
                } else {
                    guard request.value(forHTTPHeaderField: "If-Modified-Since") == nil else {
                        throw URLError(.badServerResponse)
                    }
                    bytes = try AgendaWeatherTests.body()
                    headers["Last-Modified"] = AgendaWeatherTests.modified
                    headers["ETag"] = AgendaWeatherTests.tag
                    headers["Content-Length"] = String(bytes.count)
                }
            case "/bad-mime":
                headers["Content-Type"] = "text/html"
                bytes = try AgendaWeatherTests.body()
            case "/large-length":
                headers["Content-Length"] = "65537"
            case "/large-stream":
                bytes = Data(count: 65537)
            case "/foreign-url":
                // Simulates a return from a URL other than the requested one without doing a redirect/network.
                responseURL = URL(string: "https://notch-weather-test.invalid/elsewhere")!
            case "/limit":
                status = 429
                headers["Retry-After"] = "480"
            default: throw URLError(.unsupportedURL)
            }
            guard let response = HTTPURLResponse(url: responseURL, statusCode: status,
                                                 httpVersion: "HTTP/1.1", headerFields: headers) else {
                throw URLError(.badServerResponse)
            }
            client?.urlProtocol(self, didReceive: response, cacheStoragePolicy: .notAllowed)
            if !bytes.isEmpty { client?.urlProtocol(self, didLoad: bytes) }
            client?.urlProtocolDidFinishLoading(self)
        } catch {
            client?.urlProtocol(self, didFailWithError: error)
        }
    }

    override func stopLoading() {}
}
#endif

#if os(macOS) && NOTCH_EXPERIMENTAL_WEATHER
final class DWDLiveAcceptanceTests: XCTestCase {
    // One deliberate, bounded request. Never a default unit test or a polling job.
    func testSinglePublicFrankfurtForecastThroughAppTransport() async throws {
        guard ProcessInfo.processInfo.environment["NOTCH_DWD_LIVE_CHECK"] == "1" else {
            throw XCTSkip("Explicit DWD live check not enabled")
        }
        let snapshot = try await FrankfurtWeather.load(nil)
        let now = Date()
        XCTAssertLessThanOrEqual(snapshot.forecast.issued, now)
        XCTAssertGreaterThan(snapshot.expires, now)
        let tomorrow = try XCTUnwrap(snapshot.forecast.localDay(offset: 1, now: now))
        XCTAssertGreaterThan(tomorrow.available, 0)
        XCTAssertLessThanOrEqual(tomorrow.available, tomorrow.expected)
    }
}
#endif
