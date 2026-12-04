import Foundation

public enum BackgroundTaskPolicy {
    public static let continuedIdentifier = "com.willcraig.wtrgt.continued"
    public static let finishScanIdentifier = "com.willcraig.wtrgt.finish-scan"

    public static let permittedIdentifiers: [String] = [
        continuedIdentifier,
        finishScanIdentifier,
    ]

    public static func isValidPermittedIdentifier(_ identifier: String) -> Bool {
        guard !identifier.isEmpty,
              !identifier.contains("*"),
              identifier.rangeOfCharacter(from: .whitespacesAndNewlines) == nil
        else {
            return false
        }
        let segments = identifier.split(separator: ".", omittingEmptySubsequences: false)
        return segments.count >= 2 && segments.allSatisfy { !$0.isEmpty }
    }
}

public struct ProcessingActivityTracker<Activity>: Sendable where Activity: Sendable {
    private struct Entry: Sendable {
        var activity: Activity
        var lastFraction: Double
    }

    private var entries: [UUID: Entry] = [:]

    public init() {}

    public var activeIDs: Set<UUID> {
        Set(entries.keys)
    }

    public mutating func start(_ activity: Activity, for id: UUID) {
        entries[id] = Entry(activity: activity, lastFraction: 0)
    }

    public mutating func recordProgress(_ fraction: Double, for id: UUID) -> Activity? {
        guard var entry = entries[id] else { return nil }
        entry.lastFraction = min(1, max(0, fraction))
        entries[id] = entry
        return entry.activity
    }

    public mutating func end(
        for id: UUID,
        finalFraction: Double? = nil
    ) -> (activity: Activity, fraction: Double)? {
        guard let entry = entries.removeValue(forKey: id) else { return nil }
        let fraction = finalFraction.map { min(1, max(0, $0)) } ?? entry.lastFraction
        return (entry.activity, fraction)
    }
}
