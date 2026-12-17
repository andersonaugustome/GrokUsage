import SwiftUI

struct SegmentedUsageBar: View {
    var categories: [UsageCategory]
    var trackTotal: Double = 100
    var highlightedID: String?
    var interactive: Bool = false
    var onHighlight: (String?) -> Void = { _ in }

    var body: some View {
        GeometryReader { geometry in
            let pieces = layout(width: geometry.size.width)
            ZStack(alignment: .leading) {
                ForEach(pieces) { piece in
                    Capsule()
                        .fill(fill(for: piece))
                        .frame(
                            width: max(piece.width, 0),
                            height: piece.categoryID != nil && highlightedID == piece.categoryID ? 14 : 10
                        )
                        .offset(x: piece.x)
                        .opacity(opacity(for: piece))
                }
            }
            .frame(maxHeight: .infinity, alignment: .center)
            .animation(.spring(response: 0.34, dampingFraction: 0.74), value: highlightedID)
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                guard interactive else { return }
                let next = highlightedID(at: phase, pieces: pieces)
                if next != highlightedID {
                    onHighlight(next)
                }
            }
        }
        .frame(height: 18)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(accessibilityText)
    }

    private var accessibilityText: String {
        let parts = categories.map { "\($0.name) \(WeeklyUsage.formatPercent($0.percent))" }
        return "Weekly usage. " + parts.joined(separator: ", ")
    }

    private func highlightedID(at phase: HoverPhase, pieces: [BarPiece]) -> String? {
        switch phase {
        case .active(let location):
            return pieces.first { piece in
                guard piece.categoryID != nil else { return false }
                return location.x >= piece.x && location.x <= piece.x + piece.width
            }?.categoryID
        case .ended:
            return nil
        }
    }

    private func opacity(for piece: BarPiece) -> Double {
        guard let id = piece.categoryID, let highlightedID else { return 1 }
        return highlightedID == id ? 1 : 0.34
    }

    private func fill(for piece: BarPiece) -> AnyShapeStyle {
        guard let color = piece.color else {
            return AnyShapeStyle(Color.primary.opacity(0.10))
        }
        return AnyShapeStyle(
            LinearGradient(
                colors: [color, color.opacity(0.78)],
                startPoint: .top,
                endPoint: .bottom
            )
        )
    }

    private func layout(width: CGFloat) -> [BarPiece] {
        let active = categories.filter { $0.percent > 0.05 }
        let used = active.reduce(0) { $0 + $1.percent }
        let unused = max(0, trackTotal - used)
        var weights: [(id: String?, weight: Double, color: Color?)] = active.map {
            ($0.id, $0.percent, UsagePalette.color(for: $0))
        }
        if unused > 0.4 {
            weights.append((nil, unused, nil))
        }
        guard !weights.isEmpty, width > 1 else { return [] }

        let gap: CGFloat = 3
        let minimum: CGFloat = 6
        let usable = max(0, width - gap * CGFloat(max(weights.count - 1, 0)))
        let totalWeight = weights.reduce(0) { $0 + $1.weight }
        guard totalWeight > 0, usable > 0 else { return [] }

        var widths = weights.map { item -> CGFloat in
            let natural = usable * CGFloat(item.weight / totalWeight)
            return item.id == nil ? natural : max(minimum, natural)
        }
        let sum = widths.reduce(0, +)
        if sum > usable {
            let scale = usable / sum
            widths = widths.map { $0 * scale }
        }

        var cursor: CGFloat = 0
        return weights.enumerated().map { index, item in
            let piece = BarPiece(
                id: item.id ?? "unused",
                categoryID: item.id,
                x: cursor,
                width: widths[index],
                color: item.color
            )
            cursor += widths[index] + gap
            return piece
        }
    }
}

private struct BarPiece: Identifiable {
    var id: String
    var categoryID: String?
    var x: CGFloat
    var width: CGFloat
    var color: Color?
}
