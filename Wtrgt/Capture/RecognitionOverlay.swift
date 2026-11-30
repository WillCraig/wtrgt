import SwiftUI
import WtrgtCore

struct RecognitionOverlay: View {
    var blocks: [TextBlock]
    var imageSize: CGSize

    var body: some View {
        GeometryReader { geo in
            ForEach(blocks) { block in
                let mapped = AspectFill.map(
                    normalizedTopLeft: block.bounds,
                    imageWidth: Double(imageSize.width),
                    imageHeight: Double(imageSize.height),
                    viewWidth: Double(geo.size.width),
                    viewHeight: Double(geo.size.height)
                )
                RoundedRectangle(cornerRadius: 4, style: .continuous)
                    .strokeBorder(Color.yellow.opacity(0.92), lineWidth: 2)
                    .background(Color.yellow.opacity(0.12), in: RoundedRectangle(cornerRadius: 4, style: .continuous))
                    .frame(width: max(CGFloat(mapped.width), 1), height: max(CGFloat(mapped.height), 1))
                    .position(
                        x: CGFloat(mapped.x + mapped.width / 2),
                        y: CGFloat(mapped.y + mapped.height / 2)
                    )
                    .accessibilityHidden(true)
            }
        }
        .allowsHitTesting(false)
    }
}
