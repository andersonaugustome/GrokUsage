import Foundation

/// Parses the configurable usage endpoint.
///
/// Canonical JSON:
/// ```json
/// {
///   "planName": "Premium",
///   "renewsAt": "2027-01-05T00:00:00Z",
///   "totalPercentUsed": 61,
///   "resetsAt": "2026-12-20T02:00:00Z",
///   "categories": [
///     { "id": "imagine", "name": "Imagine", "percent": 45 },
///     { "id": "grok-bot", "name": "Grok Bot", "percent": 7 }
///   ]
/// }
/// ```
/// A `{ "data": { ... } }` envelope is accepted. Percents are 0–100 shares of the weekly quota.
/// `colorHex` is optional (`"#RRGGBB"`). Unknown category ids are kept and colored automatically.
enum UsageDecoder {
    static let exampleJSON = """
    {
      "planName": "Premium",
      "renewsAt": "2027-01-05T00:00:00Z",
      "totalPercentUsed": 61,
      "resetsAt": "2026-12-20T02:00:00Z",
      "categories": [
        { "id": "imagine", "name": "Imagine", "percent": 45 },
        { "id": "grok-bot", "name": "Grok Bot", "percent": 7 },
        { "id": "grok-build", "name": "Grok Build", "percent": 5 },
        { "id": "chat", "name": "Chat", "percent": 3 },
        { "id": "voice", "name": "Voice", "percent": 1 }
      ]
    }
    """

    static func decode(_ data: Data, now: Date = .now) throws -> WeeklyUsage {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom(decodeDate)
        if let payload = try? decoder.decode(UsagePayload.self, from: data) {
            return payload.makeUsage(now: now)
        }
        if let envelope = try? decoder.decode(UsageEnvelope.self, from: data) {
            return envelope.data.makeUsage(now: now)
        }
        if let billing = try? decodeGrokBilling(data, now: now) {
            return billing
        }
        throw UsageProviderError.decoding
    }

    /// `GET …/v1/billing?format=credits` from cli-chat-proxy.grok.com.
    static func decodeGrokBilling(_ data: Data, now: Date = .now) throws -> WeeklyUsage {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom(decodeDate)
        let document = try decoder.decode(GrokBillingDocument.self, from: data)
        return try document.makeUsage(now: now)
    }

    private struct UsageEnvelope: Decodable {
        var data: UsagePayload
    }

    private struct UsagePayload: Decodable {
        var planName: String
        var renewsAt: Date
        var totalPercentUsed: Double
        var resetsAt: Date
        var categories: [UsageCategory]

        func makeUsage(now: Date) -> WeeklyUsage {
            WeeklyUsage(
                planName: planName,
                renewsAt: renewsAt,
                totalPercentUsed: totalPercentUsed,
                resetsAt: resetsAt,
                categories: categories,
                fetchedAt: now
            )
        }
    }

    private struct GrokBillingDocument: Decodable {
        var config: GrokBillingConfig

        func makeUsage(now: Date) throws -> WeeklyUsage {
            guard let used = config.creditUsagePercent, used.isFinite, used >= 0 else {
                throw UsageProviderError.decoding
            }
            let resetsAt = config.currentPeriod?.end
                ?? config.billingPeriodEnd
                ?? now.addingTimeInterval(7 * 24 * 3_600)
            let renewsAt = config.additionalUsageLimit?.resetsAt
                ?? config.billingPeriodEnd
                ?? resetsAt
            let categories = (config.productUsage ?? []).compactMap { row -> UsageCategory? in
                guard let percent = row.usagePercent, percent.isFinite, percent > 0 else { return nil }
                let mapped = mapProduct(row.product)
                return UsageCategory(id: mapped.id, name: mapped.name, percent: percent, colorHex: nil)
            }
            .sorted { $0.percent > $1.percent }

            return WeeklyUsage(
                planName: "Premium",
                renewsAt: renewsAt,
                totalPercentUsed: used,
                resetsAt: resetsAt,
                categories: categories,
                fetchedAt: now
            )
        }

        private func mapProduct(_ raw: String) -> (id: String, name: String) {
            switch raw.lowercased() {
            case "grokimagine", "imagine":
                return ("imagine", "Imagine")
            case "grokbot", "grok-bot":
                return ("grok-bot", "Grok Bot")
            case "grokbuild", "grok-build":
                return ("grok-build", "Grok Build")
            case "grokchat", "chat":
                return ("chat", "Chat")
            case "grokvoice", "voice":
                return ("voice", "Voice")
            case "cursor":
                return ("cursor", "Cursor")
            default:
                let id = raw
                    .replacingOccurrences(of: " ", with: "-")
                    .lowercased()
                let name = raw.replacingOccurrences(of: "Grok", with: "Grok ")
                    .replacingOccurrences(of: "  ", with: " ")
                    .trimmingCharacters(in: .whitespaces)
                return (id, name.isEmpty ? raw : name)
            }
        }
    }

    private struct GrokBillingConfig: Decodable {
        var currentPeriod: GrokPeriod?
        var creditUsagePercent: Double?
        var productUsage: [GrokProductUsage]?
        var billingPeriodStart: Date?
        var billingPeriodEnd: Date?
        var additionalUsageLimit: GrokAdditionalLimit?
    }

    private struct GrokPeriod: Decodable {
        var type: String?
        var start: Date?
        var end: Date?
    }

    private struct GrokProductUsage: Decodable {
        var product: String
        var usagePercent: Double?
    }

    private struct GrokAdditionalLimit: Decodable {
        var resetsAt: Date?
    }

    private static func decodeDate(_ decoder: Decoder) throws -> Date {
        let container = try decoder.singleValueContainer()
        if let string = try? container.decode(String.self) {
            if let date = parsedDate(from: string) {
                return date
            }
            throw DecodingError.dataCorruptedError(
                in: container,
                debugDescription: "Unrecognized date \(string)"
            )
        }
        let seconds = try container.decode(Double.self)
        return Date(timeIntervalSince1970: seconds)
    }

    private static func parsedDate(from string: String) -> Date? {
        if let date = try? Date(string, strategy: Date.ISO8601FormatStyle(includingFractionalSeconds: true)) {
            return date
        }
        if let date = try? Date(string, strategy: Date.ISO8601FormatStyle()) {
            return date
        }
        let day = Date.ParseStrategy(
            format: "\(year: .defaultDigits)-\(month: .twoDigits)-\(day: .twoDigits)",
            timeZone: TimeZone.gmt
        )
        return try? Date(string, strategy: day)
    }
}
