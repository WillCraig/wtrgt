import CoreGraphics
import Foundation
import ImageIO
import SwiftData
import UniformTypeIdentifiers
import WtrgtCore

enum ScanSource: String, Codable, Sendable {
    case camera
    case photos
    case files

    var label: String {
        switch self {
        case .camera:
            return "Camera"
        case .photos:
            return "Photos"
        case .files:
            return "Files"
        }
    }
}

enum ScanStatus: String, Codable, Sendable {
    case processing
    case ready
    case failed
}

enum ScanSchemaV1: VersionedSchema {
    static var versionIdentifier: Schema.Version { Schema.Version(1, 0, 0) }
    static var models: [any PersistentModel.Type] {
        [ScanRecord.self]
    }

    @Model
    final class ScanRecord {
        var id: UUID
        var title: String
        var createdAt: Date
        var plainText: String
        var summaryText: String?
        var averageConfidence: Double
        var sourceRaw: String
        var statusRaw: String
        var failureMessage: String?
        var videoFileName: String?
        var thumbnailFileName: String?
        var durationSeconds: Double
        var cleanedWithFoundationModel: Bool

        init(
            id: UUID = UUID(),
            title: String,
            createdAt: Date = .now,
            plainText: String = "",
            summaryText: String? = nil,
            averageConfidence: Double = 0,
            sourceRaw: String,
            statusRaw: String,
            failureMessage: String? = nil,
            videoFileName: String? = nil,
            thumbnailFileName: String? = nil,
            durationSeconds: Double = 0,
            cleanedWithFoundationModel: Bool = false
        ) {
            self.id = id
            self.title = title
            self.createdAt = createdAt
            self.plainText = plainText
            self.summaryText = summaryText
            self.averageConfidence = averageConfidence
            self.sourceRaw = sourceRaw
            self.statusRaw = statusRaw
            self.failureMessage = failureMessage
            self.videoFileName = videoFileName
            self.thumbnailFileName = thumbnailFileName
            self.durationSeconds = durationSeconds
            self.cleanedWithFoundationModel = cleanedWithFoundationModel
        }

        var source: ScanSource { ScanSource(rawValue: sourceRaw) ?? .files }
        var status: ScanStatus { ScanStatus(rawValue: statusRaw) ?? .failed }
    }
}

typealias ScanRecord = ScanSchemaV1.ScanRecord

enum ScanMigrationPlan: SchemaMigrationPlan {
    static var schemas: [any VersionedSchema.Type] {
        [ScanSchemaV1.self]
    }

    static var stages: [MigrationStage] {
        []
    }
}

enum ScanFiles {
    static func scansRoot() throws -> URL {
        let base = try FileManager.default.url(
            for: .applicationSupportDirectory,
            in: .userDomainMask,
            appropriateFor: nil,
            create: true
        )
        let root = base.appendingPathComponent("Scans", isDirectory: true)
        try FileManager.default.createDirectory(at: root, withIntermediateDirectories: true)
        try excludeFromBackup(root)
        return root
    }

    static func folder(for id: UUID) throws -> URL {
        let directory = try scansRoot()
            .appendingPathComponent(id.uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        try excludeFromBackup(directory)
        return directory
    }

    static func excludeScansDirectoryFromBackup() {
        _ = try? scansRoot()
    }

    static func excludeFromBackup(_ url: URL) throws {
        var target = url
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        try target.setResourceValues(values)
    }

    static func file(_ name: String, id: UUID) throws -> URL {
        try folder(for: id).appendingPathComponent(name)
    }

    static func copyVideo(from source: URL, id: UUID) throws -> URL {
        let destination = try file("video.mov", id: id)
        if FileManager.default.fileExists(atPath: destination.path) {
            try FileManager.default.removeItem(at: destination)
        }
        try FileManager.default.copyItem(at: source, to: destination)
        try? excludeFromBackup(destination)
        return destination
    }

    static func remove(id: UUID) {
        guard let directory = try? folder(for: id) else { return }
        try? FileManager.default.removeItem(at: directory)
    }

    static func jpegData(from image: CGImage) -> Data? {
        let data = NSMutableData()
        guard let destination = CGImageDestinationCreateWithData(
            data,
            UTType.jpeg.identifier as CFString,
            1,
            nil
        ) else { return nil }
        let properties = [kCGImageDestinationLossyCompressionQuality: 0.72] as CFDictionary
        CGImageDestinationAddImage(destination, image, properties)
        guard CGImageDestinationFinalize(destination) else { return nil }
        return data as Data
    }
}

struct ScanCheckpoint: Codable, Sendable {
    var nextTime: Double
    var nextFrameIndex: Int
    var fragments: [TextFragment]
    var tables: [TableGrid]
}
