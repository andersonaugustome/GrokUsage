import Darwin
import Foundation

/// Fetches weekly SuperGrok usage from the Grok CLI billing proxy.
/// Auth comes from `~/.grok/auth.json` after `grok login`, or a bearer token in Settings.
struct LiveUsageProvider: UsageProvider {
    static let defaultEndpoint = URL(string: "https://cli-chat-proxy.grok.com/v1/billing?format=credits")!

    var session: URLSession = .shared

    func fetchUsage() async throws -> WeeklyUsage {
        guard let credential = GrokCLIAuth.loadCredential() else {
            throw UsageProviderError.notConfigured
        }
        if let expiresAt = credential.expiresAt, expiresAt < .now {
            throw UsageProviderError.sessionExpired
        }

        var request = URLRequest(url: Self.defaultEndpoint)
        request.timeoutInterval = 20
        request.setValue("application/json", forHTTPHeaderField: "Accept")
        request.setValue("Bearer \(credential.token)", forHTTPHeaderField: "Authorization")
        request.setValue("xai-grok-cli", forHTTPHeaderField: "X-XAI-Token-Auth")
        request.setValue("1.0.0", forHTTPHeaderField: "x-grok-client-version")
        request.setValue("interactive", forHTTPHeaderField: "x-grok-client-mode")
        request.setValue("GrokUsage/1.0 (macOS)", forHTTPHeaderField: "User-Agent")
        if let userID = credential.userID, !userID.isEmpty {
            request.setValue(userID, forHTTPHeaderField: "x-userid")
        }

        let data: Data
        let response: URLResponse
        do {
            (data, response) = try await session.data(for: request)
        } catch let error as URLError {
            throw UsageProviderError.transport(error)
        } catch {
            throw UsageProviderError.invalidResponse
        }

        guard let http = response as? HTTPURLResponse else {
            throw UsageProviderError.invalidResponse
        }
        if http.statusCode == 401 || http.statusCode == 403 {
            throw UsageProviderError.sessionExpired
        }
        guard (200..<300).contains(http.statusCode) else {
            throw UsageProviderError.httpStatus(http.statusCode)
        }

        return try UsageDecoder.decodeGrokBilling(data)
    }
}

/// Credential used by `LiveUsageProvider`.
enum GrokCLIAuth {
    struct Credential: Sendable, Equatable {
        var token: String
        var userID: String?
        var email: String?
        var expiresAt: Date?
        var source: String
    }

    /// Sandboxed `homeDirectoryForCurrentUser` points at the container. The
    /// temporary `.grok/` exception is relative to the real user home from passwd.
    static var authFileURL: URL {
        realHomeDirectory
            .appendingPathComponent(".grok", isDirectory: true)
            .appendingPathComponent("auth.json", isDirectory: false)
    }

    static var realHomeDirectory: URL {
        if let pw = getpwuid(getuid()), let dir = pw.pointee.pw_dir {
            return URL(fileURLWithPath: String(cString: dir), isDirectory: true)
        }
        // Fallbacks for odd environments.
        if let home = ProcessInfo.processInfo.environment["HOME"], !home.hasSuffix("/Library/Containers/") {
            return URL(fileURLWithPath: home, isDirectory: true)
        }
        return FileManager.default.homeDirectoryForCurrentUser
    }

    static func loadCredential() -> Credential? {
        // 1) ~/.grok/auth.json (menu bar app, unsandboxed)
        if let cli = loadCLICredential() {
            CredentialCache.save(cli)
            return cli
        }
        // 2) App Group cache (widget + sandbox fallback)
        if let cached = CredentialCache.load() {
            return cached
        }
        // 3) Optional Keychain override from Settings → Save Token
        if let pasted = SessionStore.loadBearer() {
            return Credential(
                token: pasted,
                userID: nil,
                email: nil,
                expiresAt: nil,
                source: "Bearer token in Settings"
            )
        }
        return nil
    }

    static func loadCLICredential() -> Credential? {
        let candidates = authFileCandidates()
        for url in candidates {
            guard
                let data = try? Data(contentsOf: url),
                let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                let credential = credential(from: root, sourcePath: url.path)
            else {
                continue
            }
            return credential
        }
        return nil
    }

    static func statusLine() -> String {
        if let credential = loadCLICredential() ?? CredentialCache.load() {
            let who = credential.email ?? "signed in"
            if let expiresAt = credential.expiresAt, expiresAt < .now {
                return "Grok CLI login expired for \(who). Run grok login in Terminal."
            }
            return "Grok CLI: \(who)"
        }
        if SessionStore.loadBearer() != nil {
            return "Using the bearer token from Settings."
        }
        let path = authFileURL.path
        if FileManager.default.isReadableFile(atPath: path) {
            return "Found \(path), but no valid xAI login inside."
        }
        return "No Grok CLI login at \(path). Run grok login in Terminal, then Refresh Now."
    }

    private static func authFileCandidates() -> [URL] {
        var urls: [URL] = [authFileURL]
        let containerHome = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".grok/auth.json")
        if containerHome.path != authFileURL.path {
            urls.append(containerHome)
        }
        return urls
    }

    private static func credential(from root: [String: Any], sourcePath: String) -> Credential? {
        var best: (key: String, value: [String: Any])?
        for (key, value) in root {
            guard let value = value as? [String: Any] else { continue }
            let issuer = (value["oidc_issuer"] as? String)?.lowercased() ?? ""
            let isXAI = key.lowercased().hasPrefix("https://auth.x.ai")
                || issuer.contains("auth.x.ai")
                || issuer.contains("accounts.x.ai")
            guard isXAI, let token = value["key"] as? String, !token.isEmpty else { continue }
            if best == nil || key > best!.key {
                best = (key, value)
            }
        }
        guard let best, let token = best.value["key"] as? String, !token.isEmpty else {
            return nil
        }
        return Credential(
            token: token,
            userID: best.value["user_id"] as? String,
            email: best.value["email"] as? String,
            expiresAt: parseDate(best.value["expires_at"] as? String),
            source: "Grok CLI (\(sourcePath))"
        )
    }

    private static func parseDate(_ raw: String?) -> Date? {
        guard let raw else { return nil }
        if let date = try? Date(raw, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) {
            return date
        }
        return try? Date(raw, strategy: Date.ISO8601FormatStyle())
    }
}
