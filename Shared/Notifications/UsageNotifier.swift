import Foundation
import UserNotifications

@MainActor
enum UsageNotifier {
    static func evaluate(usage: WeeklyUsage) async {
        var settings = AppSettings.load()
        guard settings.alertsEnabled else { return }

        let percent = usage.totalPercentUsed
        let center = UNUserNotificationCenter.current()
        let authorization = await center.notificationSettings()
        let allowed = authorization.authorizationStatus == .authorized
            || authorization.authorizationStatus == .provisional

        var changed = false

        if percent >= settings.criticalThreshold {
            if allowed && !settings.lastCriticalNotified {
                await deliver(
                    id: "critical",
                    title: "Grok usage is very high",
                    body: "Weekly included usage reached \(WeeklyUsage.formatPercent(percent)).",
                    sound: true
                )
                settings.lastCriticalNotified = true
                changed = true
            }
            if !settings.lastWarnNotified {
                settings.lastWarnNotified = true
                changed = true
            }
        } else if percent >= settings.warnThreshold {
            if settings.lastCriticalNotified {
                settings.lastCriticalNotified = false
                changed = true
            }
            if allowed && !settings.lastWarnNotified {
                await deliver(
                    id: "warn",
                    title: "Grok usage is getting high",
                    body: "Weekly included usage is at \(WeeklyUsage.formatPercent(percent)).",
                    sound: false
                )
                settings.lastWarnNotified = true
                changed = true
            }
        } else if settings.lastWarnNotified || settings.lastCriticalNotified {
            settings.lastWarnNotified = false
            settings.lastCriticalNotified = false
            changed = true
        }

        if changed {
            AppSettings.save(settings)
        }
    }

    private static func deliver(id: String, title: String, body: String, sound: Bool) async {
        let content = UNMutableNotificationContent()
        content.title = title
        content.body = body
        if sound {
            content.sound = .default
        }
        let request = UNNotificationRequest(
            identifier: "com.grokusage.\(id)",
            content: content,
            trigger: nil
        )
        try? await UNUserNotificationCenter.current().add(request)
    }
}
