import AppKit
import ImageIO
import UniformTypeIdentifiers

/// 从素材目录加载精灵，支持 GIF / PNG 序列 / 静态图，按优先级回落。
enum SpriteLoader {
    static let maxPixelSize = 512
    static let defaultFrameDuration: TimeInterval = 0.12

    struct SpriteStates {
        var idle: Sprite
        var cry: Sprite?
        var happy: Sprite?
        var jump: Sprite?
        var walk: Sprite?
        var stretch: Sprite?
    }

    /// 加载基础图 + 可选表情 / 动作图（cry、happy、jump、walk、stretch）。
    static func loadStates(dirs: [URL]) -> SpriteStates {
        var idle: Sprite?
        var cry: Sprite?
        var happy: Sprite?
        var jump: Sprite?
        var walk: Sprite?
        var stretch: Sprite?
        for dir in dirs {
            if idle == nil { idle = load(from: dir) }
            if cry == nil { cry = loadNamed(from: dir, base: "cry") }
            if happy == nil { happy = loadNamed(from: dir, base: "happy") }
            if jump == nil { jump = loadNamed(from: dir, base: "jump") }
            if walk == nil { walk = loadNamed(from: dir, base: "walk") }
            if stretch == nil { stretch = loadNamed(from: dir, base: "stretch") }
        }
        for (name, sprite) in [
            ("cry", cry), ("happy", happy), ("jump", jump), ("walk", walk),
            ("stretch", stretch),
        ] {
            if let sprite { Log.app.info("\(name, privacy: .public) sprite loaded, frames=\(sprite.frames.count)") }
        }
        return SpriteStates(
            idle: idle ?? PlaceholderSprite.make(),
            cry: cry, happy: happy, jump: jump, walk: walk, stretch: stretch
        )
    }

    /// 加载指定前缀的精灵（用于 cry / happy 等表情图）：
    /// `cry.gif`、`cry_001.png…` 序列，或 `cry.png` / `cry.jpg` 单图。
    static func loadNamed(from dir: URL, base: String) -> Sprite? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: dir.path),
              let names = try? fm.contentsOfDirectory(atPath: dir.path) else { return nil }

        if let gif = names.first(where: { $0.lowercased() == "\(base).gif" }) {
            return loadAnimated(url: dir.appendingPathComponent(gif))
        }

        let imageExts: Set<String> = ["png", "jpg", "jpeg", "heic", "webp"]
        let sequence = names.filter {
            let lower = $0.lowercased()
            return lower.hasPrefix(base + "_") && imageExts.contains(($0 as NSString).pathExtension.lowercased())
        }
        if sequence.count > 1 {
            let sorted = sequence.sorted { naturalParts($0).lexicographicallyPrecedes(naturalParts($1)) }
            let frames = sorted.compactMap { decodeImage(url: dir.appendingPathComponent($0)) }
            if !frames.isEmpty {
                let durations = loadDurations(from: dir, base: base, count: frames.count)
                    ?? Array(repeating: defaultFrameDuration, count: frames.count)
                return Sprite(frames: frames, durations: durations)
            }
        }

        for ext in ["png", "jpg", "jpeg", "heic", "webp"] {
            let path = dir.appendingPathComponent("\(base).\(ext)")
            if fm.fileExists(atPath: path.path), let image = decodeImage(url: path) {
                return Sprite(frames: [image], durations: [3600])
            }
        }
        return nil
    }

    /// 按目录顺序查找，第一个命中即返回；全部未命中则返回程序生成占位精灵。
    static func load(dirs: [URL]) -> Sprite {
        for dir in dirs {
            if let sprite = load(from: dir) {
                Log.app.info("sprite loaded from \(dir.path, privacy: .public) frames=\(sprite.frames.count)")
                return sprite
            }
        }
        Log.app.info("no assets found, using placeholder sprite")
        return PlaceholderSprite.make()
    }

    /// 单目录内按形态优先级加载：gif → idle_*.png 序列 → static/idle 单图 → 任意单图。
    static func load(from dir: URL) -> Sprite? {
        let fm = FileManager.default
        guard fm.fileExists(atPath: dir.path),
              let names = try? fm.contentsOfDirectory(atPath: dir.path) else { return nil }

        let lower = names.map { $0.lowercased() }

        // 1) GIF 优先
        let gifs = names.filter { $0.lowercased().hasSuffix(".gif") }
        if let gifName = gifs.first(where: { $0.lowercased() == "idle.gif" }) ?? gifs.sorted().first {
            return loadAnimated(url: dir.appendingPathComponent(gifName))
        }

        // 2) PNG 序列帧 idle_*.png（自然排序）
        let sequence = names.filter {
            let l = $0.lowercased()
            return l.hasPrefix("idle_") && (l.hasSuffix(".png") || l.hasSuffix(".jpg") || l.hasSuffix(".jpeg"))
        }
        if sequence.count > 1 {
            let sorted = sequence.sorted { naturalParts($0).lexicographicallyPrecedes(naturalParts($1)) }
            let frames = sorted.compactMap { decodeImage(url: dir.appendingPathComponent($0)) }
            if !frames.isEmpty {
                let durations = loadDurations(from: dir, base: "idle", count: frames.count)
                    ?? Array(repeating: defaultFrameDuration, count: frames.count)
                return Sprite(frames: frames, durations: durations)
            }
        }

        // 3) 静态图 static.png / idle.png
        for candidate in ["static.png", "idle.png", "static.gif", "idle.jpg", "static.jpg"] {
            let path = dir.appendingPathComponent(candidate)
            if fm.fileExists(atPath: path.path), let image = decodeImage(url: path) {
                return Sprite(frames: [image], durations: [3600])
            }
        }

        // 4) 目录内任意单张图片
        let imageExts: Set<String> = ["png", "jpg", "jpeg", "heic", "webp"]
        if let anyName = names.first(where: { imageExts.contains(($0 as NSString).pathExtension.lowercased()) }) {
            if let image = decodeImage(url: dir.appendingPathComponent(anyName)) {
                return Sprite(frames: [image], durations: [3600])
            }
        }

        _ = lower
        return nil
    }

    /// 与序列帧配套的每帧时长（由 Tools/make_sprites.swift 生成）。
    private static func loadDurations(from dir: URL, base: String, count: Int) -> [TimeInterval]? {
        let url = dir.appendingPathComponent("\(base)_durations.json")
        guard let data = try? Data(contentsOf: url),
              let values = try? JSONDecoder().decode([Double].self, from: data),
              values.count == count else { return nil }
        return values.map { max(0.02, $0) }
    }

    // MARK: - 解码

    /// 多帧动画（GIF / 动态 WebP 等 ImageIO 可解析的动画），逐帧时长取 GIF 元数据。
    static func loadAnimated(url: URL) -> Sprite? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        let count = CGImageSourceGetCount(source)
        guard count > 0 else { return nil }

        var frames: [CGImage] = []
        var durations: [TimeInterval] = []
        for index in 0..<count {
            guard let image = thumbnail(from: source, index: index) else { continue }
            frames.append(image)
            durations.append(frameDelay(source: source, index: index))
        }
        guard !frames.isEmpty else { return nil }
        return Sprite(frames: frames, durations: durations)
    }

    static func decodeImage(url: URL) -> CGImage? {
        guard let source = CGImageSourceCreateWithURL(url as CFURL, nil) else { return nil }
        return thumbnail(from: source, index: 0)
    }

    private static func thumbnail(from source: CGImageSource, index: Int) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxPixelSize,
            kCGImageSourceCreateThumbnailWithTransform: true,
        ]
        return CGImageSourceCreateThumbnailAtIndex(source, index, options as CFDictionary)
    }

    private static func frameDelay(source: CGImageSource, index: Int) -> TimeInterval {
        guard let props = CGImageSourceCopyPropertiesAtIndex(source, index, nil) as? [CFString: Any],
              let gif = props[kCGImagePropertyGIFDictionary] as? [CFString: Any] else {
            return defaultFrameDuration
        }
        if let delay = gif[kCGImagePropertyGIFUnclampedDelayTime] as? Double, delay > 0.02 {
            return delay
        }
        if let delay = gif[kCGImagePropertyGIFDelayTime] as? Double, delay > 0.02 {
            return delay
        }
        return defaultFrameDuration
    }

    // MARK: - 自然排序（idle_2 排在 idle_10 之前）

    static func naturalParts(_ name: String) -> [String] {
        var parts: [String] = []
        var current = ""
        var currentIsNumber = false

        for ch in name {
            let isNumber = ch.isNumber
            if isNumber != currentIsNumber, !current.isEmpty {
                parts.append(currentIsNumber ? String(format: "%09d", Int(current) ?? 0) : current)
                current = ""
            }
            currentIsNumber = isNumber
            current.append(ch)
        }
        if !current.isEmpty {
            parts.append(currentIsNumber ? String(format: "%09d", Int(current) ?? 0) : current)
        }
        return parts
    }
}
