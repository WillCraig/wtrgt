import Foundation

/// One text observation from a single video frame.
public struct TextFragment: Equatable, Hashable, Sendable, Codable, Identifiable {
    public var id: UUID
    public var text: String
    public var confidence: Double
    public var bounds: NormalizedRect
    public var frameIndex: Int
    public var timestamp: Double

    public init(
        id: UUID = UUID(),
        text: String,
        confidence: Double,
        bounds: NormalizedRect,
        frameIndex: Int,
        timestamp: Double
    ) {
        self.id = id
        self.text = text
        self.confidence = confidence
        self.bounds = bounds
        self.frameIndex = frameIndex
        self.timestamp = timestamp
    }
}

/// Text that survived deduplication, not yet necessarily in reading order.
public struct TextBlock: Equatable, Hashable, Sendable, Codable, Identifiable {
    public var id: UUID
    public var text: String
    public var confidence: Double
    public var bounds: NormalizedRect
    public var frameIndexes: [Int]
    public var readingIndex: Int

    public init(
        id: UUID = UUID(),
        text: String,
        confidence: Double,
        bounds: NormalizedRect,
        frameIndexes: [Int],
        readingIndex: Int = 0
    ) {
        self.id = id
        self.text = text
        self.confidence = min(1, max(0, confidence))
        self.bounds = bounds
        self.frameIndexes = frameIndexes
        self.readingIndex = readingIndex
    }
}

/// The merged document: blocks in reading order and the plain-text rendering.
public struct Transcript: Equatable, Hashable, Sendable, Codable {
    public var blocks: [TextBlock]
    public var lines: [String]
    public var plainText: String
    public var averageConfidence: Double

    public init(blocks: [TextBlock], lines: [String], plainText: String, averageConfidence: Double) {
        self.blocks = blocks
        self.lines = lines
        self.plainText = plainText
        self.averageConfidence = averageConfidence
    }

    public static let empty = Transcript(blocks: [], lines: [], plainText: "", averageConfidence: 0)

    public static func weightedConfidence(_ blocks: [TextBlock]) -> Double {
        guard !blocks.isEmpty else { return 0 }
        let weights = blocks.map { max($0.text.count, 1) }
        let totalWeight = weights.reduce(0, +)
        let weighted = zip(blocks, weights).reduce(0.0) { partial, pair in
            partial + pair.0.confidence * Double(pair.1)
        }
        return weighted / Double(totalWeight)
    }
}

public struct MergeOptions: Equatable, Sendable {
    /// Minimum normalized similarity for two strings to be the same reading.
    public var similarityThreshold: Double
    /// Overlap required to treat two tracks of the same words as one line.
    public var overlapThreshold: Double
    /// How close a fragment must sit to a track before it can join that track.
    public var minimumPosition: Double
    /// Frames a track can go unseen before a later fragment starts a new track.
    public var maxFrameGap: Int
    /// Horizontal gap, as a fraction of the page, that separates columns.
    public var columnGap: Double
    /// Overlap that marks two blocks as the same physical region.
    public var sameRegionOverlap: Double
    /// Similarity that collapses two readings of the same region.
    public var sameRegionSimilarity: Double

    public init(
        similarityThreshold: Double = 0.82,
        overlapThreshold: Double = 0.35,
        minimumPosition: Double = 0.28,
        maxFrameGap: Int = 8,
        columnGap: Double = 0.12,
        sameRegionOverlap: Double = 0.55,
        sameRegionSimilarity: Double = 0.72
    ) {
        self.similarityThreshold = similarityThreshold
        self.overlapThreshold = overlapThreshold
        self.minimumPosition = minimumPosition
        self.maxFrameGap = maxFrameGap
        self.columnGap = columnGap
        self.sameRegionOverlap = sameRegionOverlap
        self.sameRegionSimilarity = sameRegionSimilarity
    }

    public static let standard = MergeOptions()
}
