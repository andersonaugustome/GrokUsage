import AppKit
import SwiftUI

struct SettingsView: View {
    @Environment(UsageViewModel.self) private var model
    @Environment(SettingsStore.self) private var settings
    @State private var bearer = ""
    @State private var sessionNote: String?

    var body: some View {
        @Bindable var settings = settings
        VStack(alignment: .leading, spacing: 0) {
            header
            Form {
                Section("Refresh") {
                    Picker("Interval", selection: $settings.refreshMinutes) {
                        Text("5 minutes").tag(5)
                        Text("15 minutes").tag(15)
                        Text("30 minutes").tag(30)
                        Text("1 hour").tag(60)
                    }
                    .onChange(of: settings.refreshMinutes) { _, _ in settings.commit() }
                }

                Section("Menu Bar") {
                    Picker("Item", selection: $settings.menuBarStyle) {
                        ForEach(MenuBarStyle.allCases) { style in
                            Text(style.title).tag(style)
                        }
                    }
                    .pickerStyle(.radioGroup)
                    .onChange(of: settings.menuBarStyle) { _, _ in settings.commit() }
                }

                Section {
                    Toggle("Launch at login", isOn: $settings.launchAtLogin)
                        .onChange(of: settings.launchAtLogin) { _, newValue in
                            settings.setLaunchAtLogin(newValue)
                        }
                } footer: {
                    if let message = settings.launchStatusMessage {
                        Text(message)
                    } else {
                        Text("Opens GrokUsage when you sign in to this Mac.")
                    }
                }

                Section {
                    Toggle("Usage alerts", isOn: $settings.alertsEnabled)
                        .onChange(of: settings.alertsEnabled) { _, enabled in
                            if enabled { settings.requestNotifications() }
                            settings.commit()
                        }
                    Stepper(value: $settings.warnThreshold, in: 50...98, step: 1) {
                        Text("Warn at \(Int(settings.warnThreshold))%")
                    }
                    .disabled(!settings.alertsEnabled)
                    .onChange(of: settings.warnThreshold) { _, _ in settings.commit() }
                    Stepper(value: $settings.criticalThreshold, in: 51...99, step: 1) {
                        Text("Critical at \(Int(settings.criticalThreshold))%")
                    }
                    .disabled(!settings.alertsEnabled)
                    .onChange(of: settings.criticalThreshold) { _, _ in settings.commit() }
                } header: {
                    Text("Alerts")
                } footer: {
                    Text(settings.notificationStatus ?? "Local notifications when weekly usage crosses a threshold.")
                }

                Section {
                    SecureField("Bearer token", text: $bearer, prompt: Text("Optional override — leave empty if using grok login"))
                        .textFieldStyle(.roundedBorder)

                    HStack {
                        Button("Copy `grok login`") {
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString("grok login", forType: .string)
                            sessionNote = "Copied. Run it in Terminal, then Refresh Now."
                        }
                        Button("Save Token") {
                            let ok = SessionStore.saveBearer(bearer)
                            sessionNote = ok
                                ? (bearer.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                                    ? "Bearer removed from Keychain."
                                    : "Bearer saved. Click Refresh Now.")
                                : "Could not write the bearer to the Keychain."
                        }
                        Button("Clear Token") { clearSession() }
                        Spacer()
                        Button("Refresh Now") {
                            UsageRefreshService.migrateToLiveOnly()
                            sessionNote = GrokCLIAuth.statusLine()
                            Task { await model.refresh() }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                } header: {
                    Text("Grok account")
                } footer: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(sessionNote ?? GrokCLIAuth.statusLine())
                        Text(sharingSummary)
                        Text("Auth normally comes from ~/.grok/auth.json after `grok login` — no Keychain prompt. Only use Save Token for a manual override.")
                    }
                }

                Section {
                    Button("Quit GrokUsage", role: .destructive) {
                        NSApplication.shared.terminate(nil)
                    }
                }
            }
            .formStyle(.grouped)
        }
        .frame(width: 560)
        .frame(minHeight: 640)
        .onAppear {
            UsageRefreshService.migrateToLiveOnly()
            settings.dataSource = .live
            settings.endpointURL = ""
            settings.commit()
            bearer = SessionStore.loadBearer() ?? ""
            sessionNote = GrokCLIAuth.statusLine()
        }
    }

    private var header: some View {
        HStack(spacing: 12) {
            SegmentedRing(
                categories: model.usage?.categories ?? UsageCategory.sample,
                trackTotal: model.usage?.trackTotal ?? 100,
                lineWidth: 4,
                glow: 0.55
            )
            .frame(width: 36, height: 36)
            VStack(alignment: .leading, spacing: 2) {
                Text("GrokUsage")
                    .font(.title2.weight(.semibold))
                Text("Weekly included usage")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }
            Spacer()
        }
        .padding(.horizontal, 20)
        .padding(.top, 16)
    }

    private var sharingSummary: String {
        if AppGroup.isSharingAvailable {
            return "App Group \(AppGroup.identifier) is active."
        }
        return "App Group \(AppGroup.identifier) is not available yet. Widgets will not share data until the capability is signed."
    }

    private func clearSession() {
        SessionStore.clear()
        CredentialCache.clear()
        bearer = ""
        sessionNote = GrokCLIAuth.statusLine()
    }
}
