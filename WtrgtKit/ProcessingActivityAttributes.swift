import ActivityKit
import Foundation

public struct ProcessingActivityAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable, Sendable {
        public var fraction: Double
        public var statusLine: String

        public init(fraction: Double, statusLine: String) {
            self.fraction = fraction
            self.statusLine = statusLine
        }
    }

    public var title: String
    public var scanID: String

    public init(title: String, scanID: String) {
        self.title = title
        self.scanID = scanID
    }
}
