import Foundation
import WidgetKit

actor UsageRefreshService {
    static let shared = UsageRefreshService()

    func refresh() async -> UsageSnapshot {
        Self.migrateToLiveOnly()
        UsageCache.markRefreshing()
        WidgetCenter.shared.reloadAllTimelines()
        AppGroup.postUsageChanged()

        do {
            let usage = try await LiveUsageProvider().fetchUsage()
            let snapshot = UsageSnapshot(
                usage: usage,
                phase: .live,
                message: nil,
                savedAt: .now,
                isRefreshing: false
            )
            UsageCache.save(snapshot)
            await UsageNotifier.evaluate(usage: usage)
            WidgetCenter.shared.reloadAllTimelines()
            AppGroup.postUsageChanged()
            return snapshot
        } catch {
            return storeFailure(error)
        }
    }

    /// Drops Sample mode and any cached fake 61% payload so the UI only shows live data.
    static func migrateToLiveOnly() {
        var settings = AppSettings.load()
        var changed = false
        if settings.dataSource != .live {
            settings.dataSource = .live
            changed = true
        }
        if settings.endpointURL.contains("api.example.com") {
            settings.endpointURL = ""
            changed = true
        }
        if changed {
            AppSettings.save(settings)
        }

        if let cli = GrokCLIAuth.loadCLICredential(),
           cli.expiresAt.map({ $0 > .now }) ?? true {
            _ = SessionStore.saveBearer(cli.token)
        }

        guard let snapshot = UsageCache.load() else { return }
        let isSamplePhase = snapshot.phase == .mock
        let isBuiltInSample = snapshot.usage.map(WeeklyUsage.isBuiltInSample) == true
        guard isSamplePhase || isBuiltInSample else { return }
        UsageCache.clear()
    }

    private func storeFailure(_ error: Error) -> UsageSnapshot {
        let providerError = error as? UsageProviderError
        let phase: ConnectionPhase
        if providerError?.isSessionExpired == true {
            phase = .sessionExpired
        } else if providerError?.isOffline == true {
            phase = .offline
        } else if providerError == .notConfigured {
            phase = .failed
        } else {
            phase = .failed
        }
        let message = providerError?.errorDescription ?? "Couldn't refresh usage."

        let snapshot: UsageSnapshot
        if var cached = UsageCache.load(),
           let usage = cached.usage,
           cached.phase == .live || cached.phase == .offline || cached.phase == .sessionExpired,
           !WeeklyUsage.isBuiltInSample(usage) {
            cached.phase = phase
            cached.message = message
            cached.savedAt = .now
            cached.isRefreshing = false
            snapshot = cached
        } else {
            snapshot = UsageSnapshot(
                usage: nil,
                phase: phase,
                message: message,
                savedAt: .now,
                isRefreshing: false
            )
        }
        UsageCache.save(snapshot)
        WidgetCenter.shared.reloadAllTimelines()
        AppGroup.postUsageChanged()
        return snapshot
    }
}
