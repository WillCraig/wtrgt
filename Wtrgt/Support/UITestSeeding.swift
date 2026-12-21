import AVFoundation
import Foundation
import SwiftData
import WtrgtKit

enum UITestSeeding {
    static func seedIfRequested(in context: ModelContext) {
        guard ProcessInfo.processInfo.arguments.contains(UITestFixtures.seedArgument) else { return }
        delete(UITestFixtures.invoiceID, in: context)
        delete(UITestFixtures.notesID, in: context)
        delete(UITestFixtures.videoID, in: context)
        delete(UITestFixtures.failedID, in: context)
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
        if ProcessInfo.processInfo.arguments.contains(UITestFixtures.seedVideoArgument) {
            let hasVideo = writeFixtureVideo(id: UITestFixtures.videoID)
            context.insert(
                ScanRecord(
                    id: UITestFixtures.videoID,
                    title: UITestFixtures.videoTitle,
                    createdAt: Date().addingTimeInterval(-600),
                    plainText: UITestFixtures.videoBody,
                    summaryText: UITestFixtures.videoSummary,
                    averageConfidence: 0.93,
                    sourceRaw: ScanSource.camera.rawValue,
                    statusRaw: ScanStatus.ready.rawValue,
                    videoFileName: hasVideo ? "video.mov" : nil,
                    durationSeconds: 3
                )
            )
        }
        if ProcessInfo.processInfo.arguments.contains(UITestFixtures.seedFailedArgument) {
            let hasVideo = writeFixtureVideo(id: UITestFixtures.failedID)
            context.insert(
                ScanRecord(
                    id: UITestFixtures.failedID,
                    title: UITestFixtures.failedTitle,
                    createdAt: Date().addingTimeInterval(-300),
                    plainText: "",
                    sourceRaw: ScanSource.camera.rawValue,
                    statusRaw: ScanStatus.failed.rawValue,
                    failureMessage: "The camera was interrupted.",
                    failureRetryable: true,
                    videoFileName: hasVideo ? "video.mov" : nil,
                    durationSeconds: 3
                )
            )
        }
        try? context.save()
    }

    /// Writes a short solid-color H.264 clip so the video layouts can be exercised without a camera.
    private static func writeFixtureVideo(id: UUID) -> Bool {
        guard let url = try? ScanFiles.file("video.mov", id: id) else { return false }
        try? FileManager.default.removeItem(at: url)
        let width = 1280
        let height = 720
        guard let writer = try? AVAssetWriter(outputURL: url, fileType: .mov) else { return false }
        let input = AVAssetWriterInput(
            mediaType: .video,
            outputSettings: [
                AVVideoCodecKey: AVVideoCodecType.h264,
                AVVideoWidthKey: width,
                AVVideoHeightKey: height,
            ]
        )
        let adaptor = AVAssetWriterInputPixelBufferAdaptor(
            assetWriterInput: input,
            sourcePixelBufferAttributes: [
                kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
                kCVPixelBufferWidthKey as String: width,
                kCVPixelBufferHeightKey as String: height,
            ]
        )
        guard writer.canAdd(input) else { return false }
        writer.add(input)
        guard writer.startWriting() else { return false }
        writer.startSession(atSourceTime: .zero)
        for frame in 0..<6 {
            while !input.isReadyForMoreMediaData { Thread.sleep(forTimeInterval: 0.01) }
            var buffer: CVPixelBuffer?
            CVPixelBufferCreate(nil, width, height, kCVPixelFormatType_32BGRA, nil, &buffer)
            guard let buffer else { return false }
            CVPixelBufferLockBaseAddress(buffer, [])
            if let base = CVPixelBufferGetBaseAddress(buffer) {
                let shade = UInt8(60 + frame * 25)
                memset(base, Int32(shade), CVPixelBufferGetBytesPerRow(buffer) * height)
            }
            CVPixelBufferUnlockBaseAddress(buffer, [])
            adaptor.append(buffer, withPresentationTime: CMTime(value: CMTimeValue(frame), timescale: 2))
        }
        input.markAsFinished()
        let done = DispatchSemaphore(value: 0)
        writer.finishWriting { done.signal() }
        done.wait()
        return writer.status == .completed
    }

    private static func delete(_ id: UUID, in context: ModelContext) {
        let identifier = id
        let descriptor = FetchDescriptor<ScanRecord>(predicate: #Predicate { $0.id == identifier })
        let existing = (try? context.fetch(descriptor)) ?? []
        existing.forEach(context.delete)
    }
}
