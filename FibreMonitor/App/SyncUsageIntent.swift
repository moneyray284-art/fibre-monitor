import AppIntents
import Foundation

@available(iOS 16.0, *)
struct SyncRouterUsageIntent: AppIntent {
    static var title: LocalizedStringResource = "Sync Router Usage"
    static var description = IntentDescription(
        "Reads your router's latest 64-bit data counters in the background and updates today's usage."
    )
    static var openAppWhenRun: Bool = false

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let outcome = await LinkWaveBackgroundRefresh.syncUsageSnapshot()
        return .result(dialog: IntentDialog(stringLiteral: outcome.dialogText))
    }
}

@available(iOS 16.0, *)
struct LinkWaveShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: SyncRouterUsageIntent(),
            phrases: [
                "Sync router usage in \(.applicationName)",
                "Update daily usage in \(.applicationName)",
            ],
            shortTitle: "Sync Router Usage",
            systemImageName: "arrow.clockwise"
        )
    }
}
