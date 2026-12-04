import Foundation

public extension Notification.Name {
    static let wtrgtOpenCapture = Notification.Name("com.willcraig.wtrgt.openCapture")
    static let wtrgtImportVideo = Notification.Name("com.willcraig.wtrgt.importVideo")
}

/// Launch requests written by App Intents. The app reads them on the next
/// scene update. Intents run in the app process when `openAppWhenRun` is set,
/// so the standard defaults suite is the app's own store.
public enum WtrgtLaunch {
    public static let captureFlagKey = "wtrgt.launchTab"
    public static let pendingVideoPathKey = "wtrgt.pendingVideoPath"
    public static let captureValue = "capture"

    public static func requestCapture() {
        UserDefaults.standard.set(captureValue, forKey: captureFlagKey)
        NotificationCenter.default.post(name: .wtrgtOpenCapture, object: nil)
    }

    public static func stageVideo(at url: URL) {
        UserDefaults.standard.set(url.path, forKey: pendingVideoPathKey)
        NotificationCenter.default.post(name: .wtrgtImportVideo, object: url)
    }

    public static func consumeCaptureRequest() -> Bool {
        guard UserDefaults.standard.string(forKey: captureFlagKey) == captureValue else {
            return false
        }
        UserDefaults.standard.removeObject(forKey: captureFlagKey)
        return true
    }

    public static func peekPendingVideo() -> URL? {
        guard let path = UserDefaults.standard.string(forKey: pendingVideoPathKey) else {
            return nil
        }
        return URL(fileURLWithPath: path)
    }

    public static func consumePendingVideo() -> URL? {
        guard let path = UserDefaults.standard.string(forKey: pendingVideoPathKey) else {
            return nil
        }
        UserDefaults.standard.removeObject(forKey: pendingVideoPathKey)
        return URL(fileURLWithPath: path)
    }
}
