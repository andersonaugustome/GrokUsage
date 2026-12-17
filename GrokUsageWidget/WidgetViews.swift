import SwiftUI
import WidgetKit

struct UsageWidgetView: View {
    var entry: UsageEntry
    var familyOverride: WidgetFamily?
    @Environment(\.widgetFamily) private var widgetFamily

    private var family: WidgetFamily { familyOverride ?? widgetFamily }
    private var inWidgetChrome: Bool { familyOverride == nil }

    var body: some View {
        Group {
            if let usage = entry.usage {
                switch family {
                case .systemSmall:
                    SmallUsageWidget(entry: entry, usage: usage)
                case .systemLarge:
                    LargeUsageWidget(entry: entry, usage: usage)
                default:
                    MediumUsageWidget(entry: entry, usage: usage)
                }
            } else {
                UsageEmptyState(message: entry.message ?? "No usage yet.")
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
        // WidgetKit already supplies container chrome; extra rims read as a double border.
        .overlay {
            if !inWidgetChrome {
                SpecularBorder(cornerRadius: 22, lineWidth: 0.55)
            }
        }
    }
}

private struct SmallUsageWidget: View {
    var entry: UsageEntry
    var usage: WeeklyUsage

    var body: some View {
        ZStack {
            SegmentedRing(
                categories: usage.categories,
                trackTotal: usage.trackTotal,
                lineWidth: 8,
                glow: entry.isRefreshing ? 0.95 : 0.62
            )
            .padding(8)
            VStack(spacing: 1) {
                PercentReadout(
                    value: usage.totalPercentUsed,
                    numberSize: 26,
                    caption: nil,
                    alignment: .center
                )
                Text(usage.countdown(at: entry.date))
                    .font(.caption2.weight(.medium))
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
        }
        .accessibilityElement(children: .combine)
        .accessibilityLabel("\(usage.percentText) used. Resets in \(usage.countdown(at: entry.date)).")
    }
}

private struct MediumUsageWidget: View {
    var entry: UsageEntry
    var usage: WeeklyUsage

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                PercentReadout(value: usage.totalPercentUsed, numberSize: 32, caption: "used")
                Spacer(minLength: 8)
                VStack(alignment: .trailing, spacing: 2) {
                    Text(usage.planName)
                        .font(.headline)
                        .lineLimit(1)
                    Text("in \(usage.countdown(at: entry.date))")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .monospacedDigit()
                }
            }
            Text("Weekly included usage")
                .font(.caption)
                .foregroundStyle(.secondary)
            SegmentedUsageBar(categories: usage.categories, trackTotal: usage.trackTotal)
            CategoryLegendGrid(categories: usage.categories)
            Text("Resets \(usage.resetLocalLine())")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
    }
}

private struct LargeUsageWidget: View {
    var entry: UsageEntry
    var usage: WeeklyUsage

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                VStack(alignment: .leading, spacing: 2) {
                    Text(usage.planName)
                        .font(.headline)
                    Text(usage.renewalLine())
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer(minLength: 8)
                Button(intent: RefreshUsageIntent()) {
                    Image(systemName: entry.isRefreshing ? "hourglass" : "arrow.clockwise")
                        .font(.system(size: 13, weight: .semibold))
                        .frame(width: 16, height: 16)
                }
                .buttonStyle(.plain)
                .accessibilityLabel("Refresh")
            }
            PercentReadout(value: usage.totalPercentUsed, numberSize: 40, caption: "used")
            Text("Weekly included usage")
                .font(.subheadline)
                .foregroundStyle(.secondary)
            Text(usage.resetSummary(at: entry.date))
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
            SegmentedUsageBar(categories: usage.categories, trackTotal: usage.trackTotal)
            CategoryBreakdown(
                categories: usage.categories,
                totalUsed: usage.totalPercentUsed,
                showsShare: true,
                limit: 8
            )
            Spacer(minLength: 0)
            Text(entry.phase.label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
    }
}

#Preview(as: .systemSmall) {
    GrokUsageWidget()
} timeline: {
    UsageEntry.sample
}

#Preview(as: .systemMedium) {
    GrokUsageWidget()
} timeline: {
    UsageEntry.sample
}

#Preview(as: .systemLarge) {
    GrokUsageWidget()
} timeline: {
    UsageEntry.sample
}

#Preview("Small · Light") {
    WidgetPreviewFrame(family: .systemSmall, scheme: .light)
}

#Preview("Small · Dark") {
    WidgetPreviewFrame(family: .systemSmall, scheme: .dark)
}

#Preview("Medium · Light") {
    WidgetPreviewFrame(family: .systemMedium, scheme: .light)
}

#Preview("Medium · Dark") {
    WidgetPreviewFrame(family: .systemMedium, scheme: .dark)
}

#Preview("Large · Light") {
    WidgetPreviewFrame(family: .systemLarge, scheme: .light)
}

#Preview("Large · Dark") {
    WidgetPreviewFrame(family: .systemLarge, scheme: .dark)
}

private struct WidgetPreviewFrame: View {
    var family: WidgetFamily
    var scheme: ColorScheme

    var body: some View {
        UsageWidgetView(entry: .sample, familyOverride: family)
            .containerBackground(.ultraThinMaterial, for: .widget)
            .frame(width: width, height: height)
            .preferredColorScheme(scheme)
    }

    private var width: CGFloat {
        family == .systemSmall ? 170 : 360
    }

    private var height: CGFloat {
        switch family {
        case .systemSmall, .systemMedium: 170
        default: 376
        }
    }
}
