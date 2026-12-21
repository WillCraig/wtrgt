import Foundation
import MetricKit
import UIKit
import WtrgtCore

/// Receives first-party MetricKit payloads and stores their JSON locally.
/// Nothing is uploaded; the Settings screen shares the file only when the
/// user taps Export diagnostics.
final class DiagnosticsCenter: NSObject, MXMetricManagerSubscriber, @unchecked Sendable {
    static let shared = DiagnosticsCenter()

    private let lock = NSLock()
    private var started = false

    private override init() {
        super.init()
    }

    func start() {
        lock.lock()
        defer { lock.unlock() }
        guard !started else { return }
        started = true
        MXMetricManager.shared.add(self)
    }

    func didReceive(_ payloads: [MXMetricPayload]) {
        for payload in payloads {
            let data = payload.jsonRepresentation()
            try? DiagnosticsFileStore.save(kind: "metric", json: data)
        }
    }

    func didReceive(_ payloads: [MXDiagnosticPayload]) {
        for payload in payloads {
            let data = payload.jsonRepresentation()
            try? DiagnosticsFileStore.save(kind: "diagnostic", json: data)
        }
    }

    var entries: [DiagnosticsEntry] {
        DiagnosticsFileStore.entries()
    }

    func exportFile() throws -> URL {
        let data = try DiagnosticsFileStore.combinedJSON()
        let name = "wtrgt-diagnostics-\(Self.stamp()).json"
        let url = FileManager.default.temporaryDirectory.appendingPathComponent(name)
        try data.write(to: url, options: .atomic)
        return url
    }

    func clear() {
        DiagnosticsFileStore.removeAll()
    }

    /// App version, build, OS, and device model, used to prefill feedback.
    var feedbackText: String {
        let info = Bundle.main.infoDictionary ?? [:]
        let version = info["CFBundleShortVersionString"] as? String ?? "unknown"
        let build = info["CFBundleVersion"] as? String ?? "unknown"
        let device = UIDevice.current
        return """
        wtrgt \(version) (\(build))
        \(device.systemName) \(device.systemVersion)
        \(Self.machineIdentifier()) (\(device.model))

        What happened?

        """
    }

    private static func stamp() -> String {
        let formatter = DateFormatter()
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyyMMdd-HHmmss"
        return formatter.string(from: .now)
    }

    private static func machineIdentifier() -> String {
        var systemInfo = utsname()
        uname(&systemInfo)
        return withUnsafeBytes(of: &systemInfo.machine) { buffer in
            let bytes = buffer.prefix { $0 != 0 }
            return String(decoding: bytes, as: UTF8.self)
        }
    }
}
