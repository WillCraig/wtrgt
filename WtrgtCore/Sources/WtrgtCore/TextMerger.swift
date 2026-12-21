import Foundation

/// Tracks the same line of text across frames, then hands the survivors to
/// `ReadingOrder`.
public struct TextMerger: Sendable {
    public var options: MergeOptions

    public init(options: MergeOptions = .standard) {
        self.options = options
    }

    public func merge(_ fragments: [TextFragment]) -> Transcript {
        let usable = TextMerger.usableFragments(fragments)
        guard !usable.isEmpty else { return .empty }

        var tracks: [Track] = []
        for fragment in usable {
            if let index = TextMerger.bestTrackIndex(for: fragment, in: tracks, options: options) {
                tracks[index].absorb(fragment)
            } else {
                tracks.append(Track(fragment: fragment))
            }
        }
        let collapsed = TextMerger.dedupe(
            tracks.map { $0.makeBlock(threshold: options.similarityThreshold) },
            options: options
        )
        return ReadingOrder.arrange(collapsed, columnGap: options.columnGap)
    }

    static func usableFragments(_ fragments: [TextFragment]) -> [TextFragment] {
        fragments
            .filter { !TextSimilarity.normalize($0.text).isEmpty }
            .sorted { lhs, rhs in
                if lhs.frameIndex != rhs.frameIndex { return lhs.frameIndex < rhs.frameIndex }
                if abs(lhs.bounds.midY - rhs.bounds.midY) > 0.001 {
                    return lhs.bounds.midY < rhs.bounds.midY
                }
                return lhs.bounds.x < rhs.bounds.x
            }
    }

    static func bestTrackIndex(
        for fragment: TextFragment,
        in tracks: [Track],
        options: MergeOptions
    ) -> Int? {
        var best: (index: Int, score: Double)?
        for (index, track) in tracks.enumerated() {
            let gap = fragment.frameIndex - track.lastFrame
            guard gap > 0, gap <= options.maxFrameGap else { continue }
            guard TextSimilarity.canBeSameReading(
                fragment.text,
                track.latestText,
                threshold: options.similarityThreshold
            ) else { continue }
            let overlap = fragment.bounds.intersectionOverUnion(track.bounds)
            let proximity = max(0, 1 - fragment.bounds.centerDistance(to: track.bounds) / 0.18)
            let position = max(overlap, proximity * 0.85)
            guard position >= options.minimumPosition else { continue }
            let score = 0.55 * TextSimilarity.ratio(fragment.text, track.latestText) + 0.45 * position
            if best == nil || score > best!.score {
                best = (index, score)
            }
        }
        return best?.index
    }

    static func dedupe(_ blocks: [TextBlock], options: MergeOptions) -> [TextBlock] {
        var kept: [TextBlock] = []
        let ordered = blocks.sorted { ($0.frameIndexes.first ?? 0) < ($1.frameIndexes.first ?? 0) }
        for block in ordered {
            if let index = kept.firstIndex(where: { shouldCollapse($0, block, options: options) }) {
                kept[index] = prefer(kept[index], over: block)
            } else {
                kept.append(block)
            }
        }
        return kept
    }

    private static func shouldCollapse(
        _ existing: TextBlock,
        _ candidate: TextBlock,
        options: MergeOptions
    ) -> Bool {
        if TextSimilarity.digitTokens(existing.text) != TextSimilarity.digitTokens(candidate.text) {
            return false
        }
        let overlap = existing.bounds.intersectionOverUnion(candidate.bounds)
        let sameWords = TextSimilarity.canBeSameReading(
            existing.text,
            candidate.text,
            threshold: options.similarityThreshold
        )
        if sameWords && overlap >= options.overlapThreshold { return true }
        guard overlap >= options.sameRegionOverlap else { return false }
        if TextSimilarity.ratio(existing.text, candidate.text) >= options.sameRegionSimilarity {
            return true
        }
        let left = TextSimilarity.normalize(existing.text)
        let right = TextSimilarity.normalize(candidate.text)
        guard left.count >= 4, right.count >= 4 else { return false }
        return overlap >= 0.7 && (left.contains(right) || right.contains(left))
    }

    private static func prefer(_ existing: TextBlock, over candidate: TextBlock) -> TextBlock {
        let left = TextSimilarity.normalize(existing.text)
        let right = TextSimilarity.normalize(candidate.text)
        let longer = left.count >= right.count ? existing : candidate
        let shorter = left.count >= right.count ? candidate : existing
        let contained = left.contains(right) || right.contains(left)
        let winner: TextBlock
        if contained, longer.confidence + 0.15 >= shorter.confidence {
            winner = longer
        } else if existing.confidence >= candidate.confidence {
            winner = existing
        } else {
            winner = candidate
        }
        let loser = winner.id == existing.id ? candidate : existing
        var combined = winner
        combined.frameIndexes = Array(Set(existing.frameIndexes + candidate.frameIndexes)).sorted()
        var confidence = max(existing.confidence, candidate.confidence)
        if left == right {
            confidence = min(1, confidence + 0.01)
        }
        combined.confidence = confidence
        if loser.confidence > winner.confidence {
            combined.bounds = loser.bounds
        }
        return combined
    }
}

/// Keeps track state across frames so the live transcript only absorbs the
/// newest frame's fragments instead of rebuilding every track from history.
/// Produces the same transcript as `TextMerger.merge` for the same stream of
/// fragments, without re-running similarity work on old fragments.
public struct IncrementalTextMerger: Sendable {
    public var options: MergeOptions
    private var tracks: [Track] = []
    public private(set) var processedFragmentCount = 0

    public init(options: MergeOptions = .standard) {
        self.options = options
    }

    public var isEmpty: Bool { tracks.isEmpty }

    public mutating func reset() {
        tracks.removeAll()
        processedFragmentCount = 0
    }

    /// Absorbs the fragments from the newest frame and returns the current
    /// transcript in reading order.
    @discardableResult
    public mutating func absorb(_ fragments: [TextFragment]) -> Transcript {
        let usable = TextMerger.usableFragments(fragments)
        for fragment in usable {
            processedFragmentCount += 1
            if let index = TextMerger.bestTrackIndex(for: fragment, in: tracks, options: options) {
                tracks[index].absorb(fragment)
            } else {
                tracks.append(Track(fragment: fragment))
            }
        }
        return transcript()
    }

    /// Returns the current transcript without absorbing new fragments.
    public func transcript() -> Transcript {
        guard !tracks.isEmpty else { return .empty }
        let collapsed = TextMerger.dedupe(
            tracks.map { $0.makeBlock(threshold: options.similarityThreshold) },
            options: options
        )
        return ReadingOrder.arrange(collapsed, columnGap: options.columnGap)
    }
}

struct Track: Sendable {
    var fragments: [TextFragment]
    var bounds: NormalizedRect
    var lastFrame: Int
    var latestText: String

    init(fragment: TextFragment) {
        fragments = [fragment]
        bounds = fragment.bounds
        lastFrame = fragment.frameIndex
        latestText = fragment.text
    }

    mutating func absorb(_ fragment: TextFragment) {
        fragments.append(fragment)
        bounds = NormalizedRect(
            x: bounds.x * 0.35 + fragment.bounds.x * 0.65,
            y: bounds.y * 0.35 + fragment.bounds.y * 0.65,
            width: bounds.width * 0.35 + fragment.bounds.width * 0.65,
            height: bounds.height * 0.35 + fragment.bounds.height * 0.65
        )
        lastFrame = fragment.frameIndex
        latestText = fragment.text
    }

    func makeBlock(threshold: Double) -> TextBlock {
        let groups = Dictionary(grouping: fragments) { TextSimilarity.normalize($0.text) }
        let winner = groups.max { lhs, rhs in
            if lhs.value.count != rhs.value.count { return lhs.value.count < rhs.value.count }
            let leftConfidence = lhs.value.map(\.confidence).max() ?? 0
            let rightConfidence = rhs.value.map(\.confidence).max() ?? 0
            if leftConfidence != rightConfidence { return leftConfidence < rightConfidence }
            return lhs.key.count < rhs.key.count
        }
        let chosen = winner?.value ?? fragments
        let best = chosen.max { lhs, rhs in
            if lhs.confidence != rhs.confidence { return lhs.confidence < rhs.confidence }
            return lhs.text.count < rhs.text.count
        } ?? fragments[0]
        let agreement = TextSimilarity.canBeSameReading(best.text, latestText, threshold: threshold)
        let bump = agreement ? 0.01 * Double(min(chosen.count - 1, 8)) : 0
        return TextBlock(
            id: fragments[0].id,
            text: best.text.trimmingCharacters(in: .whitespacesAndNewlines),
            confidence: min(1, best.confidence + bump),
            bounds: best.bounds,
            frameIndexes: Array(Set(fragments.map(\.frameIndex))).sorted()
        )
    }
}
