import SwiftUI

struct PercentReadout: View {
    var value: Double
    var numberSize: CGFloat
    var caption: String?
    var alignment: HorizontalAlignment = .leading

    var body: some View {
        VStack(alignment: alignment, spacing: 0) {
            HStack(alignment: .firstTextBaseline, spacing: 1) {
                Text(WeeklyUsage.formatPercent(value, includeSymbol: false))
                    .font(.system(size: numberSize, weight: .semibold, design: .rounded))
                    .monospacedDigit()
                    .contentTransition(.numericText(value: value))
                Text("%")
                    .font(.system(size: numberSize * 0.46, weight: .semibold, design: .rounded))
                    .foregroundStyle(.secondary)
            }
            if let caption {
                Text(caption)
                    .font(.system(size: max(12, numberSize * 0.28), weight: .medium, design: .rounded))
                    .foregroundStyle(.secondary)
            }
        }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(WeeklyUsage.formatPercent(value)) used")
    }
}
