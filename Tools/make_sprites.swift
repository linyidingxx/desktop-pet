#!/usr/bin/env swift
//
// make_sprites.swift
// 把绿幕视频 / GIF 转成桌面宠物可用的透明 PNG 序列帧。
//
// 用法：
//   swift Tools/make_sprites.swift <输入视频或GIF> <输出目录> [选项]
//
// 选项：
//   --name <前缀>      输出文件名前缀（默认 idle）
//   --fps <帧率>       视频抽帧帧率（默认 12；GIF 会沿用自带帧时长）
//   --max <像素>       输出最长边像素（默认 512）
//   --bg <模式>        key（默认，抠纯色背景）/ vision（AI 主体识别，适合复杂背景）/ none
//   --key <RRGGBB>     绿幕颜色，默认 00FF00；写 none 等于 --bg none
//   --tolerance <0-1>  抠色容差（默认 0.12，越大去掉的背景越多）
//   --clean-warm       清理画面边缘/上方的暖色小物件（灯笼、灯光等），配合 --bg vision
//   --start <N>        从第 N 帧开始处理（0 起，用于从一个 GIF 里截取某一段动作）
//   --limit <N>        只处理前 N 帧（调试用）
//
// 例：
//   # 绿幕视频
//   swift Tools/make_sprites.swift ~/Downloads/ganyu-walk.mp4 \
//     ~/Library/Application\ Support/DesktopPet/Assets/ganyu walk --fps 12
//
//   # 带复杂背景的 GIF / 视频（主体识别去背景）
//   swift Tools/make_sprites.swift ~/Downloads/walk.gif \
//     ~/Library/Application\ Support/DesktopPet/Assets/ganyu walk --bg vision
//
// 输出：walk_001.png、walk_002.png… 以及 walk_durations.json（每帧时长）
// SpriteLoader 会自动识别这些文件，右键「走两步」即播放。
//

import AppKit
import AVFoundation
import CoreImage
import ImageIO
import UniformTypeIdentifiers
import Vision

enum BackgroundMode {
    case key
    case vision
    case none
}

struct Options {
    var input: URL!
    var outputDir: URL!
    var name = "idle"
    var fps = 12.0
    var maxSide = 512
    var keyColor: (r: Double, g: Double, b: Double)? = (0, 1, 0)
    var tolerance = 0.12
    var background: BackgroundMode = .key
    var limit = 0
    var start = 0
    var cleanWarm = false
}

func fail(_ message: String) -> Never {
    FileHandle.standardError.write(Data(("错误：" + message + "\n").utf8))
    exit(1)
}

func parseHex(_ hex: String) -> (r: Double, g: Double, b: Double)? {
    var s = hex.trimmingCharacters(in: .whitespacesAndNewlines)
    if s.hasPrefix("#") { s.removeFirst() }
    guard s.count == 6, let value = UInt32(s, radix: 16) else { return nil }
    return (
        Double((value >> 16) & 0xFF) / 255.0,
        Double((value >> 8) & 0xFF) / 255.0,
        Double(value & 0xFF) / 255.0
    )
}

func parseArguments() -> Options {
    var args = Array(CommandLine.arguments.dropFirst())
    guard args.count >= 2 else {
        fail("用法：swift Tools/make_sprites.swift <输入视频或GIF> <输出目录> [--name idle] [--fps 12] [--max 512] [--key 00FF00|none]")
    }
    var options = Options()
    options.input = URL(fileURLWithPath: args.removeFirst())
    options.outputDir = URL(fileURLWithPath: args.removeFirst())

    while !args.isEmpty {
        let flag = args.removeFirst()
        func value() -> String {
            guard !args.isEmpty else { fail("参数 \(flag) 缺少值") }
            return args.removeFirst()
        }
        switch flag {
        case "--name": options.name = value()
        case "--fps": options.fps = max(1, Double(value()) ?? 12)
        case "--max": options.maxSide = max(64, Int(value()) ?? 512)
        case "--tolerance": options.tolerance = min(0.9, max(0, Double(value()) ?? 0.12))
        case "--key":
            let raw = value()
            if raw.lowercased() == "none" {
                options.keyColor = nil
                options.background = .none
            } else if let color = parseHex(raw) {
                options.keyColor = color
            } else {
                fail("无法识别的颜色：\(raw)")
            }
        case "--bg":
            switch value().lowercased() {
            case "key": options.background = .key
            case "vision": options.background = .vision
            case "none": options.background = .none
            default: fail("--bg 只支持 key / vision / none")
            }
        case "--start":
            options.start = max(0, Int(value()) ?? 0)
        case "--limit":
            options.limit = max(0, Int(value()) ?? 0)
        case "--clean-warm":
            options.cleanWarm = true
        case "-h", "--help":
            print("用法：swift Tools/make_sprites.swift <输入> <输出目录> [名称] [--bg key|vision|none] [--fps 12] [--max 512] [--key 00FF00|none] [--tolerance 0.12] [--clean-warm] [--start N] [--limit N]")
            exit(0)
        default:
            // 允许把名称作为位置参数：... <输出目录> walk --fps 12
            if !flag.hasPrefix("-"), options.name == "idle" {
                options.name = flag
            } else {
                fail("未知参数：\(flag)")
            }
        }
    }
    return options
}

// MARK: - 读取帧

struct ExtractedFrame {
    let image: CGImage
    let duration: TimeInterval
}

func extractFrames(options: Options) throws -> [ExtractedFrame] {
    let ext = options.input.pathExtension.lowercased()

    if ext == "gif" {
        guard let source = CGImageSourceCreateWithURL(options.input as CFURL, nil) else {
            throw NSError(domain: "make_sprites", code: 1)
        }
        let count = CGImageSourceGetCount(source)
        var frames: [ExtractedFrame] = []
        for index in 0..<count {
            guard let image = CGImageSourceCreateImageAtIndex(source, index, nil) else { continue }
            let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any] ?? [:]
            let gif = props[kCGImagePropertyGIFDictionary] as? [CFString: Any] ?? [:]
            let delay = (gif[kCGImagePropertyGIFUnclampedDelayTime] as? Double)
                ?? (gif[kCGImagePropertyGIFDelayTime] as? Double)
                ?? 0.07
            frames.append(ExtractedFrame(image: image, duration: max(0.02, delay)))
        }
        return frames
    }

    // 视频：AVFoundation
    let asset = AVURLAsset(url: options.input)
    let assetDuration = CMTimeGetSeconds(asset.duration)
    guard assetDuration.isFinite, assetDuration > 0 else {
        throw NSError(domain: "make_sprites", code: 2,
                      userInfo: [NSLocalizedDescriptionKey: "无法读取视频时长"])
    }

    let generator = AVAssetImageGenerator(asset: asset)
    generator.appliesPreferredTrackTransform = true
    generator.requestedTimeToleranceBefore = .zero
    generator.requestedTimeToleranceAfter = .zero
    generator.maximumSize = CGSize(width: options.maxSide, height: options.maxSide)

    let frameCount = min(600, max(1, Int((assetDuration * options.fps).rounded(.down))))
    var frames: [ExtractedFrame] = []
    let frameDuration = 1.0 / options.fps
    for index in 0..<frameCount {
        let seconds = Double(index) / options.fps
        let time = CMTime(seconds: seconds, preferredTimescale: 600)
        if let image = try? generator.copyCGImage(at: time, actualTime: nil) {
            frames.append(ExtractedFrame(image: image, duration: frameDuration))
        }
    }
    return frames
}

// MARK: - 缩放 + 抠色

func renderTransparentFrame(
    _ image: CGImage,
    options: Options
) -> CGImage? {
    let srcW = CGFloat(image.width)
    let srcH = CGFloat(image.height)
    guard srcW > 0, srcH > 0 else { return nil }

    let scale = min(1.0, CGFloat(options.maxSide) / max(srcW, srcH))
    let width = max(1, Int(srcW * scale))
    let height = max(1, Int(srcH * scale))

    guard let context = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    context.interpolationQuality = .high
    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    let scaled = context.makeImage()

    switch options.background {
    case .vision:
        guard let scaled else { return nil }
        return cutoutWithVision(scaled) ?? scaled
    case .none:
        return scaled
    case .key:
        guard let key = options.keyColor,
              let data = context.data?.assumingMemoryBound(to: UInt8.self) else {
            return scaled
        }

        let keyR = key.r * 255.0
    let keyG = key.g * 255.0
    let keyB = key.b * 255.0
    let tolerance = options.tolerance * 441.67   // 0..1 → RGB 距离
    let softness = 38.0
    let isGreenKey = key.g > key.r + 0.2 && key.g > key.b + 0.2

    for index in stride(from: 0, to: width * height * 4, by: 4) {
        let r = Double(data[index])
        let g = Double(data[index + 1])
        let b = Double(data[index + 2])
        let a = Double(data[index + 3])

        let distance = sqrt(
            (r - keyR) * (r - keyR) +
            (g - keyG) * (g - keyG) +
            (b - keyB) * (b - keyB)
        )
        var factor = min(1.0, max(0.0, (distance - tolerance) / softness))

        // 绿色通道优势：视频压缩后背景绿常常偏色（如偏黄），
        // 用「绿 - max(红, 蓝)」再兜一层，避免彩色噪点残留。
        if isGreenKey {
            let dominance = g - max(r, b)
            let dominanceFactor = min(1.0, max(0.0, (160.0 - dominance) / 80.0))
            factor = min(factor, dominanceFactor)
        }

        let newAlpha = a * factor

        // 去绿边：绿幕时把绿色通道压到红/蓝的水平附近
        if isGreenKey, factor < 1.0 {
            let limit = min(255.0, max(r, b))
            if g > limit {
                data[index + 1] = UInt8(limit)
            }
        }
        data[index + 3] = UInt8(min(255, max(0, newAlpha.rounded())))
        }

        return context.makeImage()
    }
}

// MARK: - Vision 主体识别（复杂背景）

let ciContext = CIContext(options: [.cacheIntermediates: false])

func cutoutWithVision(_ image: CGImage) -> CGImage? {
    let request = VNGenerateForegroundInstanceMaskRequest()
    let handler = VNImageRequestHandler(cgImage: image, options: [:])
    do {
        try handler.perform([request])
    } catch {
        return nil
    }

    guard let result = request.results?.first, !result.allInstances.isEmpty,
          let maskBuffer = try? result.generateScaledMaskForImage(
              forInstances: result.allInstances,
              from: handler
          ) else {
        return nil
    }

    // 只保留最大的连通区域，去掉背景里被误认成主体的灯笼、光点等
    keepLargestMaskComponent(in: maskBuffer)

    let source = CIImage(cgImage: image)
    let mask = CIImage(cvPixelBuffer: maskBuffer)
    let clear = CIImage(color: .clear).cropped(to: source.extent)

    guard let filter = CIFilter(name: "CIBlendWithMask") else { return nil }
    filter.setValue(source, forKey: kCIInputImageKey)
    filter.setValue(clear, forKey: kCIInputBackgroundImageKey)
    filter.setValue(mask, forKey: kCIInputMaskImageKey)

    guard let output = filter.outputImage,
          let resultImage = ciContext.createCGImage(output, from: source.extent) else {
        return nil
    }
    return resultImage
}

/// 把 mask 里除最大连通区域以外的像素清零（原地修改）
func keepLargestMaskComponent(in mask: CVPixelBuffer) {
    guard CVPixelBufferGetPixelFormatType(mask) == kCVPixelFormatType_OneComponent8 else { return }

    CVPixelBufferLockBaseAddress(mask, [])
    defer { CVPixelBufferUnlockBaseAddress(mask, []) }

    let width = CVPixelBufferGetWidth(mask)
    let height = CVPixelBufferGetHeight(mask)
    let stride = CVPixelBufferGetBytesPerRow(mask)
    guard width > 0, height > 0,
          let base = CVPixelBufferGetBaseAddress(mask)?.assumingMemoryBound(to: UInt8.self) else {
        return
    }

    let count = width * height
    var labels = [Int32](repeating: 0, count: count)
    var currentID: Int32 = 0
    var bestID: Int32 = 0
    var bestSize = 0
    let threshold: UInt8 = 40

    for start in 0..<count {
        if labels[start] != 0 { continue }
        let sx = start % width
        let sy = start / width
        if base[sy * stride + sx] < threshold {
            labels[start] = -1
            continue
        }

        currentID += 1
        labels[start] = currentID
        var stack = [start]
        var size = 0

        while let index = stack.popLast() {
            size += 1
            let x = index % width
            let y = index / width
            for (dx, dy) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                let nx = x + dx
                let ny = y + dy
                guard nx >= 0, nx < width, ny >= 0, ny < height else { continue }
                let nIndex = ny * width + nx
                if labels[nIndex] != 0 { continue }
                if base[ny * stride + nx] < threshold {
                    labels[nIndex] = -1
                    continue
                }
                labels[nIndex] = currentID
                stack.append(nIndex)
            }
        }

        if size > bestSize {
            bestSize = size
            bestID = currentID
        }
    }

    guard bestID > 0 else { return }

    for index in 0..<count where labels[index] != bestID {
        let x = index % width
        let y = index / width
        base[y * stride + x] = 0
    }
}

/// 清理画面边缘/上方的暖色小物件（灯笼、灯光等）。
/// 只处理较小的、贴着透明区域的暖色块，避免误伤角色身上的金色装饰。
func cleanWarmProps(in image: CGImage) -> CGImage? {
    let width = image.width
    let height = image.height
    guard let context = CGContext(
        data: nil,
        width: width,
        height: height,
        bitsPerComponent: 8,
        bytesPerRow: width * 4,
        space: CGColorSpaceCreateDeviceRGB(),
        bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
    ) else { return nil }

    context.draw(image, in: CGRect(x: 0, y: 0, width: width, height: height))
    guard let data = context.data?.assumingMemoryBound(to: UInt8.self) else {
        return context.makeImage()
    }

    func alpha(_ x: Int, _ y: Int) -> Int {
        Int(data[(y * width + x) * 4 + 3])
    }

    var warm = [Bool](repeating: false, count: width * height)
    for y in 0..<height {
        for x in 0..<width {
            let offset = (y * width + x) * 4
            let r = Int(data[offset])
            let g = Int(data[offset + 1])
            let b = Int(data[offset + 2])
            if alpha(x, y) > 25,
               r > 180, g > 100, b < 205,
               r > g + 15, g > b + 10 {
                warm[y * width + x] = true
            }
        }
    }

    var seen = [Bool](repeating: false, count: width * height)
    var remove = [Bool](repeating: false, count: width * height)

    for y in 0..<height {
        for x in 0..<width {
            if !warm[y * width + x] || seen[y * width + x] { continue }

            var stack = [(x, y)]
            seen[y * width + x] = true
            var pixels: [(Int, Int)] = []
            var x0 = x, x1 = x, y0 = y, y1 = y

            while let (cx, cy) = stack.popLast() {
                pixels.append((cx, cy))
                x0 = min(x0, cx); x1 = max(x1, cx)
                y0 = min(y0, cy); y1 = max(y1, cy)
                for dy in -1...1 {
                    for dx in -1...1 {
                        let nx = cx + dx
                        let ny = cy + dy
                        guard nx >= 0, nx < width, ny >= 0, ny < height else { continue }
                        if warm[ny * width + nx] && !seen[ny * width + nx] {
                            seen[ny * width + nx] = true
                            stack.append((nx, ny))
                        }
                    }
                }
            }

            let area = pixels.count
            guard area >= 40, area < 20_000 else { continue }

            var ringTotal = 0
            var ringTransparent = 0
            let ex0 = max(0, x0 - 4), ex1 = min(width - 1, x1 + 4)
            let ey0 = max(0, y0 - 4), ey1 = min(height - 1, y1 + 4)
            for yy in ey0...ey1 {
                for xx in ex0...ex1 {
                    let inside = xx >= x0 && xx <= x1 && yy >= y0 && yy <= y1
                    if inside { continue }
                    ringTotal += 1
                    if alpha(xx, yy) < 30 { ringTransparent += 1 }
                }
            }
            let transparentRatio = ringTotal > 0 ? Double(ringTransparent) / Double(ringTotal) : 0
            let midX = Double(x0 + x1) / 2
            let inUpper = y1 < Int(Double(height) * 0.58)
            let atSide = midX < Double(width) * 0.25 || midX > Double(width) * 0.75
            guard transparentRatio > 0.05, inUpper || atSide else { continue }

            for (px, py) in pixels {
                remove[py * width + px] = true
            }
        }
    }

    // 向外膨胀 4px，把灯笼描边和柔光一起清掉
    for _ in 0..<4 {
        var additions: [Int] = []
        for y in 0..<height {
            for x in 0..<width {
                let index = y * width + x
                if remove[index] || alpha(x, y) == 0 { continue }
                var near = false
                for dy in -1...1 {
                    for dx in -1...1 {
                        let nx = x + dx
                        let ny = y + dy
                        guard nx >= 0, nx < width, ny >= 0, ny < height else { continue }
                        if remove[ny * width + nx] { near = true }
                    }
                }
                if near { additions.append(index) }
            }
        }
        for index in additions { remove[index] = true }
    }

    for index in 0..<(width * height) where remove[index] {
        data[index * 4 + 3] = 0
    }

    return context.makeImage()
}

// MARK: - 输出

func writePNG(_ image: CGImage, to url: URL) throws {
    guard let destination = CGImageDestinationCreateWithURL(
        url as CFURL, UTType.png.identifier as CFString, 1, nil
    ) else {
        throw NSError(domain: "make_sprites", code: 3)
    }
    CGImageDestinationAddImage(destination, image, nil)
    guard CGImageDestinationFinalize(destination) else {
        throw NSError(domain: "make_sprites", code: 4)
    }
}

func run() throws {
    let options = parseArguments()

    let fm = FileManager.default
    guard fm.fileExists(atPath: options.input.path) else {
        fail("找不到输入文件：\(options.input.path)")
    }
    try fm.createDirectory(at: options.outputDir, withIntermediateDirectories: true)

    var frames = try extractFrames(options: options)
    if options.start > 0 {
        guard options.start < frames.count else {
            fail("--start \(options.start) 超出了一共 \(frames.count) 帧的范围")
        }
        frames = Array(frames.dropFirst(options.start))
    }
    if options.limit > 0 {
        frames = Array(frames.prefix(options.limit))
    }
    guard !frames.isEmpty else {
        fail("没有读取到任何帧")
    }

    var durations: [Double] = []
    var written = 0
    for (index, frame) in frames.enumerated() {
        guard var keyed = renderTransparentFrame(frame.image, options: options) else {
            print("第 \(index + 1) 帧处理失败，已跳过")
            continue
        }
        if options.cleanWarm, let cleaned = cleanWarmProps(in: keyed) {
            keyed = cleaned
        }
        let name = String(format: "%@_%03d.png", options.name, written + 1)
        try writePNG(keyed, to: options.outputDir.appendingPathComponent(name))
        durations.append(frame.duration)
        written += 1
        if (index + 1) % 10 == 0 {
            print("处理中… \(index + 1)/\(frames.count)")
        }
    }

    guard written > 0 else { fail("没有输出任何帧") }

    let json = try JSONSerialization.data(withJSONObject: durations, options: [.prettyPrinted])
    let jsonURL = options.outputDir.appendingPathComponent("\(options.name)_durations.json")
    try json.write(to: jsonURL)

    let total = durations.reduce(0, +)
    print("完成：\(written) 帧 → \(options.outputDir.path)")
    print("文件名前缀 \(options.name)_###.png，总时长 \(String(format: "%.2f", total)) 秒")
}

do {
    try run()
} catch {
    fail(error.localizedDescription)
}
