import CoreSpotlight
import SwiftData
import SwiftUI
import WtrgtKit

struct RootTabView: View {
    @Environment(LaunchRouter.self) private var router
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        @Bindable var router = router
        TabView(selection: $router.tab) {
            Tab("Library", systemImage: "rectangle.stack", value: AppTab.library) {
                LibraryView(mode: .browse)
            }

            Tab("Capture", systemImage: "viewfinder", value: AppTab.capture) {
                CaptureView()
            }

            Tab("Search", systemImage: "magnifyingglass", value: AppTab.search, role: .search) {
                LibraryView(mode: .search)
            }
        }
        // Scoped to the Capture tab: a preferredColorScheme set inside the tab leaks to every tab once visited.
        .preferredColorScheme(router.tab == .capture ? .dark : nil)
        .task {
            router.consumeLaunchRequests()
            UITestSeeding.seedIfRequested(in: modelContext)
        }
        .onReceive(NotificationCenter.default.publisher(for: .wtrgtOpenCapture)) { _ in
            router.openCapture()
            router.consumeLaunchRequests()
        }
        .onReceive(NotificationCenter.default.publisher(for: .wtrgtImportVideo)) { _ in
            router.consumeLaunchRequests()
        }
        .onChange(of: router.pendingVideoURL) { _, url in
            guard let url else { return }
            router.pendingVideoURL = nil
            ProcessingCoordinator.shared.importVideo(at: url, source: ScanSource.files.rawValue)
        }
        .onContinueUserActivity(CSSearchableItemActionType) { activity in
            guard let identifier = activity.userInfo?[CSSearchableItemActivityIdentifier] as? String,
                  let id = UUID(uuidString: identifier) else { return }
            router.tab = .library
            router.spotlightScanID = id
        }
        .background(SceneSizeConfigurator().frame(width: 0, height: 0).accessibilityHidden(true))
    }
}
