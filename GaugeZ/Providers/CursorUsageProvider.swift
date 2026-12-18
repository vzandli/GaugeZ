import Foundation
import SQLite3

/// Reads Cursor plan usage through the dashboard endpoints Cursor's own usage page calls.
///
/// The session comes from the signed-in Cursor app: its access token lives in Cursor's local
/// state database next to the cached account email. GaugeZ keeps the token in memory for one
/// request and never persists or logs it. Cursor's dashboard endpoints are not a documented
/// contract, so the parser is strict and any shape change surfaces as "unavailable" rather
/// than as a guessed number.
actor CursorUsageProvider: UsageProviding {
    static let applicationBundlePath = "/Applications/Cursor.app"
    private static let summaryURL = URL(string: "https://cursor.com/api/usage-summary")!
    private static let legacyUsageURL = URL(string: "https://cursor.com/api/usage")!

    private let session: URLSession
    private let retryPolicy = ProviderRetryPolicy(provider: .cursor)

    init() {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.waitsForConnectivity = false
        configuration.urlCache = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        session = URLSession(configuration: configuration)
    }

    nonisolated func forgetCredentials() {
        CursorLocalSession.agentCache.forget()
        CursorSafeStorage.forget()
    }

    func fetchSnapshot() async throws -> UsageSnapshot {
        try retryPolicy.check()
        let snapshot = try await fetchUsage()
        retryPolicy.succeeded()
        return snapshot
    }

    private func fetchUsage() async throws -> UsageSnapshot {
        let primary = try CursorLocalSession.load()
        do {
            return try await fetchUsage(with: primary)
        } catch let error as CursorProviderError where error == .unauthorized || error == .sessionExpired {
            // The editor's token can be refused or stale while the cursor-agent login beside it
            // is good; that login is the second chance before asking for a sign-in.
            guard let agent = try? CursorLocalSession.loadAgentLogin(), agent.accessToken != primary.accessToken
            else { throw error }
            return try await fetchUsage(with: agent)
        }
    }

    private func fetchUsage(with cursorSession: CursorLocalSession) async throws -> UsageSnapshot {
        if let expiresAt = cursorSession.expiresAt, expiresAt < .now {
            throw CursorProviderError.sessionExpired
        }

        let source = "Cursor \(cursorSession.appVersion ?? "") session".replacingOccurrences(of: "  ", with: " ")
        let summaryData = try await request(Self.summaryURL, session: cursorSession)
        do {
            return try CursorUsageParser.snapshot(
                fromSummary: summaryData,
                account: cursorSession.email,
                membership: cursorSession.membershipType,
                source: source
            )
        } catch CursorProviderError.unsupportedSummary {
            // Older accounts may still be served by the request-count endpoint.
            var components = URLComponents(url: Self.legacyUsageURL, resolvingAgainstBaseURL: false)!
            components.queryItems = [URLQueryItem(name: "user", value: cursorSession.userID)]
            let legacyData = try await request(components.url!, session: cursorSession)
            return try CursorUsageParser.snapshot(
                fromLegacyUsage: legacyData,
                account: cursorSession.email,
                membership: cursorSession.membershipType,
                source: source
            )
        }
    }

    private func request(_ url: URL, session cursorSession: CursorLocalSession) async throws -> Data {
        var request = URLRequest(url: url)
        request.httpMethod = "GET"
        request.setValue("WorkosCursorSessionToken=\(cursorSession.cookieValue)", forHTTPHeaderField: "Cookie")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("https://cursor.com", forHTTPHeaderField: "Origin")
        request.setValue("GaugeZ/\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1")", forHTTPHeaderField: "User-Agent")

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw CursorProviderError.offline(error.localizedDescription)
        }

        guard let http = response as? HTTPURLResponse else { throw CursorProviderError.malformedResponse }
        switch http.statusCode {
        case 200: return data
        case 401, 403: throw CursorProviderError.unauthorized
        case 429: throw retryPolicy.throttled(response: http)
        case 500...599: throw CursorProviderError.server(http.statusCode)
        default: throw CursorProviderError.unexpectedStatus(http.statusCode)
        }
    }
}

// MARK: - Local session

struct CursorLocalSession {
    let accessToken: String
    let userID: String
    let email: String?
    let membershipType: String?
    let expiresAt: Date?
    let appVersion: String?

    /// Cursor's dashboard expects `<user id>::<access token>` in its session cookie.
    var cookieValue: String { "\(userID)%3A%3A\(accessToken)" }

    static var stateDatabaseURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Cursor/User/globalStorage/state.vscdb")
    }

    static let agentCache = ProviderSecretCache()
    static let agentConfigURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".cursor/cli-config.json")

    /// Newer `cursor-agent` builds keep their session here instead of the Keychain.
    static let grokAuthURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(".grok/auth.json")

    private static func agentKeychainToken() throws -> String {
        let data = try agentCache.read(service: "cursor-access-token", account: "cursor-user", provider: "Cursor CLI")
        guard let token = String(data: data, encoding: .utf8) else { throw CursorProviderError.malformedSession }
        return token
    }

    static func load() throws -> CursorLocalSession {
        try load(editorStore: stateDatabaseURL, agentConfig: agentConfigURL, grokAuth: grokAuthURL,
                 sealPassword: CursorSafeStorage.keychainPassword, agentToken: agentKeychainToken)
    }

    /// The `cursor-agent` login alone, for retrying after the editor's session is refused.
    static func loadAgentLogin() throws -> CursorLocalSession {
        try loadAgent(config: agentConfigURL, grokAuth: grokAuthURL, token: agentKeychainToken)
    }

    /// Editor first, then the `cursor-agent` login. Any editor failure falls through: a sealed
    /// token GaugeZ may not open, or one in a format the dashboard refuses, must not hide a good
    /// login next to it. If both fail, a signed-out editor defers to the agent's answer, and
    /// anything else the editor said (a Keychain refusal, say) is the more useful one.
    static func load(editorStore: URL, agentConfig: URL, grokAuth: URL? = nil,
                     sealPassword: () throws -> Data = { throw SecretError.missing("Cursor") },
                     agentToken: () throws -> String) throws -> CursorLocalSession {
        do { return try loadEditor(from: editorStore, sealPassword: sealPassword) }
        catch let editorError {
            do { return try loadAgent(config: agentConfig, grokAuth: grokAuth, token: agentToken) }
            catch let agentError {
                switch editorError {
                case CursorProviderError.notSignedIn, CursorProviderError.stateUnreadable: throw agentError
                default: throw editorError
                }
            }
        }
    }

    /// Keychain first, then Grok's auth file. The file is tried after any Keychain failure, since
    /// a build that moved to the file can leave an expired item behind.
    static func loadAgent(config: URL, grokAuth: URL?, now: Date = .now, token: () throws -> String) throws -> CursorLocalSession {
        do { return try loadAgent(token: token(), config: config, now: now) }
        catch let first {
            guard let grokAuth else { throw first }
            do { return try loadGrokAuth(from: grokAuth, now: now) }
            catch let second {
                switch first {
                case SecretError.missing, CursorProviderError.notSignedIn: throw second
                default: throw first
                }
            }
        }
    }

    /// The `cursor::session` entry of `~/.grok/auth.json`: `key` is the same JWT the Keychain item
    /// holds and `user_id` the id the cookie wants. The refresh token is never read.
    static func loadGrokAuth(from url: URL, now: Date = .now) throws -> CursorLocalSession {
        guard let data = try? Data(contentsOf: url),
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let entry = root["cursor::session"] as? [String: Any],
              let token = (entry["key"] as? String)?.trimmingCharacters(in: .whitespacesAndNewlines), !token.isEmpty
        else { throw CursorProviderError.notSignedIn }
        let claims = try claims(fromJWT: token)
        let expiry = (claims["exp"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
        if let expiry, expiry <= now { throw CursorProviderError.sessionExpired }
        func nonempty(_ value: Any?) -> String? { (value as? String).flatMap { $0.isEmpty ? nil : $0 } }
        guard let id = nonempty(entry["user_id"]) ?? nonempty(claims["sub"]) else { throw CursorProviderError.malformedSession }
        return CursorLocalSession(accessToken: token, userID: id, email: nonempty(entry["email"]),
                                  membershipType: nil, expiresAt: expiry, appVersion: "CLI")
    }

    static func loadAgent(token: String, config: URL, now: Date = .now) throws -> CursorLocalSession {
        let token = token.trimmingCharacters(in: .whitespacesAndNewlines)
        let claims = try claims(fromJWT: token)
        let expiry = (claims["exp"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
        if let expiry, expiry <= now { throw CursorProviderError.sessionExpired }
        let data = try? Data(contentsOf: config)
        let root = data.flatMap { try? JSONSerialization.jsonObject(with: $0) as? [String: Any] }
        let info = root?["authInfo"] as? [String: Any] ?? [:]
        func nonempty(_ value: Any?) -> String? {
            guard let value = value as? String, !value.isEmpty else { return nil }
            return value
        }
        guard let id = nonempty(info["authId"]) ?? nonempty(info["userId"])
            ?? (info["userId"] as? NSNumber)?.stringValue ?? nonempty(claims["sub"])
        else { throw CursorProviderError.malformedSession }
        return CursorLocalSession(accessToken: token, userID: id, email: info["email"] as? String,
                                  membershipType: nil, expiresAt: expiry, appVersion: "CLI")
    }

    static func loadEditor(from stateDatabaseURL: URL,
                           sealPassword: () throws -> Data = { throw SecretError.missing("Cursor") }) throws -> CursorLocalSession {
        guard FileManager.default.fileExists(atPath: stateDatabaseURL.path) else {
            throw CursorProviderError.notSignedIn
        }

        let store = try CursorStateStore(path: stateDatabaseURL.path)
        defer { store.close() }

        guard let stored = store.value(forKey: "cursorAuth/accessToken"), !stored.isEmpty else {
            throw CursorProviderError.notSignedIn
        }
        let token = try CursorSafeStorage.accessToken(from: stored, password: sealPassword)
        let claims = try Self.claims(fromJWT: token)
        guard let subject = claims["sub"] as? String,
              !subject.isEmpty
        else { throw CursorProviderError.malformedSession }

        let expiresAt = (claims["exp"] as? NSNumber).map { Date(timeIntervalSince1970: $0.doubleValue) }
        // The cookie's left half is the WorkOS id the editor caches as `stripeMembershipAuthId`.
        // Recent Auth0 and enterprise builds omit it while signed in; the JWT subject is the same
        // value, so it is the fallback rather than a sign-in prompt.
        return CursorLocalSession(
            accessToken: token,
            userID: store.value(forKey: "cursorAuth/stripeMembershipAuthId").flatMap { $0.isEmpty ? nil : $0 } ?? subject,
            email: store.value(forKey: "cursorAuth/cachedEmail"),
            membershipType: store.value(forKey: "cursorAuth/stripeMembershipType"),
            expiresAt: expiresAt,
            appVersion: Self.installedVersion()
        )
    }

    static func claims(fromJWT token: String) throws -> [String: Any] {
        let parts = token.split(separator: ".")
        guard parts.count >= 2 else { throw CursorProviderError.malformedSession }
        var payload = String(parts[1])
            .replacingOccurrences(of: "-", with: "+")
            .replacingOccurrences(of: "_", with: "/")
        while payload.count % 4 != 0 { payload.append("=") }
        guard let data = Data(base64Encoded: payload),
              let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any]
        else { throw CursorProviderError.malformedSession }
        return object
    }

    private static func installedVersion() -> String? {
        let plist = URL(fileURLWithPath: CursorUsageProvider.applicationBundlePath)
            .appendingPathComponent("Contents/Info.plist")
        guard let data = try? Data(contentsOf: plist),
              let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String: Any]
        else { return nil }
        return info["CFBundleShortVersionString"] as? String
    }
}

/// Minimal read-only reader for the VS Code style key/value table Cursor keeps its auth state in.
/// Opened through `ReadOnlySQLite`: the store runs in WAL mode, and a plain read-only open fails
/// once Cursor has quit and checkpointed, which used to read as "state unreadable".
private final class CursorStateStore {
    private var handle: OpaquePointer?

    init(path: String) throws {
        guard let db = ReadOnlySQLite.open(path: path) else {
            throw CursorProviderError.stateUnreadable
        }
        handle = db
    }

    func value(forKey key: String) -> String? {
        guard let handle else { return nil }
        var statement: OpaquePointer?
        guard sqlite3_prepare_v2(handle, "SELECT value FROM ItemTable WHERE key = ? LIMIT 1", -1, &statement, nil) == SQLITE_OK else {
            return nil
        }
        defer { sqlite3_finalize(statement) }
        let transient = unsafeBitCast(-1, to: sqlite3_destructor_type.self)
        sqlite3_bind_text(statement, 1, key, -1, transient)
        guard sqlite3_step(statement) == SQLITE_ROW, let text = sqlite3_column_text(statement, 0) else {
            return nil
        }
        return String(cString: text)
    }

    func close() {
        if let handle {
            sqlite3_close(handle)
        }
        handle = nil
    }
}

// MARK: - Parsing

enum CursorUsageParser {
    /// `GET /api/usage-summary`: plan allowance for the current billing cycle plus on-demand spend.
    static func snapshot(fromSummary data: Data, account: String?, membership: String?, source: String) throws -> UsageSnapshot {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            throw CursorProviderError.malformedResponse
        }
        guard let individual = object["individualUsage"] as? [String: Any] else { throw CursorProviderError.unsupportedSummary }
        let plan = individual["plan"] as? [String: Any] ?? [:]
        guard !plan.isEmpty || individual["overall"] != nil || object["teamUsage"] != nil else { throw CursorProviderError.unsupportedSummary }

        let cycleEnd = (object["billingCycleEnd"] as? String).flatMap(parseDate)
        let membershipType = object["membershipType"] as? String ?? membership
        var windows: [UsageWindow] = []

        if !plan.isEmpty, (plan["enabled"] as? Bool) != false {
            let unlimited = (object["isUnlimited"] as? Bool) ?? false
            if let percent = (plan["totalPercentUsed"] as? NSNumber)?.doubleValue {
                windows.append(try window(id: "cursor-plan", label: String(localized: "Plan usage", bundle: .language), usedPercent: percent, resetsAt: cycleEnd))
            } else if let used = (plan["used"] as? NSNumber)?.doubleValue,
                      let limit = (plan["limit"] as? NSNumber)?.doubleValue, limit > 0 {
                windows.append(try window(id: "cursor-plan", label: String(localized: "Plan usage", bundle: .language), usedPercent: used / limit * 100, resetsAt: cycleEnd))
            } else if !unlimited {
                throw CursorProviderError.malformedResponse
            }
        }

        if let onDemand = individual["onDemand"] as? [String: Any],
           (onDemand["enabled"] as? Bool) == true,
           let used = (onDemand["used"] as? NSNumber)?.doubleValue,
           let limit = (onDemand["limit"] as? NSNumber)?.doubleValue, limit > 0 {
            windows.append(try window(id: "cursor-on-demand", label: String(localized: "On-demand spend", bundle: .language), usedPercent: used / limit * 100, resetsAt: cycleEnd))
        }

        let team = object["teamUsage"] as? [String: Any] ?? [:]
        for (bucket, id, label) in [(individual["overall"], "cursor-overall", "Included usage"),
                                    (team["onDemand"], "cursor-team-on-demand", "Team on-demand spend")] {
            guard let bucket = bucket as? [String: Any], bucket["enabled"] as? Bool == true,
                  let used = (bucket["used"] as? NSNumber)?.doubleValue,
                  let limit = (bucket["limit"] as? NSNumber)?.doubleValue, limit.isFinite, limit > 0 else { continue }
            windows.append(try window(id: id, label: label, usedPercent: used / limit * 100, resetsAt: cycleEnd))
        }
        guard !windows.isEmpty else { throw CursorProviderError.unlimited }
        return UsageSnapshot(
            provider: .cursor,
            accountID: account,
            planName: membershipType.map { "Cursor \($0.capitalized)" },
            windows: windows,
            observedAt: .now,
            source: source,
            health: .live
        )
    }

    /// `GET /api/usage?user=`: the older request-count contract.
    static func snapshot(fromLegacyUsage data: Data, account: String?, membership: String?, source: String) throws -> UsageSnapshot {
        guard let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let premium = object["gpt-4"] as? [String: Any],
              let used = (premium["numRequests"] as? NSNumber)?.doubleValue
        else { throw CursorProviderError.malformedResponse }
        guard let limit = (premium["maxRequestUsage"] as? NSNumber)?.doubleValue, limit > 0 else {
            throw CursorProviderError.unlimited
        }

        var resetsAt: Date?
        if let start = (object["startOfMonth"] as? String).flatMap(parseDate) {
            resetsAt = Calendar.current.date(byAdding: .month, value: 1, to: start)
        }
        let window = try window(id: "cursor-premium-requests", label: String(localized: "Premium requests", bundle: .language), usedPercent: used / limit * 100, resetsAt: resetsAt)
        return UsageSnapshot(
            provider: .cursor,
            accountID: account,
            planName: membership.map { "Cursor \($0.capitalized)" },
            windows: [window],
            observedAt: .now,
            source: source,
            health: .live
        )
    }

    private static func window(id: String, label: String, usedPercent: Double, resetsAt: Date?) throws -> UsageWindow {
        guard usedPercent.isFinite, usedPercent >= 0 else { throw CursorProviderError.malformedResponse }
        return UsageWindow(
            id: id,
            label: label,
            usedPercent: min(100, usedPercent),
            resetsAt: resetsAt,
            durationMinutes: nil
        )
    }

    private static func parseDate(_ value: String) -> Date? {
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: value) { return date }
        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        if let date = plain.date(from: value) { return date }
        if let millis = Double(value), millis > 1_000_000_000_000 {
            return Date(timeIntervalSince1970: millis / 1000)
        }
        return nil
    }
}

enum CursorProviderError: LocalizedError, ProviderHealthDescribing, Equatable {
    case notInstalled
    case notSignedIn
    case stateUnreadable
    case malformedSession
    case sessionExpired
    case unauthorized
    case rateLimited
    case offline(String)
    case server(Int)
    case unexpectedStatus(Int)
    case malformedResponse
    case unsupportedSummary
    case unlimited

    var errorDescription: String? {
        switch self {
        case .notInstalled: String(localized: "Cursor is not installed.", bundle: .language)
        case .notSignedIn: String(localized: "Cursor is not signed in. Run cursor-agent login or sign in inside Cursor, then refresh.", bundle: .language)
        case .stateUnreadable: String(localized: "Cursor's local state could not be read.", bundle: .language)
        case .malformedSession: String(localized: "Cursor's sign-in has an unsupported format.", bundle: .language)
        case .sessionExpired: String(localized: "Cursor's sign-in has expired. Open Cursor or run cursor-agent login, then retry.", bundle: .language)
        case .unauthorized: String(localized: "Cursor rejected the local sign-in. Sign in inside Cursor again.", bundle: .language)
        case .rateLimited: String(localized: "Cursor asked GaugeZ to slow down.", bundle: .language)
        case .offline(let detail): String(localized: "Cursor could not be reached: \(detail)", bundle: .language)
        case .server(let status): String(localized: "Cursor returned a server error (\(status)).", bundle: .language)
        case .unexpectedStatus(let status): String(localized: "Cursor returned an unexpected response (\(status)).", bundle: .language)
        case .malformedResponse: String(localized: "Cursor returned an unsupported usage response. Open the Cursor dashboard instead.", bundle: .language)
        case .unsupportedSummary: String(localized: "Cursor's usage summary changed shape.", bundle: .language)
        case .unlimited: String(localized: "Cursor reports no usage limit for this plan.", bundle: .language)
        }
    }

    var providerHealth: ProviderHealth {
        let message = errorDescription ?? String(localized: "Unknown Cursor error", bundle: .language)
        switch self {
        case .notSignedIn, .sessionExpired, .unauthorized: return .signedOut(message)
        case .rateLimited, .offline, .server: return .stale(message)
        default: return .unavailable(message)
        }
    }
}
