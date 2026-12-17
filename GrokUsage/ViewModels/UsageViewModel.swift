import Foundation
import Observation

@MainActor
@Observable
final class UsageViewModel {
    private(set) var usage: WeeklyUsage?
    private(set) var phase: ConnectionPhase = .failed
    private(set) var statusMessage: String?
    private(set) var isRefreshing = false
    private(set) var showsSuccess = false
    private(set) var pulseToken = 0

    private var usageObserver: DarwinUsageObserver?
    private var settingsObserver: NSObjectProtocol?
    private var activity: NSObjectProtocol?
    private var loopTask: Task<Void, Never>?
    private var previewMode = false
    private var lastSavedAt: Date?
    private var successToken = UUID()
    private var appliedMinutes = -1

    init() {
        UsageRefreshService.migrateToLiveOnly()
        reloadFromCache()
        armActivity()
        observe()
        settingsDidChange()
        Task { await refresh() }
    }

    init(preview usage: WeeklyUsage) {
        self.usage = usage
        self.phase = .live
        self.previewMode = true
        self.lastSavedAt = usage.fetchedAt
    }

    isolated deinit {
        loopTask?.cancel()
        if let settingsObserver {
            NotificationCenter.default.removeObserver(settingsObserver)
        }
        if let activity {
            ProcessInfo.processInfo.endActivity(activity)
        }
        usageObserver = nil
    }

    func refresh() async {
        guard !previewMode, !isRefreshing else { return }
        isRefreshing = true
        let snapshot = await UsageRefreshService.shared.refresh()
        apply(snapshot, pulse: true)
        isRefreshing = false
        guard snapshot.usage != nil, snapshot.phase == .live else { return }
        let token = UUID()
        successToken = token
        showsSuccess = true
        Task { [weak self] in
            try? await Task.sleep(for: .milliseconds(1100))
            guard let self, self.successToken == token else { return }
            self.showsSuccess = false
        }
    }

    func footer(at now: Date) -> String {
        if isRefreshing { return "Refreshing…" }
        let updated = usage?.updatedLine(at: now) ?? "Not updated yet"
        return "\(updated) · \(phase.label)"
    }

    private func reloadFromCache() {
        guard !previewMode, !isRefreshing, let snapshot = UsageCache.load() else { return }
        if let usage = snapshot.usage, WeeklyUsage.isBuiltInSample(usage) { return }
        if snapshot.phase == .mock { return }
        apply(snapshot, pulse: true)
    }

    private func apply(_ snapshot: UsageSnapshot, pulse: Bool) {
        let isNew = snapshot.savedAt != lastSavedAt
        if let next = snapshot.usage, WeeklyUsage.isBuiltInSample(next) {
            usage = nil
        } else {
            usage = snapshot.usage
        }
        phase = snapshot.phase == .mock ? .failed : snapshot.phase
        statusMessage = snapshot.message
        lastSavedAt = snapshot.savedAt
        if pulse && isNew && snapshot.phase == .live {
            pulseToken += 1
        }
    }

    private func settingsDidChange() {
        let settings = AppSettings.load()
        let scheduleChanged = settings.refreshMinutes != appliedMinutes
        appliedMinutes = settings.refreshMinutes
        if scheduleChanged {
            startLoop()
        }
    }

    private func startLoop() {
        loopTask?.cancel()
        let interval = AppSettings.load().refreshInterval
        loopTask = Task { [weak self] in
            while !Task.isCancelled {
                do {
                    try await Task.sleep(for: .seconds(interval))
                } catch {
                    return
                }
                await self?.refresh()
            }
        }
    }

    private func observe() {
        usageObserver = DarwinUsageObserver { [weak self] in
            Task { @MainActor [weak self] in
                self?.reloadFromCache()
            }
        }
        settingsObserver = NotificationCenter.default.addObserver(
            forName: .grokSettingsChanged,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.settingsDidChange()
            }
        }
    }

    private func armActivity() {
        activity = ProcessInfo.processInfo.beginActivity(
            options: .userInitiatedAllowingIdleSystemSleep,
            reason: "Periodic Grok usage refresh"
        )
    }
}
