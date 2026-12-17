import Foundation

struct MockUsageProvider: UsageProvider {
    func fetchUsage() async throws -> WeeklyUsage {
        WeeklyUsage.sample()
    }
}
