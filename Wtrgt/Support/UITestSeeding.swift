import Foundation
import SwiftData
import WtrgtKit

enum UITestSeeding {
    static func seedIfRequested(in context: ModelContext) {
        guard ProcessInfo.processInfo.arguments.contains(UITestFixtures.seedArgument) else { return }
        delete(UITestFixtures.invoiceID, in: context)
        delete(UITestFixtures.notesID, in: context)
        context.insert(
            ScanRecord(
                id: UITestFixtures.invoiceID,
                title: UITestFixtures.invoiceTitle,
                plainText: UITestFixtures.invoiceBody,
                sourceRaw: ScanSource.files.rawValue,
                statusRaw: ScanStatus.ready.rawValue
            )
        )
        context.insert(
            ScanRecord(
                id: UITestFixtures.notesID,
                title: UITestFixtures.notesTitle,
                createdAt: Date().addingTimeInterval(-3600),
                plainText: UITestFixtures.notesBody,
                sourceRaw: ScanSource.camera.rawValue,
                statusRaw: ScanStatus.ready.rawValue
            )
        )
        try? context.save()
    }

    private static func delete(_ id: UUID, in context: ModelContext) {
        let identifier = id
        let descriptor = FetchDescriptor<ScanRecord>(predicate: #Predicate { $0.id == identifier })
        let existing = (try? context.fetch(descriptor)) ?? []
        existing.forEach(context.delete)
    }
}
