import CoreGraphics
import Foundation

struct Sprite {
    var frames: [CGImage]
    var durations: [TimeInterval]

    var size: CGSize {
        guard let first = frames.first else { return .zero }
        return CGSize(width: first.width, height: first.height)
    }

    var isEmpty: Bool { frames.isEmpty }
}
