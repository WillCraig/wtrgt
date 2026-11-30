import CoreSpotlight
import Foundation
import UniformTypeIdentifiers

enum SpotlightIndexer {
    private static let domain = "com.willcraig.wtrgt.scans"

    static func index(_ scan: ScanRecord) {
        let attributes = CSSearchableItemAttributeSet(contentType: .text)
        attributes.title = scan.title
        attributes.contentDescription = scan.summaryText ?? String(scan.plainText.prefix(240))
        attributes.textContent = scan.plainText
        attributes.contentCreationDate = scan.createdAt
        let item = CSSearchableItem(
            uniqueIdentifier: scan.id.uuidString,
            domainIdentifier: domain,
            attributeSet: attributes
        )
        CSSearchableIndex.default().indexSearchableItems([item]) { _ in }
    }

    static func remove(_ id: UUID) {
        CSSearchableIndex.default().deleteSearchableItems(withIdentifiers: [id.uuidString]) { _ in }
    }
}
