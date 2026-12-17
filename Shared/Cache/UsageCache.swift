import Foundation

enum UsageCache {
    private static let key = "usageSnapshot"
    private static let fileName = "usageSnapshot.json"

    static func load() -> UsageSnapshot? {
        if let snapshot = loadFromFile() {
            return snapshot
        }
        return loadFromDefaults()
    }

    static func save(_ snapshot: UsageSnapshot) {
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        guard let data = try? encoder.encode(snapshot) else { return }

        if let url = fileURL {
            try? FileManager.default.createDirectory(
                at: url.deletingLastPathComponent(),
                withIntermediateDirectories: true
            )
            try? data.write(to: url, options: [.atomic])
        }

        AppGroup.defaults.set(data, forKey: key)
        // Keep a mirror in standard defaults so a mismatched suite still sees the last write.
        UserDefaults.standard.set(data, forKey: "\(AppGroup.identifier).\(key)")
    }

    /// Marks the current snapshot as in-flight so widgets can show refresh feedback.
    static func markRefreshing() {
        guard var snapshot = load() else { return }
        snapshot.isRefreshing = true
        save(snapshot)
    }

    static func clear() {
        if let url = fileURL {
            try? FileManager.default.removeItem(at: url)
        }
        AppGroup.defaults.removeObject(forKey: key)
        UserDefaults.standard.removeObject(forKey: "\(AppGroup.identifier).\(key)")
    }

    private static var fileURL: URL? {
        FileManager.default
            .containerURL(forSecurityApplicationGroupIdentifier: AppGroup.identifier)?
            .appendingPathComponent(fileName, isDirectory: false)
    }

    private static func loadFromFile() -> UsageSnapshot? {
        guard let url = fileURL, let data = try? Data(contentsOf: url) else { return nil }
        return decode(data)
    }

    private static func loadFromDefaults() -> UsageSnapshot? {
        if let data = AppGroup.defaults.data(forKey: key), let snapshot = decode(data) {
            return snapshot
        }
        if let data = UserDefaults.standard.data(forKey: "\(AppGroup.identifier).\(key)") {
            return decode(data)
        }
        return nil
    }

    private static func decode(_ data: Data) -> UsageSnapshot? {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        return try? decoder.decode(UsageSnapshot.self, from: data)
    }
}
