// Apple SDK target. Not compiled in the authoring environment.
import SwiftData
import SwiftUI
import WtrgtKit

@main
struct WtrgtApp: App {
    private let container: ModelContainer
    private let persistenceFailed: Bool

    init() {
        let opened: (ModelContainer, Bool)
        do {
            opened = (try ModelContainer(for: ScanRecord.self), false)
        } catch {
            do {
                let memory = try ModelContainer(
                    for: ScanRecord.self,
                    configurations: ModelConfiguration(isStoredInMemoryOnly: true)
                )
                opened = (memory, true)
            } catch {
                fatalError("Unable to open the scan store: \(error)")
            }
        }
        container = opened.0
        persistenceFailed = opened.1
        ProcessingCoordinator.shared.configure(container)
    }

    var body: some Scene {
        WindowGroup {
            RootTabView(persistenceFailed: persistenceFailed)
                .modelContainer(container)
                .environment(LaunchRouter.shared)
        }
    }
}
