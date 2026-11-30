import Foundation
import Observation
import WtrgtKit

@MainActor
@Observable
final class LaunchRouter {
    static let shared = LaunchRouter()

    var tab: AppTab = .library
    var pendingVideoURL: URL?
    var spotlightScanID: UUID?

    private init() {}

    func openCapture() {
        tab = .capture
    }

    func consumeLaunchRequests() {
        if WtrgtLaunch.consumeCaptureRequest() {
            tab = .capture
        }
        if let url = WtrgtLaunch.consumePendingVideo() {
            pendingVideoURL = url
            tab = .library
        }
    }
}

enum AppTab: String, Hashable {
    case library
    case capture
    case search
}
