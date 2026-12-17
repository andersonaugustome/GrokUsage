import Foundation

enum ConnectionPhase: String, Codable, Sendable, Equatable {
    case mock
    case live
    case offline
    case sessionExpired
    case failed

    var label: String {
        switch self {
        case .mock: "Sample data"
        case .live: "Live"
        case .offline: "Offline · cached"
        case .sessionExpired: "Session expired"
        case .failed: "Refresh failed"
        }
    }
}

struct UsageSnapshot: Codable, Sendable, Equatable {
    var usage: WeeklyUsage?
    var phase: ConnectionPhase
    var message: String?
    var savedAt: Date
    var isRefreshing: Bool
}
