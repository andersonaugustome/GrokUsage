import Foundation

/// Shared credential mirror for the sandboxed widget (no Keychain prompts).
/// The menu bar app refreshes this from `~/.grok/auth.json` after a successful read.
enum CredentialCache {
    private static let fileName = "grok-credential.json"

    struct Payload: Codable, Sendable, Equatable {
        var token: String
        var userID: String?
        var email: String?
        var expiresAt: Date?
        var savedAt: Date
    }

    static func save(_ credential: GrokCLIAuth.Credential) {
        guard let url = fileURL else { return }
        let payload = Payload(
            token: credential.token,
            userID: credential.userID,
            email: credential.email,
            expiresAt: credential.expiresAt,
            savedAt: .now
        )
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(payload) else { return }
        try? FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(),
            withIntermediateDirectories: true
        )
        try? data.write(to: url, options: [.atomic])
    }

    static func load() -> GrokCLIAuth.Credential? {
        guard
            let url = fileURL,
            let data = try? Data(contentsOf: url)
        else {
            return nil
        }
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let payload = try? decoder.decode(Payload.self, from: data), !payload.token.isEmpty else {
            return nil
        }
        return GrokCLIAuth.Credential(
            token: payload.token,
            userID: payload.userID,
            email: payload.email,
            expiresAt: payload.expiresAt,
            source: "App Group credential cache"
        )
    }

    static func clear() {
        guard let url = fileURL else { return }
        try? FileManager.default.removeItem(at: url)
    }

    private static var fileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: AppGroup.identifier)?
            .appendingPathComponent(fileName, isDirectory: false)
    }
}
