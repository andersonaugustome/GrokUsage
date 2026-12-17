import AppKit
import SwiftUI

private enum PopoverTab: String, CaseIterable, Identifiable {
    case usage
    case details

    var id: String { rawValue }

    var title: String {
        switch self {
        case .usage: "Usage"
        case .details: "Details"
        }
    }
}

struct PopoverView: View {
    @Environment(UsageViewModel.self) private var model
    @Environment(\.openSettings) private var openSettings
    @State private var tab: PopoverTab = .usage
    @State private var highlightedID: String?
    @State private var expandedID: String?

    var body: some View {
        TimelineView(.periodic(from: .now, by: 60)) { context in
            panel(now: context.date)
        }
        .padding(10)
        .background(WindowClearer())
        .task {
            UsageRefreshService.migrateToLiveOnly()
            await model.refresh()
        }
    }

    private func panel(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 14) {
            header
            if let usage = model.usage {
                Picker("Section", selection: tabBinding) {
                    ForEach(PopoverTab.allCases) { section in
                        Text(section.title).tag(section)
                    }
                }
                .pickerStyle(.segmented)
                .labelsHidden()

                Group {
                    switch tab {
                    case .usage:
                        usageTab(usage, now: now)
                    case .details:
                        detailsTab(usage, now: now)
                    }
                }
            } else {
                UsageEmptyState(message: model.statusMessage ?? "No usage yet.")
                    .frame(height: 180)
            }
            footer(now: now)
        }
        .padding(16)
        .frame(width: 368)
        .liquidGlassPanel(cornerRadius: 26, pulseToken: model.pulseToken)
        .animation(.spring(response: 0.45, dampingFraction: 0.84), value: model.usage?.totalPercentUsed)
        .animation(.spring(response: 0.42, dampingFraction: 0.84), value: tab)
        .animation(.spring(response: 0.35, dampingFraction: 0.78), value: highlightedID)
        .animation(.spring(response: 0.38, dampingFraction: 0.82), value: expandedID)
    }

    private var tabBinding: Binding<PopoverTab> {
        Binding(
            get: { tab },
            set: { newValue in
                withAnimation(.spring(response: 0.42, dampingFraction: 0.84)) {
                    tab = newValue
                }
            }
        )
    }

    private var header: some View {
        HStack(alignment: .center, spacing: 12) {
            VStack(alignment: .leading, spacing: 2) {
                Text(model.usage?.planName ?? "Grok")
                    .font(.headline)
                Text(model.usage?.renewalLine() ?? "Weekly included usage")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer(minLength: 8)
            headerButtons
        }
    }

    @ViewBuilder
    private var headerButtons: some View {
        if #available(macOS 26, *) {
            GlassEffectContainer(spacing: 8) {
                buttonRow
            }
        } else {
            buttonRow
        }
    }

    private var buttonRow: some View {
        HStack(spacing: 8) {
            GlassIconButton(accessibilityLabel: "Refresh", shortcut: "r", action: refresh) {
                RefreshGlyph(isRefreshing: model.isRefreshing, showsSuccess: model.showsSuccess)
            }
            GlassIconButton(accessibilityLabel: "Settings", action: showSettings) {
                Image(systemName: "gearshape")
                    .font(.system(size: 13, weight: .semibold))
            }
        }
    }

    private func usageTab(_ usage: WeeklyUsage, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            PercentReadout(value: usage.totalPercentUsed, numberSize: 52, caption: "used")
            VStack(alignment: .leading, spacing: 2) {
                Text("Weekly included usage")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                Text(usage.resetSummary(at: now))
                    .font(.footnote)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            SegmentedUsageBar(
                categories: usage.categories,
                trackTotal: usage.trackTotal,
                highlightedID: highlightedID,
                interactive: true,
                onHighlight: { highlightedID = $0 }
            )
            categoryList(usage, showsShare: false)
        }
        .transition(.opacity.combined(with: .offset(y: 6)))
    }

    private func detailsTab(_ usage: WeeklyUsage, now: Date) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            detailRow("Plan", usage.planName)
            detailRow("Renewal", usage.renewalLine())
            detailRow("Local reset", usage.resetLocalLine())
            detailRow("UTC reset", usage.resetUTCLine())
            detailRow("Countdown", "Resets in \(usage.countdown(at: now))")
            categoryList(usage, showsShare: true)
        }
        .transition(.opacity.combined(with: .offset(y: 6)))
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(title)
                .font(.caption)
                .foregroundStyle(.secondary)
            Spacer(minLength: 12)
            Text(value)
                .font(.callout)
                .monospacedDigit()
                .multilineTextAlignment(.trailing)
        }
    }

    @ViewBuilder
    private func categoryList(_ usage: WeeklyUsage, showsShare: Bool) -> some View {
        let list = CategoryBreakdown(
            categories: usage.categories,
            totalUsed: usage.totalPercentUsed,
            highlightedID: highlightedID,
            expandedID: expandedID,
            interactive: true,
            showsShare: showsShare,
            onHighlight: { highlightedID = $0 },
            onToggle: { id in
                expandedID = expandedID == id ? nil : id
            }
        )
        if usage.categories.count > 8 {
            ScrollView { list }
                .frame(height: 280)
        } else {
            list
        }
    }

    private func footer(now: Date) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 6) {
                Circle()
                    .fill(UsagePalette.statusColor(for: model.phase))
                    .frame(width: 6, height: 6)
                Text(model.footer(at: now))
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .monospacedDigit()
            }
            if let message = model.statusMessage, model.phase != .live {
                Text(message)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
    }

    private func refresh() {
        Task { await model.refresh() }
    }

    private func showSettings() {
        // Menu-bar agents (LSUIElement) need a regular activation policy or Settings never appears.
        NSApp.setActivationPolicy(.regular)
        NSApp.activate(ignoringOtherApps: true)
        openSettings()
        MenuBarSettingsPresenter.armAccessoryRestore()
    }
}

/// Briefly promotes the agent to a regular app so Settings can front, then restores LSUIElement behavior.
@MainActor
private enum MenuBarSettingsPresenter {
    private static var closeObserver: NSObjectProtocol?

    static func armAccessoryRestore() {
        if let closeObserver {
            NotificationCenter.default.removeObserver(closeObserver)
            self.closeObserver = nil
        }

        closeObserver = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification,
            object: nil,
            queue: .main
        ) { note in
            guard let window = note.object as? NSWindow, isSettingsWindow(window) else { return }
            Task { @MainActor in
                if let closeObserver {
                    NotificationCenter.default.removeObserver(closeObserver)
                    self.closeObserver = nil
                }
                NSApp.setActivationPolicy(.accessory)
            }
        }
    }

    private static func isSettingsWindow(_ window: NSWindow) -> Bool {
        if window.frameAutosaveName == "com_apple_SwiftUI_Settings_window" { return true }
        let title = window.title.lowercased()
        return title.contains("settings") || title.contains("preferences")
    }
}

private struct RefreshGlyph: View {
    var isRefreshing: Bool
    var showsSuccess: Bool

    var body: some View {
        Group {
            if showsSuccess && !isRefreshing {
                Image(systemName: "checkmark")
            } else if isRefreshing {
                // TimelineView is removed when refresh ends, so the spin cannot stick.
                TimelineView(.animation(minimumInterval: 1.0 / 30.0)) { context in
                    Image(systemName: "arrow.clockwise")
                        .rotationEffect(
                            .degrees(context.date.timeIntervalSinceReferenceDate.truncatingRemainder(dividingBy: 0.7) / 0.7 * 360)
                        )
                }
            } else {
                Image(systemName: "arrow.clockwise")
            }
        }
        .font(.system(size: 13, weight: .semibold))
        .frame(width: 16, height: 16)
    }
}

#Preview("Popover · Light") {
    PopoverView()
        .environment(UsageViewModel(preview: .sample()))
        .environment(SettingsStore(persists: false))
        .preferredColorScheme(.light)
}

#Preview("Popover · Dark") {
    PopoverView()
        .environment(UsageViewModel(preview: .sample()))
        .environment(SettingsStore(persists: false))
        .preferredColorScheme(.dark)
}
