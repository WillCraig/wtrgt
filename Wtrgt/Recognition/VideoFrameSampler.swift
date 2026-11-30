import AVFoundation
import CoreImage
import Foundation

enum SamplerError: LocalizedError {
    case noVideo
    case unreadable

    var errorDescription: String? {
        switch self {
        case .noVideo:
            return "That file has no video track."
        case .unreadable:
            return "That video could not be read."
        }
    }
}

enum SampleCadence {
    static func interval(duration: Double) -> Double {
        max(0.45, max(duration, 0.45) / 480)
    }
}

struct VideoSample: @unchecked Sendable {
    var image: CGImage
    var time: Double
    var frameIndex: Int
}

/// Reads frames with `AVAssetReader`, upright via the track's preferred transform.
/// Not compiled in the authoring environment.
enum VideoFrameSampler {
    static func samples(
        url: URL,
        startingAt: Double,
        startingFrameIndex: Int
    ) -> AsyncThrowingStream<VideoSample, Error> {
        AsyncThrowingStream { continuation in
            let task = Task {
                do {
                    try await read(
                        url: url,
                        startingAt: startingAt,
                        startingFrameIndex: startingFrameIndex,
                        continuation: continuation
                    )
                    continuation.finish()
                } catch {
                    continuation.finish(throwing: error)
                }
            }
            continuation.onTermination = { _ in
                task.cancel()
            }
        }
    }

    private static func read(
        url: URL,
        startingAt: Double,
        startingFrameIndex: Int,
        continuation: AsyncThrowingStream<VideoSample, Error>.Continuation
    ) async throws {
        let asset = AVURLAsset(url: url)
        let duration = try await asset.load(.duration).seconds
        guard duration.isFinite else { throw SamplerError.unreadable }
        guard let track = try await asset.loadTracks(withMediaType: .video).first else {
            throw SamplerError.noVideo
        }
        let transform = try await track.load(.preferredTransform)
        let reader = try AVAssetReader(asset: asset)
        let output = AVAssetReaderTrackOutput(track: track, outputSettings: [
            kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA,
        ])
        output.alwaysCopiesSampleData = false
        guard reader.canAdd(output) else { throw SamplerError.unreadable }
        reader.add(output)
        guard reader.startReading() else { throw reader.error ?? SamplerError.unreadable }

        let interval = SampleCadence.interval(duration: duration)
        var nextTime = max(0, startingAt)
        var frameIndex = startingFrameIndex
        let context = CIContext(options: nil)

        while reader.status == .reading {
            if Task.isCancelled { break }
            guard let sample = output.copyNextSampleBuffer() else { break }
            let time = CMSampleBufferGetPresentationTimeStamp(sample).seconds
            guard time.isFinite, time + 0.001 >= nextTime else { continue }
            guard let buffer = CMSampleBufferGetImageBuffer(sample) else { continue }
            guard let image = renderedImage(buffer: buffer, transform: transform, context: context) else { continue }
            continuation.yield(VideoSample(image: image, time: time, frameIndex: frameIndex))
            frameIndex += 1
            nextTime = time + interval
        }
        if reader.status == .failed, let error = reader.error {
            throw error
        }
    }

    private static func renderedImage(
        buffer: CVPixelBuffer,
        transform: CGAffineTransform,
        context: CIContext
    ) -> CGImage? {
        var image = CIImage(cvPixelBuffer: buffer).transformed(by: transform)
        var extent = image.extent
        guard !extent.isNull, !extent.isInfinite, extent.width > 1, extent.height > 1 else { return nil }
        let maxSide: CGFloat = 1600
        let longest = max(extent.width, extent.height)
        if longest > maxSide {
            let scale = maxSide / longest
            image = image.transformed(by: CGAffineTransform(scaleX: scale, y: scale))
            extent = image.extent
        }
        return context.createCGImage(image, from: extent)
    }
}
