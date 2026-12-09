import AppKit
import CoreGraphics

/// 哭泣表情（简化版）：保留原画的脸，只在眼睛上做「泪光闪烁」——
/// 1. 眼睛下半部加湿润的泪光（渐变）
/// 2. 眼下方一点点泛红
/// 3. 静态高光点烘托水润感
/// 闪烁的动态泪花由 PetView 的图层动画叠加。
enum CryFaceFactory {
    // 眼睛中心与尺寸（相对图片宽/高，y 自底部起算）——标尺实测校准
    static let eyeCenters: [(x: CGFloat, y: CGFloat)] = [(0.400, 0.760), (0.500, 0.760)]
    static let eyeRadiusX: CGFloat = 0.030
    static let eyeRadiusY: CGFloat = 0.030

    static func makeCryFrame(from image: CGImage) -> CGImage? {
        let width = image.width
        let height = image.height
        guard width > 0, height > 0 else { return nil }

        guard let context = CGContext(
            data: nil, width: width, height: height,
            bitsPerComponent: 8, bytesPerRow: 0,
            space: CGColorSpaceCreateDeviceRGB(),
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }

        context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))

        let W = CGFloat(width)
        let H = CGFloat(height)
        let eyeRX = eyeRadiusX * W
        let eyeRY = eyeRadiusY * H

        for eye in eyeCenters {
            let cx = eye.x * W
            let cy = eye.y * H

            // 1) 眼睛下半部的泪光（裁剪到眼睛椭圆内）
            context.saveGState()
            context.addEllipse(in: CGRect(
                x: cx - eyeRX * 0.95, y: cy - eyeRY * 0.95,
                width: eyeRX * 1.9, height: eyeRY * 1.9
            ))
            context.clip()
            if let gloss = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [
                    CGColor(red: 0.82, green: 0.93, blue: 1.0, alpha: 0.0),
                    CGColor(red: 0.82, green: 0.93, blue: 1.0, alpha: 0.45),
                ] as CFArray,
                locations: [0, 1]
            ) {
                context.drawLinearGradient(
                    gloss,
                    start: CGPoint(x: cx, y: cy + eyeRY * 0.30),
                    end: CGPoint(x: cx, y: cy - eyeRY * 0.95),
                    options: []
                )
            }
            // 静态高光点（湿润感）
            context.setFillColor(CGColor(red: 1, green: 1, blue: 1, alpha: 0.85))
            context.fillEllipse(in: CGRect(
                x: cx - eyeRX * 0.48, y: cy - eyeRY * 0.62,
                width: max(2, eyeRX * 0.24), height: max(2, eyeRX * 0.15)
            ))
            context.fillEllipse(in: CGRect(
                x: cx + eyeRX * 0.22, y: cy - eyeRY * 0.82,
                width: max(1.5, eyeRX * 0.13), height: max(1.5, eyeRX * 0.09)
            ))
            context.restoreGState()

            // 2) 眼下轻红（很淡，只烘托情绪）
            if let pink = CGGradient(
                colorsSpace: CGColorSpaceCreateDeviceRGB(),
                colors: [
                    CGColor(red: 0.98, green: 0.55, blue: 0.60, alpha: 0.20),
                    CGColor(red: 0.98, green: 0.55, blue: 0.60, alpha: 0),
                ] as CFArray,
                locations: [0, 1]
            ) {
                context.saveGState()
                context.translateBy(x: cx, y: cy - eyeRY * 0.9)
                context.scaleBy(x: eyeRX * 1.4, y: eyeRY * 0.8)
                context.drawRadialGradient(pink, startCenter: .zero, startRadius: 0, endCenter: .zero, endRadius: 1, options: [])
                context.restoreGState()
            }
        }

        let output = context.makeImage()
        // 调试钩子：导出生成的泪眼图
        if ProcessInfo.processInfo.environment["DESKTOP_PET_DUMP_CRY"] == "1", let output {
            let rep = NSBitmapImageRep(cgImage: output)
            if let png = rep.representation(using: .png, properties: [:]) {
                try? png.write(to: URL(fileURLWithPath: "/tmp/cry_dump.png"))
            }
        }
        return output
    }
}
