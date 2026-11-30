import AppIntents
import WtrgtKit

struct WtrgtShortcuts: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: ScanTextFromVideoIntent(),
            phrases: [
                "Scan text from video in \(.applicationName)",
                "Extract text with \(.applicationName)",
            ],
            shortTitle: "Scan text from video",
            systemImageName: "text.viewfinder"
        )
        AppShortcut(
            intent: StartCaptureIntent(),
            phrases: [
                "Start capture in \(.applicationName)",
            ],
            shortTitle: "Start capture",
            systemImageName: "record.circle"
        )
    }
}
