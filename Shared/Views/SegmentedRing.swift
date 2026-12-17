import SwiftUI

struct SegmentedRing: View {
    var categories: [UsageCategory]
    var trackTotal: Double
    var lineWidth: CGFloat = 8
    var highlightedID: String? = nil
    var glow: Double = 0.45

    var body: some View {
        let segments = Self.segments(categories: categories, trackTotal: trackTotal)
        ZStack {
            Circle()
                .stroke(
                    UsagePalette.irisAngular(angle: 18),
                    style: StrokeStyle(lineWidth: lineWidth + 7, lineCap: .round)
                )
                .blur(radius: 5)
                .opacity(0.20 + glow * 0.42)
            Circle()
                .stroke(Color.primary.opacity(0.08), style: StrokeStyle(lineWidth: lineWidth, lineCap: .round))
            ForEach(segments) { segment in
                Circle()
                    .trim(from: segment.start, to: segment.end)
                    .stroke(
                        segment.color,
                        style: StrokeStyle(
                            lineWidth: highlightedID == segment.id ? lineWidth + 1.6 : lineWidth,
                            lineCap: .round
                        )
                    )
                    .rotationEffect(.degrees(-90))
                    .opacity(opacity(for: segment.id))
            }
        }
        .animation(.spring(response: 0.35, dampingFraction: 0.78), value: highlightedID)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        let parts = categories.map { "\($0.name) \(WeeklyUsage.formatPercent($0.percent))" }
        return parts.joined(separator: ", ")
    }

    private func opacity(for id: String) -> Double {
        guard let highlightedID else { return 1 }
        return highlightedID == id ? 1 : 0.35
    }

    static func segments(categories: [UsageCategory], trackTotal: Double) -> [RingSegment] {
        let active = categories.filter { $0.percent > 0.05 }
        guard trackTotal > 0 else { return [] }
        let gap = 0.018
        var cursor = 0.0
        var result: [RingSegment] = []
        for category in active {
            let sweep = category.percent / trackTotal
            let start = cursor + gap / 2
            let end = cursor + sweep - gap / 2
            if end - start > 0.004 {
                result.append(
                    RingSegment(
                        id: category.id,
                        start: start,
                        end: min(end, 1),
                        color: UsagePalette.color(for: category)
                    )
                )
            }
            cursor += sweep
        }
        return result
    }
}

struct RingSegment: Identifiable {
    var id: String
    var start: Double
    var end: Double
    var color: Color
}
