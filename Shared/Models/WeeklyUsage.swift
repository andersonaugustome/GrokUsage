import Foundation

/// One slice of the weekly quota. Unknown ids stay in the list and pick a stable color.
struct UsageCategory: Codable, Equatable, Sendable, Identifiable, Hashable {
    var id: String
    var name: String
    var percent: Double
    var colorHex: String?

    static let sample: [UsageCategory] = [
        UsageCategory(id: "imagine", name: "Imagine", percent: 45, colorHex: nil),
        UsageCategory(id: "grok-bot", name: "Grok Bot", percent: 7, colorHex: nil),
        UsageCategory(id: "grok-build", name: "Grok Build", percent: 5, colorHex: nil),
        UsageCategory(id: "chat", name: "Chat", percent: 3, colorHex: nil),
        UsageCategory(id: "voice", name: "Voice", percent: 1, colorHex: nil)
    ]
}

/// Weekly included usage shown in the menu bar and the widgets.
struct WeeklyUsage: Codable, Equatable, Sendable {
    var planName: String
    var renewsAt: Date
    var totalPercentUsed: Double
    /// Absolute instant. Display code converts it to the Mac's local time zone.
    var resetsAt: Date
    var categories: [UsageCategory]
    var fetchedAt: Date

    /// Track length. Stays at 100 unless a payload reports more than a full quota.
    var trackTotal: Double {
        let categorySum = categories.reduce(0) { $0 + max(0, $1.percent) }
        return max(100, totalPercentUsed, categorySum)
    }

    func shareOfUsed(_ category: UsageCategory) -> Double {
        guard totalPercentUsed > 0 else { return 0 }
        return category.percent / totalPercentUsed * 100
    }

    static func formatPercent(_ value: Double, includeSymbol: Bool = true) -> String {
        let number: String
        if abs(value - value.rounded()) < 0.05 {
            number = String(Int(value.rounded()))
        } else {
            number = String(format: "%.1f", locale: Locale(identifier: "en_US_POSIX"), value)
        }
        return includeSymbol ? "\(number)%" : number
    }

    var percentText: String { Self.formatPercent(totalPercentUsed) }
    var percentNumberText: String { Self.formatPercent(totalPercentUsed, includeSymbol: false) }

    func renewalLine(locale: Locale = .current) -> String {
        "Renews \(Self.format(renewsAt, includeTime: false, timeZone: .gmt, locale: locale))"
    }

    func resetLocalLine(locale: Locale = .current) -> String {
        Self.format(resetsAt, includeTime: true, timeZone: .autoupdatingCurrent, locale: locale)
    }

    func resetUTCLine(locale: Locale = .current) -> String {
        "\(Self.format(resetsAt, includeTime: true, timeZone: .gmt, locale: locale)) UTC"
    }

    private static func format(_ date: Date, includeTime: Bool, timeZone: TimeZone, locale: Locale) -> String {
        var style = Date.FormatStyle(locale: locale).month(.abbreviated).day()
        style = includeTime ? style.hour().minute() : style.year()
        style.timeZone = timeZone
        return date.formatted(style)
    }

    func countdown(at now: Date) -> String {
        let remaining = resetsAt.timeIntervalSince(now)
        if remaining <= 0 { return "now" }
        let minutes = Int(remaining / 60)
        let days = minutes / (60 * 24)
        let hours = (minutes % (60 * 24)) / 60
        let mins = minutes % 60
        if days > 0 { return "\(days)d \(hours)h" }
        if hours > 0 { return "\(hours)h \(mins)m" }
        return "\(max(mins, 1))m"
    }

    func resetSummary(at now: Date) -> String {
        "Resets \(resetLocalLine()) · in \(countdown(at: now))"
    }

    func updatedLine(at now: Date) -> String {
        if abs(fetchedAt.timeIntervalSince(now)) < 5 {
            return "Updated just now"
        }
        let formatter = RelativeDateTimeFormatter()
        formatter.unitsStyle = .short
        return "Updated \(formatter.localizedString(for: fetchedAt, relativeTo: now))"
    }

    static func sample(at now: Date = .now) -> WeeklyUsage {
        var calendar = Calendar(identifier: .gregorian)
        calendar.timeZone = TimeZone(secondsFromGMT: 0) ?? .gmt
        let renews = calendar.date(from: DateComponents(year: 2027, month: 1, day: 5)) ?? now
        return WeeklyUsage(
            planName: "Premium",
            renewsAt: renews,
            totalPercentUsed: 61,
            resetsAt: now.addingTimeInterval((2 * 24 + 11) * 3_600),
            categories: UsageCategory.sample,
            fetchedAt: now
        )
    }

    /// Built-in preview payload — never show this as live usage.
    static func isBuiltInSample(_ usage: WeeklyUsage) -> Bool {
        guard abs(usage.totalPercentUsed - 61) < 0.05 else { return false }
        let byID = Dictionary(uniqueKeysWithValues: usage.categories.map { ($0.id, $0.percent) })
        return abs((byID["imagine"] ?? -1) - 45) < 0.05
            && abs((byID["grok-bot"] ?? -1) - 7) < 0.05
            && abs((byID["grok-build"] ?? -1) - 5) < 0.05
            && abs((byID["chat"] ?? -1) - 3) < 0.05
            && abs((byID["voice"] ?? -1) - 1) < 0.05
            && byID["cursor"] == nil
    }
}
