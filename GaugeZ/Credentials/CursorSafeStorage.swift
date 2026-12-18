// Adapted from Codenotch, Copyright (c) 2026 Vinz, MIT License.
// See ThirdPartyNotices.txt.
import Foundation

/// Recent Cursor builds seal `cursorAuth/accessToken` as `cursor-safe-storage:v1:<base64>`.
///
/// The envelope is Chromium's OSCrypt, the same one Claude Desktop uses: a password held in the
/// Keychain under `Cursor Safe Storage`, stretched into an AES key. Older builds wrote the JWT in
/// the clear, and those pass through unchanged.
enum CursorSafeStorage {
    static let sealedPrefix = "cursor-safe-storage:v1:"
    private static let sealedAny = "cursor-safe-storage:"

    /// The Keychain items Cursor has kept the password under.
    private static let keychainEntries: [(service: String, account: String)] = [
        ("Cursor Safe Storage", "Cursor Key"),
        ("Cursor Safe Storage", "Cursor")
    ]
    /// One cache per entry: each remembers its own item's answer until that item changes, so a
    /// refresh never asks the Keychain for the secret twice.
    private static let caches = keychainEntries.map { _ in ProviderSecretCache() }

    static func isSealed(_ stored: String) -> Bool {
        stored.trimmingCharacters(in: .whitespacesAndNewlines).hasPrefix(sealedAny)
    }

    /// The token the usage API expects. The password is only asked for when the value is sealed.
    static func accessToken(from stored: String, password: () throws -> Data) throws -> String {
        let trimmed = stored.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed.hasPrefix(sealedAny) else { return trimmed }
        // A later envelope version is not ours to guess at; posting ciphertext as a cookie is
        // what read as "not signed in" while the editor was.
        guard trimmed.hasPrefix(sealedPrefix),
              let sealed = Data(base64Encoded: String(trimmed.dropFirst(sealedPrefix.count)))
        else { throw CursorProviderError.malformedSession }
        // A Keychain refusal goes through as itself, so the card's Refresh can ask for access.
        let key = try password()
        guard let opened = try? ClaudeDesktopCredentialReader.decrypt(encryptedData: sealed, password: key),
              let token = String(data: opened, encoding: .utf8)?.trimmingCharacters(in: .whitespacesAndNewlines),
              !token.isEmpty
        else { throw CursorProviderError.malformedSession }
        return token
    }

    static func keychainPassword() throws -> Data {
        var refusal: Error?
        for (entry, cache) in zip(keychainEntries, caches) {
            // Cursor wrote this item itself, so there is no `security` rescue: a background
            // refresh is refused quietly, and Refresh on the card asks once.
            do { return try cache.read(service: entry.service, account: entry.account, provider: "Cursor", allowRescue: false) }
            catch SecretError.missing { continue }
            catch { refusal = refusal ?? error }
        }
        throw refusal ?? SecretError.missing("Cursor")
    }

    static func forget() { caches.forEach { $0.forget() } }
}
