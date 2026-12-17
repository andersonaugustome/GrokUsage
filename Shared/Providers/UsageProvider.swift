import Foundation

protocol UsageProvider: Sendable {
    func fetchUsage() async throws -> WeeklyUsage
}

enum UsageProviderError: LocalizedError, Sendable, Equatable {
    case notConfigured
    case sessionExpired
    case invalidResponse
    case httpStatus(Int)
    case transport(URLError)
    case decoding

    var errorDescription: String? {
        switch self {
        case .notConfigured:
            "Could not read ~/.grok/auth.json. Run grok login in Terminal, then Refresh Now."
        case .sessionExpired:
            "Grok login expired. Run grok login again, then Refresh Now."
        case .invalidResponse:
            "The endpoint did not return usage JSON."
        case .httpStatus(let code):
            "The usage service returned \(code)."
        case .transport:
            "Offline. Showing the last saved usage."
        case .decoding:
            "Could not read the usage response."
        }
    }

    var isOffline: Bool {
        guard case .transport(let error) = self else { return false }
        switch error.code {
        case .notConnectedToInternet, .networkConnectionLost, .timedOut,
             .cannotFindHost, .cannotConnectToHost, .dnsLookupFailed,
             .internationalRoamingOff, .dataNotAllowed:
            return true
        default:
            return false
        }
    }

    var isSessionExpired: Bool {
        if case .sessionExpired = self { return true }
        return false
    }
}
