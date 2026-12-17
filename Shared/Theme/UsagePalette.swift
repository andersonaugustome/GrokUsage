import SwiftUI

enum UsagePalette {
    static let imagine = Color(red: 1.00, green: 0.42, blue: 0.12)
    static let grokBot = Color(red: 1.00, green: 0.70, blue: 0.16)
    static let grokBuild = Color(red: 0.20, green: 0.48, blue: 1.00)
    static let chat = Color(red: 0.62, green: 0.36, blue: 0.98)
    static let voice = Color(red: 0.16, green: 0.80, blue: 0.94)

    /// Blue → purple → magenta → amber, closed so the angular stroke loops.
    static let iris: [Color] = [
        Color(red: 0.36, green: 0.58, blue: 1.00),
        Color(red: 0.58, green: 0.38, blue: 0.98),
        Color(red: 0.95, green: 0.36, blue: 0.72),
        Color(red: 1.00, green: 0.62, blue: 0.28),
        Color(red: 0.36, green: 0.58, blue: 1.00)
    ]

    static var irisLinear: LinearGradient {
        LinearGradient(colors: iris, startPoint: .topLeading, endPoint: .bottomTrailing)
    }

    static func irisAngular(angle: Double) -> AngularGradient {
        AngularGradient(colors: iris, center: .center, angle: .degrees(angle))
    }

    static func color(for category: UsageCategory) -> Color {
        let keys = [category.id, category.name].map(normalize)
        for key in keys {
            if let known = knownColors[key] {
                return known
            }
        }
        if let hex = category.colorHex, let parsed = Color(hex: hex) {
            return parsed
        }
        return fallback(for: category.id.isEmpty ? category.name : category.id)
    }

    static func statusColor(for phase: ConnectionPhase) -> Color {
        switch phase {
        case .live: Color(red: 0.25, green: 0.78, blue: 0.48)
        case .mock: Color(red: 0.48, green: 0.52, blue: 0.98)
        case .offline: grokBot
        case .sessionExpired: Color(red: 0.95, green: 0.38, blue: 0.58)
        case .failed: imagine
        }
    }

    private static let knownColors: [String: Color] = [
        "imagine": imagine,
        "grokbot": grokBot,
        "grokbuild": grokBuild,
        "chat": chat,
        "voice": voice
    ]

    private static func normalize(_ raw: String) -> String {
        raw.lowercased()
            .replacingOccurrences(of: " ", with: "")
            .replacingOccurrences(of: "_", with: "")
            .replacingOccurrences(of: "-", with: "")
    }

    private static func fallback(for id: String) -> Color {
        let palette: [Color] = [
            Color(red: 0.36, green: 0.78, blue: 0.56),
            Color(red: 0.95, green: 0.45, blue: 0.55),
            Color(red: 0.56, green: 0.48, blue: 0.96),
            Color(red: 0.96, green: 0.62, blue: 0.30),
            Color(red: 0.30, green: 0.70, blue: 0.86)
        ]
        let hash = id.utf8.reduce(0) { ($0 &* 31) &+ Int($1) }
        return palette[abs(hash) % palette.count]
    }
}

extension Color {
    init?(hex: String) {
        var raw = hex.trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.hasPrefix("#") {
            raw.removeFirst()
        }
        guard raw.count == 6, let value = UInt32(raw, radix: 16) else { return nil }
        let red = Double((value >> 16) & 0xFF) / 255
        let green = Double((value >> 8) & 0xFF) / 255
        let blue = Double(value & 0xFF) / 255
        self.init(red: red, green: green, blue: blue)
    }
}
