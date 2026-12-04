// Apple SDK target. Not compiled in the authoring environment.
import Foundation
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
                .modifier(SizeClassOverride(horizontal: testHorizontalSizeClass))
        }
        .commands {
            CommandMenu("Navigate") {
                Button("Library") {
                    LaunchRouter.shared.tab = .library
                }
                .keyboardShortcut("1", modifiers: .command)

                Button("Capture") {
                    LaunchRouter.shared.tab = .capture
                }
                .keyboardShortcut("2", modifiers: .command)

                Button("Search") {
                    LaunchRouter.shared.tab = .search
                }
                .keyboardShortcut("3", modifiers: .command)
            }
        }
    }

    private var testHorizontalSizeClass: UserInterfaceSizeClass? {
        let arguments = ProcessInfo.processInfo.arguments
        if arguments.contains(UITestFixtures.compactSizeClassArgument) {
            return .compact
        }
        if arguments.contains(UITestFixtures.regularSizeClassArgument) {
            return .regular
        }
        return nil
    }
}

private struct SizeClassOverride: ViewModifier {
    var horizontal: UserInterfaceSizeClass?

    @ViewBuilder
    func body(content: Content) -> some View {
        if let horizontal {
            content.environment(\.horizontalSizeClass, horizontal)
        } else {
            content
        }
    }
}
