import Foundation

/// A rectangle in a unit square. The origin is the top-left corner, and `y`
/// grows downward. Vision's own boxes use a bottom-left origin; the app
/// converts them before they enter this package.
public struct NormalizedRect: Equatable, Hashable, Sendable, Codable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }

    public var maxX: Double { x + width }
    public var maxY: Double { y + height }
    public var midX: Double { x + width / 2 }
    public var midY: Double { y + height / 2 }
    public var area: Double { max(0, width) * max(0, height) }

    public func intersection(_ other: NormalizedRect) -> NormalizedRect? {
        let originX = max(x, other.x)
        let originY = max(y, other.y)
        let extentX = min(maxX, other.maxX)
        let extentY = min(maxY, other.maxY)
        let intersectionWidth = extentX - originX
        let intersectionHeight = extentY - originY
        guard intersectionWidth > 0, intersectionHeight > 0 else { return nil }
        return NormalizedRect(
            x: originX,
            y: originY,
            width: intersectionWidth,
            height: intersectionHeight
        )
    }

    public func intersectionOverUnion(_ other: NormalizedRect) -> Double {
        if self == other { return area > 0 ? 1 : 0 }
        guard let overlap = intersection(other) else { return 0 }
        let union = area + other.area - overlap.area
        guard union > 0 else { return 0 }
        return overlap.area / union
    }

    public func centerDistance(to other: NormalizedRect) -> Double {
        let dx = midX - other.midX
        let dy = midY - other.midY
        return (dx * dx + dy * dy).squareRoot()
    }
}

/// Where a top-left-normalized image rectangle lands in a view that uses
/// aspect-fill, matching `AVCaptureVideoPreviewLayer` video gravity.
public struct MappedRect: Equatable, Hashable, Sendable, Codable {
    public var x: Double
    public var y: Double
    public var width: Double
    public var height: Double

    public init(x: Double, y: Double, width: Double, height: Double) {
        self.x = x
        self.y = y
        self.width = width
        self.height = height
    }
}

public enum AspectFill {
    public static func map(
        normalizedTopLeft rect: NormalizedRect,
        imageWidth: Double,
        imageHeight: Double,
        viewWidth: Double,
        viewHeight: Double
    ) -> MappedRect {
        guard imageWidth > 0, imageHeight > 0, viewWidth > 0, viewHeight > 0 else {
            return MappedRect(x: 0, y: 0, width: 0, height: 0)
        }
        let scale = max(viewWidth / imageWidth, viewHeight / imageHeight)
        let offsetX = (viewWidth - imageWidth * scale) / 2
        let offsetY = (viewHeight - imageHeight * scale) / 2
        return MappedRect(
            x: rect.x * imageWidth * scale + offsetX,
            y: rect.y * imageHeight * scale + offsetY,
            width: rect.width * imageWidth * scale,
            height: rect.height * imageHeight * scale
        )
    }
}
