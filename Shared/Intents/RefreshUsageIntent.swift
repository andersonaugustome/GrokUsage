import AppIntents

struct RefreshUsageIntent: AppIntent {
    static let title: LocalizedStringResource = "Refresh Grok Usage"
    static let description = IntentDescription("Fetches the latest weekly Grok usage.")
    static let openAppWhenRun = false

    func perform() async throws -> some IntentResult {
        _ = await UsageRefreshService.shared.refresh()
        return .result()
    }
}
