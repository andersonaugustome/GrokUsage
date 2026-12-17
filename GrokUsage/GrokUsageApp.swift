import SwiftUI

@main
struct GrokUsageApp: App {
    @State private var model = UsageViewModel()
    @State private var settings = SettingsStore()

    var body: some Scene {
        MenuBarExtra {
            PopoverView()
                .environment(model)
                .environment(settings)
        } label: {
            MenuBarLabel()
                .environment(model)
                .environment(settings)
        }
        .menuBarExtraStyle(.window)

        Settings {
            SettingsView()
                .environment(model)
                .environment(settings)
        }
        .windowResizability(.contentSize)
    }
}
