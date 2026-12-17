import SwiftUI
import WidgetKit

@main
struct GrokUsageWidgetBundle: WidgetBundle {
    var body: some Widget {
        GrokUsageWidget()
    }
}

struct GrokUsageWidget: Widget {
    private static let kind = "com.grokusage.weekly"

    var body: some WidgetConfiguration {
        StaticConfiguration(kind: Self.kind, provider: UsageTimelineProvider()) { entry in
            UsageWidgetView(entry: entry)
                .containerBackground(.ultraThinMaterial, for: .widget)
        }
        .configurationDisplayName("Grok Usage")
        .description("Weekly included usage across Imagine, Grok, chat, and voice.")
        .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
    }
}
