import Foundation
import Observation
import ServiceManagement
import UserNotifications

@MainActor
@Observable
final class SettingsStore {
    var refreshMinutes: Int
    var menuBarStyle: MenuBarStyle
    var alertsEnabled: Bool
    var warnThreshold: Double
    var criticalThreshold: Double
    var dataSource: DataSource
    var endpointURL: String
    var signInURL: String
    var launchAtLogin: Bool
    var launchStatusMessage: String?
    var notificationStatus: String?

    private let persists: Bool

    init(persists: Bool = true) {
        let loaded = AppSettings.load()
        refreshMinutes = loaded.refreshMinutes
        menuBarStyle = loaded.menuBarStyle
        alertsEnabled = loaded.alertsEnabled
        warnThreshold = loaded.warnThreshold
        criticalThreshold = loaded.criticalThreshold
        dataSource = loaded.dataSource
        endpointURL = loaded.endpointURL
        signInURL = loaded.signInURL
        launchAtLogin = false
        self.persists = persists
        if persists {
            refreshLaunchStatus()
            refreshNotificationStatus()
        }
    }

    func commit() {
        guard persists else { return }
        if warnThreshold > criticalThreshold - 1 {
            warnThreshold = max(50, criticalThreshold - 1)
        }
        var stored = AppSettings.load()
        stored.refreshMinutes = AppSettings.sanitizedMinutes(refreshMinutes)
        stored.menuBarStyle = menuBarStyle
        stored.alertsEnabled = alertsEnabled
        stored.warnThreshold = warnThreshold
        stored.criticalThreshold = criticalThreshold
        dataSource = .live
        stored.dataSource = .live
        // Live always uses the Grok CLI billing endpoint.
        endpointURL = ""
        stored.endpointURL = ""
        stored.signInURL = signInURL.trimmingCharacters(in: .whitespacesAndNewlines)
        AppSettings.save(stored)
        NotificationCenter.default.post(name: .grokSettingsChanged, object: nil)
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        guard persists else { return }
        let current = Self.isRegistered
        guard enabled != current else {
            refreshLaunchStatus()
            return
        }
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchStatusMessage = nil
        } catch {
            launchStatusMessage = error.localizedDescription
        }
        refreshLaunchStatus()
    }

    func requestNotifications() {
        UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound]) { [weak self] granted, _ in
            Task { @MainActor in
                self?.notificationStatus = granted
                    ? "Alerts are on for the thresholds below."
                    : "Notifications are off. Enable them in System Settings to use alerts."
            }
        }
    }

    func refreshNotificationStatus() {
        UNUserNotificationCenter.current().getNotificationSettings { [weak self] settings in
            let text: String
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                text = "Alerts are allowed."
            case .denied:
                text = "Alerts are blocked in System Settings."
            case .notDetermined:
                text = "Turning alerts on asks for permission."
            @unknown default:
                text = ""
            }
            Task { @MainActor in
                self?.notificationStatus = text
            }
        }
    }

    private func refreshLaunchStatus() {
        switch SMAppService.mainApp.status {
        case .enabled:
            launchAtLogin = true
            launchStatusMessage = nil
        case .requiresApproval:
            launchAtLogin = true
            launchStatusMessage = "Approve GrokUsage in System Settings → General → Login Items."
        case .notRegistered:
            launchAtLogin = false
        case .notFound:
            launchAtLogin = false
            launchStatusMessage = "Login item was not found. Sign the app with your team and try again."
        @unknown default:
            break
        }
    }

    private static var isRegistered: Bool {
        let status = SMAppService.mainApp.status
        return status == .enabled || status == .requiresApproval
    }
}
