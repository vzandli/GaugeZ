// Adapted from Codenotch, Copyright (c) 2026 Vinz, MIT License.
// See ThirdPartyNotices.txt.
import CryptoKit
import Foundation

/// Reads the DeepSeek account balance from `https://api.deepseek.com/user/balance` with a key
/// GaugeZ owns: one the user pastes into Settings or exports as `DEEPSEEK_API_KEY`.
///
/// A balance is money left, not a share of a limit, and the API names no total to measure it
/// against. So the ring measures it against the balance at the last top-up GaugeZ saw on this
/// key: full at a top-up, emptying as the credit is spent, full again at the next top-up. The
/// first reading has no top-up behind it and so starts full, whatever the amount; the amount
/// itself is always on the card.
actor DeepSeekUsageProvider: UsageProviding {
    private let session: URLSession
    private let retryPolicy: ProviderRetryPolicy
    private let loadKey: @Sendable () -> String?
    private let ledger: DeepSeekBalanceLedger

    init(session: URLSession? = nil, retryPolicy: ProviderRetryPolicy? = nil,
         loadKey: @escaping @Sendable () -> String? = { OwnedAPIKey.deepseek.load() },
         ledger: DeepSeekBalanceLedger = DeepSeekBalanceLedger()) {
        let configuration = URLSessionConfiguration.ephemeral
        configuration.timeoutIntervalForRequest = 15
        configuration.waitsForConnectivity = false
        configuration.urlCache = nil
        configuration.httpShouldSetCookies = false
        configuration.httpCookieAcceptPolicy = .never
        self.session = session ?? URLSession(configuration: configuration)
        self.retryPolicy = retryPolicy ?? ProviderRetryPolicy(provider: .deepseek)
        self.loadKey = loadKey
        self.ledger = ledger
    }

    func fetchSnapshot() async throws -> UsageSnapshot {
        try retryPolicy.check()
        // Re-read on every fetch: the key can be replaced or removed in Settings at any time.
        guard let key = loadKey() else { throw DeepSeekProviderError.noKey }

        var request = URLRequest(url: DeepSeekBalanceParser.endpoint)
        request.httpMethod = "GET"
        request.setValue("Bearer \(key)", forHTTPHeaderField: "Authorization")
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("GaugeZ/\(Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? "0.1")", forHTTPHeaderField: "User-Agent")

        let (data, response): (Data, URLResponse)
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError where error.code == .cancelled {
            throw CancellationError()
        } catch {
            throw DeepSeekProviderError.offline(error.localizedDescription)
        }
        guard let http = response as? HTTPURLResponse else { throw DeepSeekProviderError.malformed }
        switch http.statusCode {
        case 200..<300: break
        case 401, 403: throw DeepSeekProviderError.unauthorized
        case 429: throw retryPolicy.throttled(response: http)
        case 500...599: throw DeepSeekProviderError.server(http.statusCode)
        default: throw DeepSeekProviderError.unexpectedStatus(http.statusCode)
        }

        let balance = try DeepSeekBalanceParser.balance(from: data)
        let usedPercent = ledger.usedPercent(for: balance, account: DeepSeekBalanceLedger.fingerprint(of: key))
        retryPolicy.succeeded()
        let window = UsageWindow(
            id: "balance",
            label: String.localizedStringWithFormat(String(localized: "Balance · %@ left", bundle: .language), balance.formatted),
            usedPercent: usedPercent,
            resetsAt: nil,
            durationMinutes: nil
        )
        return UsageSnapshot(
            provider: .deepseek,
            accountID: nil,
            planName: "DeepSeek API",
            windows: [window],
            observedAt: .now,
            source: "DeepSeek API key · balance since the last top-up",
            health: .live
        )
    }
}

/// What is left to spend, in the one currency that matters.
struct DeepSeekBalance: Equatable, Sendable {
    let currency: String
    let total: Double
    /// False when DeepSeek says the account cannot make calls, whatever the figure.
    let isAvailable: Bool

    var formatted: String {
        let symbol: String
        switch currency.uppercased() {
        case "CNY", "RMB": symbol = "¥"
        case "USD": symbol = "$"
        default: symbol = currency + " "
        }
        return symbol + String(format: "%.2f", locale: Locale(identifier: "en_US_POSIX"), total)
    }
}

/// Parses `GET https://api.deepseek.com/user/balance`:
/// `{"is_available":true,"balance_infos":[{"currency":"CNY","total_balance":"110.00",
///   "granted_balance":"10.00","topped_up_balance":"100.00"}]}`.
///
/// Amounts arrive as decimal strings, one entry per currency. An account holding a funded wallet
/// and an empty one lists both, in the server's order, so the largest is the one read.
enum DeepSeekBalanceParser {
    static let endpoint = URL(string: "https://api.deepseek.com/user/balance")!

    static func balance(from data: Data) throws -> DeepSeekBalance {
        guard let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
              let infos = root["balance_infos"] as? [[String: Any]]
        else { throw DeepSeekProviderError.malformed }
        var best: (currency: String, total: Double)?
        for info in infos {
            // A wallet that is present but unreadable is malformed data, never an empty balance.
            guard let currency = info["currency"] as? String, !currency.isEmpty,
                  let total = amount(info["total_balance"]), total.isFinite
            else { throw DeepSeekProviderError.malformed }
            if best == nil || total > best!.total { best = (currency, total) }
        }
        guard let best else { throw DeepSeekProviderError.malformed }
        return DeepSeekBalance(currency: best.currency, total: max(0, best.total),
                               isAvailable: root["is_available"] as? Bool ?? true)
    }

    private static func amount(_ value: Any?) -> Double? {
        if let text = value as? String { return Double(text.trimmingCharacters(in: .whitespaces)) }
        return (value as? NSNumber)?.doubleValue
    }
}

/// Remembers the balance at the last top-up, so a balance can be drawn as a share of something.
///
/// A balance only ever rises at a top-up or a grant, so a rise restarts the measure from the new
/// figure: the ring is full again after any top-up, not only one larger than the last. The mark
/// belongs to one key and one currency: another account's key starts over, rather than being
/// measured against a stranger's top-up. Only a hash of the key is kept.
struct DeepSeekBalanceLedger: @unchecked Sendable {
    static let defaultsKey = "deepseekBalancePeak"
    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) { self.defaults = defaults }

    static func fingerprint(of key: String) -> String {
        SHA256.hash(data: Data(key.utf8)).prefix(8).map { String(format: "%02x", $0) }.joined()
    }

    func usedPercent(for balance: DeepSeekBalance, account: String) -> Double {
        let stored = defaults.dictionary(forKey: Self.defaultsKey)
        let sameWallet = stored?["account"] as? String == account && stored?["currency"] as? String == balance.currency
        let last = sameWallet ? (stored?["last"] as? NSNumber)?.doubleValue : nil
        var peak = sameWallet ? (stored?["peak"] as? NSNumber)?.doubleValue ?? 0 : 0
        // Half a cent of slack: the same balance must not read as a top-up of itself.
        if last == nil || balance.total > last! + 0.005 || balance.total > peak { peak = balance.total }
        if last != balance.total || !sameWallet {
            defaults.set(["account": account, "currency": balance.currency, "peak": peak, "last": balance.total],
                         forKey: Self.defaultsKey)
        }
        // Nothing to spend is a full ring, whatever was there before.
        guard balance.isAvailable, balance.total > 0, peak > 0 else { return 100 }
        return min(100, max(0, (peak - balance.total) / peak * 100))
    }
}

enum DeepSeekProviderError: LocalizedError, ProviderHealthDescribing {
    case noKey
    case unauthorized
    case offline(String)
    case server(Int)
    case unexpectedStatus(Int)
    case malformed

    var errorDescription: String? {
        switch self {
        case .noKey: String(localized: "No DeepSeek API key. Add one in Settings, or export DEEPSEEK_API_KEY.", bundle: .language)
        case .unauthorized: String(localized: "DeepSeek rejected the API key. Add a new one in Settings.", bundle: .language)
        case .offline(let detail): String(localized: "DeepSeek could not be reached: \(detail)", bundle: .language)
        case .server(let status): String(localized: "DeepSeek returned a server error (\(status)).", bundle: .language)
        case .unexpectedStatus(let status): String(localized: "DeepSeek returned an unexpected response (\(status)).", bundle: .language)
        case .malformed: String(localized: "DeepSeek returned an unsupported usage response.", bundle: .language)
        }
    }

    var providerHealth: ProviderHealth {
        let message = errorDescription ?? String(localized: "DeepSeek unavailable", bundle: .language)
        switch self {
        case .noKey, .unauthorized: return .signedOut(message)
        case .offline, .server: return .stale(message)
        case .unexpectedStatus, .malformed: return .unavailable(message)
        }
    }
}
