import Foundation
import Security

/// Optional bearer override + legacy cookie jar in the Keychain.
/// The primary live auth path is `~/.grok/auth.json` (see `GrokCLIAuth`) — avoid Keychain
/// writes on every refresh so macOS does not re-prompt for the login keychain password.
enum SessionStore {
    private static let service = "com.grokusage.session"
    private static let cookieAccount = "cookies"
    private static let bearerAccount = "bearer"

    struct StoredCookie: Codable, Sendable {
        var name: String
        var value: String
        var domain: String
        var path: String
        var expires: Date?
        var isSecure: Bool
    }

    static var hasSessionCookies: Bool {
        !loadCookies().isEmpty
    }

    /// `false` when the app is ad-hoc signed and the widget cannot share the Keychain group.
    static var canShareWithWidgets: Bool {
        accessGroup != nil
    }

    @discardableResult
    static func save(cookies: [HTTPCookie]) -> Bool {
        let stored = cookies.map { cookie in
            StoredCookie(
                name: cookie.name,
                value: cookie.value,
                domain: cookie.domain,
                path: cookie.path,
                expires: cookie.expiresDate,
                isSecure: cookie.isSecure
            )
        }
        guard let data = try? JSONEncoder().encode(stored) else { return false }
        return write(data, account: cookieAccount)
    }

    static func loadCookies() -> [HTTPCookie] {
        guard
            let data = read(account: cookieAccount),
            let stored = try? JSONDecoder().decode([StoredCookie].self, from: data)
        else {
            return []
        }
        return stored.compactMap(makeCookie)
    }

    static func cookieHeader(for host: String) -> String? {
        let matching = loadCookies().filter { cookieMatches($0, host: host) }
        guard !matching.isEmpty else { return nil }
        let header = HTTPCookie.requestHeaderFields(with: matching)["Cookie"]
        guard let header, !header.isEmpty else { return nil }
        return header
    }

    @discardableResult
    static func saveBearer(_ token: String) -> Bool {
        let trimmed = token.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            return deleteIfPresent(account: bearerAccount)
        }
        // Skip no-op writes — SecItemUpdate/Add otherwise re-prompts on every refresh/keystroke.
        if loadBearer() == trimmed {
            return true
        }
        guard let data = trimmed.data(using: .utf8) else { return false }
        return write(data, account: bearerAccount)
    }

    static func loadBearer() -> String? {
        guard let data = read(account: bearerAccount) else { return nil }
        let token = String(data: data, encoding: .utf8)?
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard let token, !token.isEmpty else { return nil }
        return token
    }

    static func clear() {
        _ = deleteIfPresent(account: cookieAccount)
        _ = deleteIfPresent(account: bearerAccount)
    }

    private static func makeCookie(_ item: StoredCookie) -> HTTPCookie? {
        var properties: [HTTPCookiePropertyKey: Any] = [
            .name: item.name,
            .value: item.value,
            .domain: item.domain,
            .path: item.path.isEmpty ? "/" : item.path
        ]
        if let expires = item.expires {
            properties[.expires] = expires
        }
        if item.isSecure {
            properties[.secure] = "TRUE"
        }
        return HTTPCookie(properties: properties)
    }

    private static func cookieMatches(_ cookie: HTTPCookie, host: String) -> Bool {
        let host = host.lowercased()
        var domain = cookie.domain.lowercased()
        if domain.hasPrefix(".") {
            domain.removeFirst()
        }
        return host == domain || host.hasSuffix("." + domain)
    }

    private static func baseQuery(account: String, includeAccessGroup: Bool) -> [String: Any] {
        var query: [String: Any] = [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
        if includeAccessGroup, let accessGroup {
            query[kSecAttrAccessGroup as String] = accessGroup
        }
        return query
    }

    /// One lookup path at a time. Trying access-group then non-group doubles Keychain prompts.
    private static func write(_ data: Data, account: String) -> Bool {
        let useGroup = accessGroup != nil
        if update(data, account: account, includeAccessGroup: useGroup) {
            return true
        }
        if useGroup, update(data, account: account, includeAccessGroup: false) {
            return true
        }
        return add(data, account: account, includeAccessGroup: useGroup)
            || (useGroup && add(data, account: account, includeAccessGroup: false))
    }

    private static func update(_ data: Data, account: String, includeAccessGroup: Bool) -> Bool {
        let query = baseQuery(account: account, includeAccessGroup: includeAccessGroup)
        let attributes: [String: Any] = [kSecValueData as String: data]
        let status = SecItemUpdate(query as CFDictionary, attributes as CFDictionary)
        return status == errSecSuccess
    }

    private static func add(_ data: Data, account: String, includeAccessGroup: Bool) -> Bool {
        var query = baseQuery(account: account, includeAccessGroup: includeAccessGroup)
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlockThisDeviceOnly
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    private static func read(account: String) -> Data? {
        let useGroup = accessGroup != nil
        if let data = copyMatching(account: account, includeAccessGroup: useGroup) {
            return data
        }
        if useGroup {
            return copyMatching(account: account, includeAccessGroup: false)
        }
        return nil
    }

    private static func copyMatching(account: String, includeAccessGroup: Bool) -> Data? {
        var query = baseQuery(account: account, includeAccessGroup: includeAccessGroup)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess else { return nil }
        return item as? Data
    }

    @discardableResult
    private static func deleteIfPresent(account: String) -> Bool {
        // Only delete when something exists — avoid empty delete prompts.
        guard read(account: account) != nil else { return true }
        let useGroup = accessGroup != nil
        var ok = false
        if useGroup {
            ok = SecItemDelete(baseQuery(account: account, includeAccessGroup: true) as CFDictionary) == errSecSuccess || ok
        }
        ok = SecItemDelete(baseQuery(account: account, includeAccessGroup: false) as CFDictionary) == errSecSuccess || ok
        return ok
    }

    private static let accessGroup: String? = {
        guard let team = teamID(), !team.isEmpty else { return nil }
        return "\(team).com.grokusage.shared"
    }()

    private static func teamID() -> String? {
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(Bundle.main.bundleURL as CFURL, [], &code) == errSecSuccess,
              let code
        else {
            return nil
        }
        var information: CFDictionary?
        guard SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &information) == errSecSuccess,
              let information,
              let dictionary = information as? [String: Any]
        else {
            return nil
        }
        return dictionary[kSecCodeInfoTeamIdentifier as String] as? String
    }
}
