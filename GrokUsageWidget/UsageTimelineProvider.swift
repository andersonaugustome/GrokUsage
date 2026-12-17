import WidgetKit

struct UsageEntry: TimelineEntry, Sendable {
    var date: Date
    var usage: WeeklyUsage?
    var phase: ConnectionPhase
    var message: String?
    var isRefreshing: Bool

    var phaseAngle: Double {
        date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 360)
    }

    /// Preview-only. Never used for the installed Home Screen widget.
    static var sample: UsageEntry {
        UsageEntry(date: .now, usage: .sample(), phase: .live, message: nil, isRefreshing: false)
    }

    static func fromCache(at date: Date = .now) -> UsageEntry {
        guard var snapshot = UsageCache.load() else {
            return UsageEntry(
                date: date,
                usage: nil,
                phase: .failed,
                message: "Waiting for live usage…",
                isRefreshing: false
            )
        }
        if snapshot.isRefreshing, date.timeIntervalSince(snapshot.savedAt) > 45 {
            snapshot.isRefreshing = false
        }
        if snapshot.phase == .mock || snapshot.usage.map(WeeklyUsage.isBuiltInSample) == true {
            return UsageEntry(
                date: date,
                usage: nil,
                phase: .failed,
                message: "Waiting for live usage…",
                isRefreshing: false
            )
        }
        return UsageEntry(
            date: date,
            usage: snapshot.usage,
            phase: snapshot.phase,
            message: snapshot.message,
            isRefreshing: snapshot.isRefreshing
        )
    }
}

struct UsageTimelineProvider: TimelineProvider {
    func placeholder(in context: Context) -> UsageEntry {
        // Neutral placeholder — not the old 61% sample.
        UsageEntry(
            date: .now,
            usage: nil,
            phase: .failed,
            message: "Loading Grok usage…",
            isRefreshing: true
        )
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (UsageEntry) -> Void) {
        if context.isPreview {
            completion(.sample)
            return
        }
        Task {
            let entry = await liveEntry(at: .now, allowNetwork: true)
            completion(entry)
        }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<UsageEntry>) -> Void) {
        Task {
            let now = Date()
            let base = await liveEntry(at: now, allowNetwork: true)
            let step: TimeInterval = 15 * 60
            let entries = (0..<8).map { index in
                UsageEntry(
                    date: now.addingTimeInterval(step * Double(index)),
                    usage: base.usage,
                    phase: base.phase,
                    message: base.message,
                    isRefreshing: false
                )
            }
            let refreshAt = now.addingTimeInterval(max(5 * 60, AppSettings.load().refreshInterval))
            completion(Timeline(entries: entries, policy: .after(refreshAt)))
        }
    }

    /// Prefer shared cache; if missing/sample/stale, fetch the real billing API from the widget.
    private func liveEntry(at date: Date, allowNetwork: Bool) async -> UsageEntry {
        let cached = UsageEntry.fromCache(at: date)
        let needsFetch = allowNetwork && (
            cached.usage == nil
                || cached.phase != .live
                || date.timeIntervalSince(cached.usage?.fetchedAt ?? .distantPast) > 10 * 60
        )
        guard needsFetch else { return cached }

        let snapshot = await UsageRefreshService.shared.refresh()
        if let usage = snapshot.usage, !WeeklyUsage.isBuiltInSample(usage), snapshot.phase == .live {
            return UsageEntry(
                date: date,
                usage: usage,
                phase: .live,
                message: nil,
                isRefreshing: false
            )
        }
        if let usage = cached.usage, !WeeklyUsage.isBuiltInSample(usage) {
            return cached
        }
        return UsageEntry(
            date: date,
            usage: nil,
            phase: snapshot.phase,
            message: snapshot.message ?? "Couldn’t load live usage.",
            isRefreshing: false
        )
    }
}
