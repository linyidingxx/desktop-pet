import AppKit

/// 程序生成的占位精灵：一只圆润的小猫（眨眼 + 轻跳 3 帧）。
enum PlaceholderSprite {
    static func make() -> Sprite {
        let side = 200
        var frames: [CGImage] = []
        // variant 0 = 正常, 1 = 眨眼, 2 = 轻微上跳
        for variant in 0..<3 {
            if let image = drawFrame(side: side, variant: variant) {
                frames.append(image)
            }
        }
        return Sprite(frames: frames, durations: [1.8, 0.16, 2.4])
    }

    private static func drawFrame(side: Int, variant: Int) -> CGImage? {
        guard let rep = NSBitmapImageRep(
            bitmapDataPlanes: nil,
            pixelsWide: side, pixelsHigh: side,
            bitsPerSample: 8, samplesPerPixel: 4,
            hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB,
            bytesPerRow: 0, bitsPerPixel: 0
        ) else { return nil }

        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        guard let context = NSGraphicsContext(bitmapImageRep: rep) else { return nil }
        NSGraphicsContext.current = context

        let size = CGFloat(side)
        let bounce: CGFloat = variant == 2 ? 6 : 0

        // 影子
        NSColor.black.withAlphaComponent(0.12).setFill()
        NSBezierPath(ovalIn: NSRect(x: size * 0.28, y: size * 0.08, width: size * 0.44, height: size * 0.09)).fill()

        let bodyRect = NSRect(x: size * 0.18, y: size * 0.14 + bounce, width: size * 0.64, height: size * 0.60)
        let body = NSBezierPath(ovalIn: bodyRect)

        // 身体（米白色）
        NSColor(calibratedRed: 0.98, green: 0.96, blue: 0.92, alpha: 1).setFill()
        body.fill()
        NSColor(calibratedRed: 0.55, green: 0.50, blue: 0.45, alpha: 1).setStroke()
        body.lineWidth = 3
        body.stroke()

        // 耳朵
        let earColor = NSColor(calibratedRed: 0.98, green: 0.96, blue: 0.92, alpha: 1)
        earColor.setFill()
        let leftEar = NSBezierPath()
        leftEar.move(to: NSPoint(x: bodyRect.minX + bodyRect.width * 0.12, y: bodyRect.maxY - 4))
        leftEar.line(to: NSPoint(x: bodyRect.minX + bodyRect.width * 0.30, y: bodyRect.maxY + size * 0.14))
        leftEar.line(to: NSPoint(x: bodyRect.minX + bodyRect.width * 0.44, y: bodyRect.maxY - 2))
        leftEar.close()
        leftEar.fill()
        leftEar.stroke()

        let rightEar = NSBezierPath()
        rightEar.move(to: NSPoint(x: bodyRect.minX + bodyRect.width * 0.56, y: bodyRect.maxY - 2))
        rightEar.line(to: NSPoint(x: bodyRect.minX + bodyRect.width * 0.70, y: bodyRect.maxY + size * 0.14))
        rightEar.line(to: NSPoint(x: bodyRect.minX + bodyRect.width * 0.88, y: bodyRect.maxY - 4))
        rightEar.close()
        rightEar.fill()
        rightEar.stroke()

        // 眼睛
        let eyeY = bodyRect.midY + bodyRect.height * 0.10
        let eyeColor = NSColor(calibratedRed: 0.25, green: 0.22, blue: 0.20, alpha: 1)
        if variant == 1 {
            // 眨眼：两条短线
            eyeColor.setStroke()
            for x in [bodyRect.minX + bodyRect.width * 0.34, bodyRect.minX + bodyRect.width * 0.58] {
                let line = NSBezierPath()
                line.move(to: NSPoint(x: x, y: eyeY))
                line.line(to: NSPoint(x: x + 18, y: eyeY))
                line.lineWidth = 4
                line.stroke()
            }
        } else {
            eyeColor.setFill()
            for x in [bodyRect.minX + bodyRect.width * 0.34, bodyRect.minX + bodyRect.width * 0.58] {
                NSBezierPath(ovalIn: NSRect(x: x, y: eyeY - 8, width: 16, height: 16)).fill()
            }
        }

        // 腮红
        NSColor(calibratedRed: 0.98, green: 0.72, blue: 0.72, alpha: 0.55).setFill()
        for x in [bodyRect.minX + bodyRect.width * 0.26, bodyRect.minX + bodyRect.width * 0.62] {
            NSBezierPath(ovalIn: NSRect(x: x, y: eyeY - 22, width: 26, height: 14)).fill()
        }

        // 嘴
        let mouth = NSBezierPath()
        mouth.move(to: NSPoint(x: bodyRect.midX - 8, y: eyeY - 16))
        mouth.line(to: NSPoint(x: bodyRect.midX, y: eyeY - 24))
        mouth.line(to: NSPoint(x: bodyRect.midX + 8, y: eyeY - 16))
        mouth.lineWidth = 3
        mouth.lineCapStyle = .round
        mouth.stroke()

        context.flushGraphics()
        return rep.cgImage
    }
}
