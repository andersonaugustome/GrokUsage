import SwiftUI

struct CategoryBreakdown: View {
    var categories: [UsageCategory]
    var totalUsed: Double
    var highlightedID: String?
    var expandedID: String?
    var interactive: Bool = false
    var showsShare: Bool = false
    var limit: Int? = nil
    var onHighlight: (String?) -> Void = { _ in }
    var onToggle: (String) -> Void = { _ in }

    private var rows: [UsageCategory] {
        guard let limit else { return categories }
        return Array(categories.prefix(limit))
    }

    private var overflow: Int {
        guard let limit else { return 0 }
        return max(0, categories.count - limit)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 2) {
            ForEach(rows) { category in
                row(category)
            }
            if overflow > 0 {
                Text("+\(overflow) more")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 8)
                    .padding(.top, 2)
            }
        }
    }

    @ViewBuilder
    private func row(_ category: UsageCategory) -> some View {
        let highlighted = highlightedID == category.id
        let expanded = expandedID == category.id || showsShare
        let content = VStack(alignment: .leading, spacing: 2) {
            HStack(spacing: 8) {
                Circle()
                    .fill(UsagePalette.color(for: category))
                    .frame(width: 8, height: 8)
                    .shadow(color: UsagePalette.color(for: category).opacity(highlighted ? 0.85 : 0), radius: 4)
                Text(category.name)
                    .font(.callout)
                    .lineLimit(1)
                Spacer(minLength: 8)
                Text(WeeklyUsage.formatPercent(category.percent))
                    .font(.callout.weight(.semibold))
                    .monospacedDigit()
            }
            if expanded {
                Text(shareText(category))
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.leading, 16)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .padding(.vertical, 4)
        .padding(.horizontal, 6)
        .background {
            RoundedRectangle(cornerRadius: 8, style: .continuous)
                .fill(Color.primary.opacity(highlighted ? 0.07 : 0))
        }
        .contentShape(Rectangle())

        if interactive {
            Button {
                withAnimation(.spring(response: 0.38, dampingFraction: 0.82)) {
                    onToggle(category.id)
                }
            } label: {
                content
            }
            .buttonStyle(.plain)
            .onHover { hovering in
                if hovering {
                    onHighlight(category.id)
                } else if highlightedID == category.id {
                    onHighlight(nil)
                }
            }
        } else {
            content
        }
    }

    private func shareText(_ category: UsageCategory) -> String {
        let share = totalUsed > 0 ? category.percent / totalUsed * 100 : 0
        return "\(WeeklyUsage.formatPercent(category.percent)) of weekly quota · \(WeeklyUsage.formatPercent(share)) of used"
    }
}

struct CategoryLegendGrid: View {
    var categories: [UsageCategory]
    var limit: Int = 6

    private var visible: [UsageCategory] { Array(categories.prefix(limit)) }
    private var overflow: Int { max(0, categories.count - visible.count) }
    private let columns = [
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8),
        GridItem(.flexible(), spacing: 8)
    ]

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            LazyVGrid(columns: columns, alignment: .leading, spacing: 4) {
                ForEach(visible) { category in
                    HStack(spacing: 4) {
                        Circle()
                            .fill(UsagePalette.color(for: category))
                            .frame(width: 6, height: 6)
                        Text(shortLabel(category.name))
                            .lineLimit(1)
                            .minimumScaleFactor(0.85)
                        Spacer(minLength: 2)
                        Text(WeeklyUsage.formatPercent(category.percent))
                            .monospacedDigit()
                    }
                    .font(.caption2)
                }
            }
            if overflow > 0 {
                Text("+\(overflow) more")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func shortLabel(_ name: String) -> String {
        switch name {
        case "Grok Build": "Build"
        case "Grok Bot": "Bot"
        case "Grok Voice", "Voice": "Voice"
        default: name
        }
    }
}
