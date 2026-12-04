// Apple SDK target. Not compiled in the authoring environment.
import Observation
import SwiftData
import SwiftUI
import WtrgtCore
import WtrgtKit

@MainActor
@Observable
final class ScanStoreController {
    private(set) var container: ModelContainer?
    private(set) var failureMessage: String?

    init() {
        open()
    }

    func open() {
        ScanFiles.excludeScansDirectoryFromBackup()
        let schema = Schema(versionedSchema: ScanSchemaV1.self)
        let configuration = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        let outcome = StoreRecovery.attemptOpen {
            try ModelContainer(
                for: schema,
                migrationPlan: ScanMigrationPlan.self,
                configurations: [configuration]
            )
        }
        apply(outcome)
    }

    func resetAndReopen() {
        ScanFiles.excludeScansDirectoryFromBackup()
        let schema = Schema(versionedSchema: ScanSchemaV1.self)
        let configuration = ModelConfiguration(schema: schema, cloudKitDatabase: .none)
        let outcome = StoreRecovery.resetAndReopen(storeURL: configuration.url) {
            try ModelContainer(
                for: schema,
                migrationPlan: ScanMigrationPlan.self,
                configurations: [configuration]
            )
        }
        apply(outcome)
    }

    private func apply(_ outcome: StoreOpenOutcome<ModelContainer>) {
        switch outcome {
        case .ready(let opened):
            container = opened
            failureMessage = nil
            ProcessingCoordinator.shared.configure(opened)
        case .failed(let message):
            container = nil
            failureMessage = message
        }
    }
}

@main
struct WtrgtApp: App {
    @State private var store = ScanStoreController()

    var body: some Scene {
        WindowGroup {
            if let container = store.container {
                RootTabView()
                    .modelContainer(container)
                    .environment(LaunchRouter.shared)
            } else {
                PersistenceRecoveryView(
                    errorMessage: store.failureMessage ?? "The on-device scan store could not be opened.",
                    onRetry: { store.open() },
                    onReset: { store.resetAndReopen() }
                )
            }
        }
    }
}
