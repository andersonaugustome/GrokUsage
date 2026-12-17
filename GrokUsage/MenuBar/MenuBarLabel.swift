import SwiftUI

struct MenuBarLabel: View {
    @Environment(UsageViewModel.self) private var model
    @Environment(SettingsStore.self) private var settings

    var body: some View {
        HStack(spacing: 4) {
            switch settings.menuBarStyle {
            case .icon:
                sparkle
            case .iconAndPercent:
                sparkle
                Text(model.usage?.percentText ?? "—")
                    .font(.system(size: 12, weight: .semibold, design: .rounded))
                    .monospacedDigit()
            case .ring:
                SegmentedRing(
                    categories: model.usage?.categories ?? [],
                    trackTotal: model.usage?.trackTotal ?? 100,
                    lineWidth: 2.4,
                    glow: model.isRefreshing ? 0.9 : 0.35
                )
                .frame(width: 15, height: 15)
            }
        }
        .accessibilityLabel(accessibilityText)
    }

    private var sparkle: some View {
        Image(systemName: "sparkles")
            .font(.system(size: 13, weight: .semibold))
            .foregroundStyle(UsagePalette.irisLinear)
            .symbolEffect(.pulse, isActive: model.isRefreshing)
    }

    private var accessibilityText: String {
        if let usage = model.usage {
            return "Grok usage \(usage.percentText)"
        }
        return "Grok usage"
    }
}
