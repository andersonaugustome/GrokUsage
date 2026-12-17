import Foundation

/// Shared defaults and cross-process signals for the menu bar app and the widget extension.
enum AppGroup {
    static let identifier = "group.com.grokusage.shared"
    /// Darwin notification name. Kept as `String` so the stored value stays `Sendable` under Swift 6.
    static let usageChangedName = "com.grokusage.usageDidChange"

    static var defaults: UserDefaults {
        UserDefaults(suiteName: identifier) ?? .standard
    }

    /// `true` when the signed app has the App Group entitlement and the container can be opened.
    static var isSharingAvailable: Bool {
        FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: identifier) != nil
    }

    static func postUsageChanged() {
        CFNotificationCenterPostNotification(
            CFNotificationCenterGetDarwinNotifyCenter(),
            CFNotificationName(usageChangedName as CFString),
            nil,
            nil,
            true
        )
    }
}

private final class DarwinObserverBox {
    let handler: @Sendable () -> Void
    init(_ handler: @escaping @Sendable () -> Void) {
        self.handler = handler
    }
}

private func grokDarwinCallback(
    _ center: CFNotificationCenter?,
    _ observer: UnsafeMutableRawPointer?,
    _ name: CFNotificationName?,
    _ object: UnsafeRawPointer?,
    _ userInfo: CFDictionary?
) {
    guard let observer else { return }
    Unmanaged<DarwinObserverBox>.fromOpaque(observer).takeUnretainedValue().handler()
}

/// Darwin notification observer that wakes the menu bar app when the widget refreshes usage.
final class DarwinUsageObserver: @unchecked Sendable {
    private let pointer: UnsafeMutableRawPointer

    init(_ handler: @escaping @Sendable () -> Void) {
        let box = DarwinObserverBox(handler)
        pointer = Unmanaged.passRetained(box).toOpaque()
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            pointer,
            grokDarwinCallback,
            AppGroup.usageChangedName as CFString,
            nil,
            .deliverImmediately
        )
    }

    deinit {
        CFNotificationCenterRemoveObserver(
            CFNotificationCenterGetDarwinNotifyCenter(),
            pointer,
            CFNotificationName(AppGroup.usageChangedName as CFString),
            nil
        )
        Unmanaged<DarwinObserverBox>.fromOpaque(pointer).release()
    }
}
