import Foundation

enum MenuBarStyle: String, Codable, CaseIterable, Sendable, Identifiable {
    case icon
    case iconAndPercent
    case ring

    var id: String { rawValue }

    var title: String {
        switch self {
        case .icon: "Icon"
        case .iconAndPercent: "Icon and percent"
        case .ring: "Progress ring"
        }
    }
}

enum DataSource: String, Codable, CaseIterable, Sendable, Identifiable {
    case mock
    case live

    var id: String { rawValue }

    var title: String {
        switch self {
        case .mock: "Sample"
        case .live: "Live"
        }
    }
}

struct AppSettings: Codable, Sendable, Equatable {
    var refreshMinutes: Int
    var menuBarStyle: MenuBarStyle
    var alertsEnabled: Bool
    var warnThreshold: Double
    var criticalThreshold: Double
    var dataSource: DataSource
    var endpointURL: String
    var signInURL: String
    var lastWarnNotified: Bool
    var lastCriticalNotified: Bool

    static let allowedMinutes = [5, 15, 30, 60]

    static let `default` = AppSettings(
        refreshMinutes: 15,
        menuBarStyle: .iconAndPercent,
        alertsEnabled: false,
        warnThreshold: 80,
        criticalThreshold: 95,
        dataSource: .live,
        endpointURL: "",
        signInURL: "https://grok.com",
        lastWarnNotified: false,
        lastCriticalNotified: false
    )

    static func sanitizedMinutes(_ minutes: Int) -> Int {
        allowedMinutes.contains(minutes) ? minutes : 15
    }

    var refreshInterval: TimeInterval {
        TimeInterval(Self.sanitizedMinutes(refreshMinutes) * 60)
    }

    private static let storageKey = "appSettings"

    static func load() -> AppSettings {
        guard let data = AppGroup.defaults.data(forKey: storageKey) else { return .default }
        let decoder = JSONDecoder()
        return (try? decoder.decode(AppSettings.self, from: data)) ?? .default
    }

    static func save(_ settings: AppSettings) {
        let encoder = JSONEncoder()
        guard let data = try? encoder.encode(settings) else { return }
        AppGroup.defaults.set(data, forKey: storageKey)
    }

    private enum CodingKeys: String, CodingKey {
        case refreshMinutes
        case menuBarStyle
        case alertsEnabled
        case warnThreshold
        case criticalThreshold
        case dataSource
        case endpointURL
        case signInURL
        case lastWarnNotified
        case lastCriticalNotified
    }

    init(
        refreshMinutes: Int,
        menuBarStyle: MenuBarStyle,
        alertsEnabled: Bool,
        warnThreshold: Double,
        criticalThreshold: Double,
        dataSource: DataSource,
        endpointURL: String,
        signInURL: String,
        lastWarnNotified: Bool,
        lastCriticalNotified: Bool
    ) {
        self.refreshMinutes = refreshMinutes
        self.menuBarStyle = menuBarStyle
        self.alertsEnabled = alertsEnabled
        self.warnThreshold = warnThreshold
        self.criticalThreshold = criticalThreshold
        self.dataSource = dataSource
        self.endpointURL = endpointURL
        self.signInURL = signInURL
        self.lastWarnNotified = lastWarnNotified
        self.lastCriticalNotified = lastCriticalNotified
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let fallback = Self.default
        refreshMinutes = try container.decodeIfPresent(Int.self, forKey: .refreshMinutes) ?? fallback.refreshMinutes
        menuBarStyle = try container.decodeIfPresent(MenuBarStyle.self, forKey: .menuBarStyle) ?? fallback.menuBarStyle
        alertsEnabled = try container.decodeIfPresent(Bool.self, forKey: .alertsEnabled) ?? fallback.alertsEnabled
        warnThreshold = try container.decodeIfPresent(Double.self, forKey: .warnThreshold) ?? fallback.warnThreshold
        criticalThreshold = try container.decodeIfPresent(Double.self, forKey: .criticalThreshold) ?? fallback.criticalThreshold
        dataSource = try container.decodeIfPresent(DataSource.self, forKey: .dataSource) ?? fallback.dataSource
        endpointURL = try container.decodeIfPresent(String.self, forKey: .endpointURL) ?? fallback.endpointURL
        signInURL = try container.decodeIfPresent(String.self, forKey: .signInURL) ?? fallback.signInURL
        lastWarnNotified = try container.decodeIfPresent(Bool.self, forKey: .lastWarnNotified) ?? false
        lastCriticalNotified = try container.decodeIfPresent(Bool.self, forKey: .lastCriticalNotified) ?? false
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(refreshMinutes, forKey: .refreshMinutes)
        try container.encode(menuBarStyle, forKey: .menuBarStyle)
        try container.encode(alertsEnabled, forKey: .alertsEnabled)
        try container.encode(warnThreshold, forKey: .warnThreshold)
        try container.encode(criticalThreshold, forKey: .criticalThreshold)
        try container.encode(dataSource, forKey: .dataSource)
        try container.encode(endpointURL, forKey: .endpointURL)
        try container.encode(signInURL, forKey: .signInURL)
        try container.encode(lastWarnNotified, forKey: .lastWarnNotified)
        try container.encode(lastCriticalNotified, forKey: .lastCriticalNotified)
    }
}

extension Notification.Name {
    static let grokSettingsChanged = Notification.Name("com.grokusage.settingsChanged")
}
