import Foundation
import Security

/// Session cookies and an optional bearer token, stored in the Keychain.
/// Cookies are sent only to an endpoint whose host matches the cookie domain.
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
            delete(account: bearerAccount)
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
        delete(account: cookieAccount)
        delete(account: bearerAccount)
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

    private static func baseQuery(account: String) -> [String: Any] {
        [
            kSecClass as String: kSecClassGenericPassword,
            kSecAttrService as String: service,
            kSecAttrAccount as String: account
        ]
    }

    private static func write(_ data: Data, account: String) -> Bool {
        delete(account: account)
        var query = baseQuery(account: account)
        query[kSecValueData as String] = data
        query[kSecAttrAccessible as String] = kSecAttrAccessibleAfterFirstUnlock
        if let accessGroup {
            query[kSecAttrAccessGroup as String] = accessGroup
            if SecItemAdd(query as CFDictionary, nil) == errSecSuccess {
                return true
            }
            query.removeValue(forKey: kSecAttrAccessGroup as String)
        }
        return SecItemAdd(query as CFDictionary, nil) == errSecSuccess
    }

    private static func read(account: String) -> Data? {
        var query = baseQuery(account: account)
        query[kSecReturnData as String] = true
        query[kSecMatchLimit as String] = kSecMatchLimitOne
        if let accessGroup {
            query[kSecAttrAccessGroup as String] = accessGroup
            if let data = copyMatching(query) {
                return data
            }
            query.removeValue(forKey: kSecAttrAccessGroup as String)
        }
        return copyMatching(query)
    }

    private static func copyMatching(_ query: [String: Any]) -> Data? {
        var item: CFTypeRef?
        let status = SecItemCopyMatching(query as CFDictionary, &item)
        guard status == errSecSuccess else { return nil }
        return item as? Data
    }

    private static func delete(account: String) {
        var query = baseQuery(account: account)
        if let accessGroup {
            query[kSecAttrAccessGroup as String] = accessGroup
            SecItemDelete(query as CFDictionary)
            query.removeValue(forKey: kSecAttrAccessGroup as String)
        }
        SecItemDelete(query as CFDictionary)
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
