import CoreSpotlight
import SwiftUI
import WtrgtKit

struct RootTabView: View {
    @Environment(LaunchRouter.self) private var router
    @Environment(\.modelContext) private var modelContext
    var persistenceFailed: Bool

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
        .overlay(alignment: .top) {
            if persistenceFailed {
                Text("Scans will not be kept after you leave wtrgt. The on-device store could not be opened.")
                    .font(.footnote)
                    .multilineTextAlignment(.center)
                    .padding(12)
                    .frame(maxWidth: 520)
                    .glassEffect(in: RoundedRectangle(cornerRadius: 16, style: .continuous))
                    .padding()
            }
        }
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
    }
}
