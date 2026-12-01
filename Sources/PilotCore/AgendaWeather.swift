import Foundation

/// One in-memory flight for the explicitly chosen, fixed weather station. No background refresh.
public actor AgendaWeatherStore {
    public typealias Loader = @Sendable (AgendaWeatherSnapshot?) async throws -> AgendaWeatherSnapshot
    private let load: Loader
    private let now: @Sendable () -> Date
    private let uptime: @Sendable () -> TimeInterval
    private var snapshot: AgendaWeatherSnapshot?
    private var retryAt: TimeInterval = 0
    private var active: (id: UUID, task: Task<Void, Never>)?
    private var viewers: [UUID: CheckedContinuation<AgendaWeatherSnapshot?, Never>] = [:]
    var waiterCount: Int { viewers.count }

    public init(now: @escaping @Sendable () -> Date = { Date() },
                uptime: @escaping @Sendable () -> TimeInterval = { ProcessInfo.processInfo.systemUptime },
                load: @escaping Loader) {
        self.now = now
        self.uptime = uptime
        self.load = load
    }

    public func visibleForecast() async -> AgendaWeatherSnapshot? {
        guard !Task.isCancelled else { return nil }
        if let snapshot, snapshot.expires > now() { return snapshot }
        guard uptime() >= retryAt, snapshot.map({ $0.requestAfter <= now() }) ?? true else { return nil }
        let viewer = UUID()
        return await withTaskCancellationHandler {
            await withCheckedContinuation { continuation in
                guard !Task.isCancelled else { continuation.resume(returning: nil); return }
                viewers[viewer] = continuation
                if active == nil {
                    let id = UUID()
                    let previous = snapshot
                    let load = self.load
                    let task = Task {
                        guard !Task.isCancelled else { return }
                        do { finish(id, with: try await load(previous)) }
                        catch { finish(id, with: nil, retryDelay: (error as? AgendaWeatherHTTP.Retry)?.delay ?? 120) }
                    }
                    active = (id, task)
                }
            }
        } onCancel: {
            Task { await self.close(viewer) }
        }
    }

    private func close(_ viewer: UUID) {
        guard let continuation = viewers.removeValue(forKey: viewer) else { return }
        if viewers.isEmpty {
            active?.task.cancel()
            active = nil
        }
        continuation.resume(returning: nil)
    }

    private func finish(_ id: UUID, with result: AgendaWeatherSnapshot?, retryDelay: TimeInterval = 120) {
        guard active?.id == id else { return }
        active = nil
        let reply = result.flatMap { $0.expires > now() ? $0 : nil }
        if let result { snapshot = result }
        else { retryAt = uptime() + retryDelay }
        let waiting = viewers
        viewers.removeAll()
        for continuation in waiting.values { continuation.resume(returning: reply) }
    }
}

#if os(macOS) && NOTCH_EXPERIMENTAL_WEATHER
public enum FrankfurtWeather {
    public static let zone = DWDStationForecast.zone
    public static let endpoint = URL(string: "https://opendata.dwd.de/weather/local_forecasts/mos/MOSMIX_L/single_stations/10637/kml/MOSMIX_L_LATEST_10637.kmz")!
    public static let store = AgendaWeatherStore(load: load)

    static func load(_ previous: AgendaWeatherSnapshot?) async throws -> AgendaWeatherSnapshot {
        let config = URLSessionConfiguration.ephemeral
        config.httpShouldSetCookies = false
        config.httpCookieStorage = nil
        config.urlCache = nil
        config.urlCredentialStorage = nil
        config.timeoutIntervalForResource = 15
        let session = URLSession(configuration: config, delegate: RejectWeatherRedirects(), delegateQueue: nil)
        defer { session.invalidateAndCancel() }
        return try await AgendaWeatherTransport.fetch(session: session, endpoint: endpoint, previous: previous)
    }
}
#endif

#if os(macOS)
enum AgendaWeatherTransport {
    static func fetch(session: URLSession, endpoint: URL, previous: AgendaWeatherSnapshot?,
                      now: @Sendable () -> Date = { Date() }) async throws -> AgendaWeatherSnapshot {
        guard endpoint.scheme == "https", endpoint.user == nil, endpoint.password == nil else {
            throw AgendaWeatherHTTP.Invalid.response
        }
        var request = URLRequest(url: endpoint, cachePolicy: .reloadIgnoringLocalCacheData, timeoutInterval: 10)
        request.setValue("Notch-Pilot/0.1 github.com/michkffm/Notch-Pilot", forHTTPHeaderField: "User-Agent")
        if let etag = previous?.etag { request.setValue(etag, forHTTPHeaderField: "If-None-Match") }
        if let modified = previous?.lastModified { request.setValue(modified, forHTTPHeaderField: "If-Modified-Since") }
        let (stream, response) = try await session.bytes(for: request)
        guard let http = response as? HTTPURLResponse, http.url == endpoint else { throw AgendaWeatherHTTP.Invalid.response }
        if [429, 503].contains(http.statusCode) {
            throw AgendaWeatherHTTP.Retry(header: http.value(forHTTPHeaderField: "Retry-After"), now: now())
        }
        let types = ["application/vnd.google-earth.kmz", "application/octet-stream", "application/zip"]
        guard http.statusCode == 304 || (http.statusCode == 200 &&
                http.mimeType.map(types.contains) == true && http.expectedContentLength <= Int64(DWDStationForecast.maxArchive))
        else { throw AgendaWeatherHTTP.Invalid.response }
        var body = Data()
        if http.statusCode == 200 {
            for try await byte in stream {
                guard body.count < DWDStationForecast.maxArchive else { throw AgendaWeatherHTTP.Invalid.response }
                body.append(byte)
            }
        }
        try Task.checkCancellation()
        return try AgendaWeatherHTTP.snapshot(status: http.statusCode,
            expires: http.value(forHTTPHeaderField: "Expires"),
            cacheControl: http.value(forHTTPHeaderField: "Cache-Control"),
            age: http.value(forHTTPHeaderField: "Age"),
            etag: http.value(forHTTPHeaderField: "ETag"),
            modified: http.value(forHTTPHeaderField: "Last-Modified"),
            data: body, previous: previous, now: now())
    }
}

#if NOTCH_EXPERIMENTAL_WEATHER
private final class RejectWeatherRedirects: NSObject, URLSessionTaskDelegate, Sendable {
    func urlSession(_ session: URLSession, task: URLSessionTask, willPerformHTTPRedirection response: HTTPURLResponse,
                    newRequest request: URLRequest) async -> URLRequest? { nil }
}
#endif
#endif

public struct AgendaWeatherSnapshot: Sendable {
    public let forecast: DWDStationForecast
    public let expires: Date
    let lastModified: String?
    let etag: String?
    let requestAfter: Date
}

enum AgendaWeatherHTTP {
    enum Invalid: Error { case response }
    struct Retry: Error {
        let delay: TimeInterval
        init(header: String?, now: Date) {
            let seconds = header.flatMap { Int($0).map(Double.init) ?? AgendaWeatherHTTP.date($0)?.timeIntervalSince(now) }
            delay = min(max(seconds ?? 120, 120), 86_400)
        }
    }

    private static func date(_ header: String?) -> Date? {
        guard let header, header.utf8.count == 29 else { return nil }
        let format = DateFormatter()
        format.calendar = Calendar(identifier: .gregorian)
        format.locale = Locale(identifier: "en_US_POSIX")
        format.timeZone = TimeZone(secondsFromGMT: 0)
        format.dateFormat = "EEE, dd MMM yyyy HH:mm:ss 'GMT'"
        guard let result = format.date(from: header), format.string(from: result) == header else { return nil }
        return result
    }

    private static func entityTag(_ raw: String?) -> String? {
        guard let raw, raw.utf8.count <= 192 else { return nil }
        let tag = raw.hasPrefix("W/") ? raw.dropFirst(2) : raw[...]
        guard tag.utf8.count >= 2, tag.first == "\"",
              tag.last == "\"", tag.dropFirst().dropLast().utf8.allSatisfy({ $0 == 33 || (35...126).contains($0) })
        else { return nil }
        return raw
    }

    static func snapshot(status: Int, expires: String? = nil, cacheControl: String? = nil, age: String? = nil,
                         etag: String? = nil, modified: String? = nil, data: Data,
                         previous: AgendaWeatherSnapshot?, now: Date) throws -> AgendaWeatherSnapshot {
        let directives = (cacheControl ?? "").lowercased().split(separator: ",")
            .map { $0.trimmingCharacters(in: .whitespaces) }
        guard !directives.contains("no-store"),
              !directives.contains(where: { $0 == "no-cache" || $0.hasPrefix("no-cache=") }) else { throw Invalid.response }
        let maxAges = directives.filter { $0.hasPrefix("max-age=") }
        guard maxAges.count <= 1 else { throw Invalid.response }
        let expiry: Date
        if let value = maxAges.first {
            guard let duration = Int(value.dropFirst("max-age=".count)), duration >= 0,
                  let consumed = Int(age ?? "0"), consumed >= 0 else { throw Invalid.response }
            expiry = now.addingTimeInterval(TimeInterval(max(0, duration - consumed)))
        } else {
            expiry = date(expires) ?? now.addingTimeInterval(900)
        }
        guard expiry > now else { throw Invalid.response }
        let forecast: DWDStationForecast
        let validatedModified = date(modified).flatMap { $0 <= now ? modified : nil }
        let validatedTag = entityTag(etag)
        let newTag: String?
        let newModified: String?
        switch status {
        case 200:
            forecast = try DWDStationForecast.read(data, now: now)
            newTag = validatedTag
            newModified = validatedModified
        case 304:
            guard let previous, previous.etag != nil || previous.lastModified != nil else { throw Invalid.response }
            forecast = previous.forecast
            newTag = validatedTag ?? previous.etag
            newModified = validatedModified ?? previous.lastModified
        default:
            throw Invalid.response
        }
        let safeExpiry = min(expiry, now.addingTimeInterval(3600), forecast.issued.addingTimeInterval(DWDStationForecast.maxAge))
        return AgendaWeatherSnapshot(forecast: forecast, expires: safeExpiry,
                                     lastModified: newModified, etag: newTag, requestAfter: expiry)
    }
}
