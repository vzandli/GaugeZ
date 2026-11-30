// Adapted from Codenotch, Copyright (c) 2026 Vinz, MIT License.
// See ThirdPartyNotices.txt.
import Foundation
import SQLite3

/// Reads OpenCode Go plan usage from the official endpoint, with the key OpenCode itself stores
/// on sign-in. Only OpenCode's own two entries (`opencode` and `opencode-go`) are read: the other
/// entries are other vendors' keys, and claiming one would report the wrong account under
/// OpenCode's name.
actor OpenCodeUsageProvider: UsageProviding {
    private let session: URLSession
    private let retryPolicy: ProviderRetryPolicy
    private let loadCredentials: @Sendable () -> OpenCodeCredentials.Credential?

    init(session: URLSession? = nil, retryPolicy: ProviderRetryPolicy? = nil,
         loadCredentials: @escaping @Sendable () -> OpenCodeCredentials.Credential? = { OpenCodeCredentials.load() }) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.waitsForConnectivity = false
        configuration.urlCache = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        self.session = session ?? URLSession(configuration: configuration)
        self.retryPolicy = retryPolicy ?? ProviderRetryPolicy(provider: .opencode)
        self.loadCredentials = loadCredentials
    }

    func fetchSnapshot() async throws -> UsageSnapshot {
        try retryPolicy.check()
        // Re-read on every fetch: an ordinary file, so no prompt, and the key rotates on sign-in.
        guard let credential = loadCredentials() else { throw OpenCodeProviderError.notSignedIn }

        var request = URLRequest(url: OpenCodeUsageParser.endpoint)
        request.httpMethod = "GET"
        request.setValue("Bearer \(credential.token)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("GaugeZ/\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1")", forHTTPHeaderField: "User-Agent")

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw OpenCodeProviderError.offline(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw OpenCodeProviderError.malformed }
        switch http.statusCode {
        case 200..<300: break
        // Upstream serves "no Go plan on this key" through the same branch as a bad key. An
        // expired console key says so by code, and signing in again will not renew it.
        case 401: throw OpenCodeUsageParser.isExpiredKey(data) ? OpenCodeProviderError.keyExpired : OpenCodeProviderError.unauthorized
        // A valid key that is not entitled to Go: readable, metering nothing. Not a fault.
        case 403: throw OpenCodeProviderError.noPlan
        case 429: throw retryPolicy.throttled(response: http)
        case 500...599: throw OpenCodeProviderError.server(http.statusCode)
        default: throw OpenCodeProviderError.unexpectedStatus(http.statusCode)
        }

        let windows = try OpenCodeUsageParser.windows(from: data)
        retryPolicy.succeeded()
        return UsageSnapshot(
            provider: .opencode,
            accountID: nil,
            planName: "OpenCode Go",
            windows: windows,
            observedAt: .now,
            source: "OpenCode sign-in · opencode.ai Go plan",
            health: .live
        )
    }
}

/// The Go usage key OpenCode keeps on this Mac, borrowed and never written.
///
/// Two stores, both under `~/.local/share/opencode`: `opencode.db`'s `credential` table, which
/// OpenCode 2.x keeps current, and the older `auth.json`. After the Console migration the live
/// key is a console key (`oc_sk_…`) stored under `opencode`; the leftover `opencode-go` entry is
/// the old `sk-` key, which the usage endpoint now rejects. So a console key wins wherever it
/// sits: database `opencode`, database `opencode-go`, file `opencode`, file `opencode-go`. With
/// no console key the older order stands: database `opencode-go`, database `opencode`, then the
/// file's `opencode-go`.
///
/// An OAuth sign-in is never used: the Go usage route refuses it.
enum OpenCodeCredentials {
    struct Credential: Sendable {
        let token: String
    }

    static var authURL: URL {
        FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".local/share/opencode/auth.json")
    }

    /// `database` defaults to the `opencode.db` beside the auth file.
    static func load(from url: URL = authURL, database: URL? = nil) -> Credential? {
        let stored = databaseKeys(at: database ?? url.deletingLastPathComponent().appendingPathComponent("opencode.db"))
        let file = fileEntries(at: url)
        let fileAccount = file["opencode"].flatMap(apiKey(from:))
        let fileGo = file["opencode-go"].flatMap(apiKey(from:))

        let console = ["opencode", "opencode-go"].lazy.compactMap { id in
            stored.first { $0.id == id && isConsoleKey($0.token) }?.token
        }.first ?? [fileAccount, fileGo].compactMap { $0 }.first(where: isConsoleKey)
        if let console { return Credential(token: console) }

        let older = ["opencode-go", "opencode"].lazy.compactMap { id in stored.first { $0.id == id }?.token }.first ?? fileGo
        return older.map(Credential.init(token:))
    }

    /// A console personal key. An `sk-` token is the leftover Go key, whatever store it sits in.
    private static func isConsoleKey(_ token: String) -> Bool { token.hasPrefix("oc_sk_") }

    private static func fileEntries(at url: URL) -> [String: Any] {
        guard let attributes = try? url.resourceValues(forKeys: [.isRegularFileKey, .fileSizeKey]),
              attributes.isRegularFile == true, (attributes.fileSize ?? Int.max) < 1_048_576,
              let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { return [:] }
        return root
    }

    /// Active OpenCode rows, newest first, so a rotated key beats the one it replaced. A row
    /// that omits the active flag counts as active: OpenCode has shipped both.
    private static func databaseKeys(at url: URL) -> [(id: String, token: String)] {
        guard FileManager.default.fileExists(atPath: url.path), let db = ReadOnlySQLite.open(path: url.path) else { return [] }
        defer { sqlite3_close(db) }
        let rows = ReadOnlySQLite.rows(in: db, sql: """
            SELECT integration_id, value FROM credential
            WHERE integration_id IN ('opencode-go', 'opencode') AND COALESCE(active, 1) != 0
            ORDER BY time_updated DESC
            """, columns: 2)
        return rows.compactMap { row in
            guard let value = try? JSONSerialization.jsonObject(with: Data(row[1].utf8), options: .fragmentsAllowed),
                  let token = apiKey(from: value) else { return nil }
            return (row[0], token)
        }
    }

    /// The entry is either the key itself or an object carrying it; both shapes have shipped.
    /// An OAuth entry carries a session, not a key, and yields nothing.
    private static func apiKey(from entry: Any) -> String? {
        if let token = headerSafe(entry) { return token }
        guard let object = entry as? [String: Any], object["type"] as? String != "oauth" else { return nil }
        return ["key", "apiKey", "api_key", "token", "accessToken"].compactMap { headerSafe(object[$0]) }.first
    }

    /// Non-empty, single-line strings only: an empty key is a request that cannot succeed, and a
    /// key with a line break would be a header injection.
    private static func headerSafe(_ value: Any?) -> String? {
        guard let text = (value as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty,
              text.rangeOfCharacter(from: .newlines) == nil, text.rangeOfCharacter(from: .controlCharacters) == nil
        else { return nil }
        return text
    }
}

/// `GET https://opencode.ai/zen/go/v1/usage`, the same figures the OpenCode dashboard shows:
/// `{"usage":{"rolling":{"percent":0,"resetsAt":"…"},"weekly":{…},"monthly":{…}}}`.
/// `percent` is already *used*, and `resetsAt` carries milliseconds.
enum OpenCodeUsageParser {
    static let endpoint = URL(string: "https://opencode.ai/zen/go/v1/usage")!

    private static let descriptors: [(id: String, label: String, minutes: Int)] = [
        ("rolling", String(localized: "5-hour limit", bundle: .language), 300),
        ("weekly", String(localized: "Weekly limit", bundle: .language), 10_080),
        ("monthly", String(localized: "Monthly limit", bundle: .language), 43_200)
    ]

    static func windows(from data: Data) throws -> [UsageWindow] {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let usage = root["usage"] as? [String: Any]
        else { throw OpenCodeProviderError.malformed }
        var windows: [UsageWindow] = []
        for descriptor in descriptors {
            guard let entry = usage[descriptor.id] as? [String: Any] else { continue }
            guard let percent = (entry["percent"] as? NSNumber)?.doubleValue, percent.isFinite, percent >= 0 else {
                throw OpenCodeProviderError.malformed
            }
            windows.append(UsageWindow(
                id: descriptor.id,
                label: descriptor.label,
                usedPercent: min(100, percent),
                resetsAt: (entry["resetsAt"] as? String).flatMap(date(from:)),
                durationMinutes: descriptor.minutes
            ))
        }
        guard !windows.isEmpty else { throw OpenCodeProviderError.noLimits }
        return windows
    }

    /// A 401 whose body is `{"error":{"code":"api_key_expired"}}`: a dead console key. Any other
    /// code, or a body that is not that shape, is the ordinary rejected-key answer.
    static func isExpiredKey(_ data: Data) -> Bool {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let error = root["error"] as? [String: Any] else { return false }
        return error["code"] as? String == "api_key_expired"
    }

    static func date(from stamp: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: stamp) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        return plain.date(from: stamp)
    }
}

enum OpenCodeProviderError: LocalizedError, ProviderHealthDescribing {
    case notSignedIn
    case unauthorized
    case keyExpired
    case noPlan
    case offline(String)
    case server(Int)
    case unexpectedStatus(Int)
    case malformed
    case noLimits

    var errorDescription: String? {
        switch self {
        case .keyExpired: String(localized: "This OpenCode key has expired. Create a new key in the OpenCode console.", bundle: .language)
        case .notSignedIn: String(localized: "No OpenCode Go key found. Connect Go inside OpenCode (`opencode auth login`), then retry.", bundle: .language)
        case .unauthorized: String(localized: "OpenCode rejected the Go key, or this key has no Go plan. Sign in to OpenCode again.", bundle: .language)
        case .noPlan: String(localized: "This OpenCode key has no Go subscription to meter.", bundle: .language)
        case .offline(let detail): String(localized: "OpenCode could not be reached: \(detail)", bundle: .language)
        case .server(let status): String(localized: "OpenCode returned a server error (\(status)).", bundle: .language)
        case .unexpectedStatus(let status): String(localized: "OpenCode returned an unexpected response (\(status)).", bundle: .language)
        case .malformed: String(localized: "OpenCode returned an unsupported usage response.", bundle: .language)
        case .noLimits: String(localized: "OpenCode reported no usage windows.", bundle: .language)
        }
    }

    var providerHealth: ProviderHealth {
        let message = errorDescription ?? String(localized: "OpenCode unavailable", bundle: .language)
        switch self {
        case .notSignedIn, .unauthorized, .keyExpired: return .signedOut(message)
        case .offline, .server: return .stale(message)
        case .noPlan, .unexpectedStatus, .malformed, .noLimits: return .unavailable(message)
        }
    }
}
