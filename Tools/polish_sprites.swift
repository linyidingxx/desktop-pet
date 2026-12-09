// 素材画质打磨（一次性工具）：
//   swift Tools/polish_sprites.swift <assetDir> <stagingDir> [--normalize-only base1,base2]
//
// 处理内容：
//   1) 统一画布：所有素材输出为 381×512，底部对齐、水平按头部质心对齐到待机图
//   2) 内部半透明硬化：轮廓内部 alpha<250 → 255（颜色取最近不透明像素）
//   3) 边缘去污：轮廓外 3px 内的半透明像素颜色用最近内部颜色替换（去白边/紫边）
//   4) 背景残留：清除与主体不连通的孤立不透明组件
// 输出到 stagingDir/<base>/，并生成橙色/洋红合成图与 report.csv；不改动原始素材。

import AppKit
import Foundation
import ImageIO

let canvasW = 381
let canvasH = 512
let assetDir = CommandLine.arguments[1]
let stagingDir = CommandLine.arguments[2]
let bases = ["static", "jump", "walk", "stretch", "cry", "happy"]
var normalizeOnly: Set<String> = []
if let i = CommandLine.arguments.firstIndex(of: "--normalize-only"), i + 1 < CommandLine.arguments.count {
    normalizeOnly = Set(CommandLine.arguments[i + 1].split(separator: ",").map(String.init))
}

struct Img {
    var w: Int
    var h: Int
    var px: [UInt8]  // straight RGBA, row 0 = top
}

// MARK: - 读图 / 写图

func loadStraight(_ path: String) -> Img? {
    guard let src = CGImageSourceCreateWithURL(URL(fileURLWithPath: path) as CFURL, nil),
          let img = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return nil }
    let w = img.width, h = img.height
    var buf = [UInt8](repeating: 0, count: w * h * 4)
    buf.withUnsafeMutableBytes { b in
        let ctx = CGContext(data: b.baseAddress, width: w, height: h,
                            bitsPerComponent: 8, bytesPerRow: w * 4,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.interpolationQuality = .high
        ctx.draw(img, in: CGRect(x: 0, y: 0, width: w, height: h))
    }
    // 反预乘回 straight alpha
    for i in 0..<(w * h) {
        let a = Int(buf[i * 4 + 3])
        guard a > 0, a < 255 else { continue }
        for c in 0..<3 {
            buf[i * 4 + c] = UInt8(min(255, (Int(buf[i * 4 + c]) * 255 + a / 2) / a))
        }
    }
    return Img(w: w, h: h, px: buf)
}

func writePNG(_ img: Img, to path: String) -> Bool {
    var buf = img.px
    // straight → premultiplied
    for i in 0..<(img.w * img.h) {
        let a = Int(buf[i * 4 + 3])
        guard a < 255 else { continue }
        for c in 0..<3 {
            buf[i * 4 + c] = UInt8((Int(buf[i * 4 + c]) * a + 127) / 255)
        }
    }
    return buf.withUnsafeMutableBufferPointer { bp -> Bool in
        guard let ctx = CGContext(data: bp.baseAddress, width: img.w, height: img.h,
                                  bitsPerComponent: 8, bytesPerRow: img.w * 4,
                                  space: CGColorSpaceCreateDeviceRGB(),
                                  bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue),
              let cg = ctx.makeImage(),
              let dest = CGImageDestinationCreateWithURL(URL(fileURLWithPath: path) as CFURL, "public.png" as CFString, 1, nil)
        else { return false }
        CGImageDestinationAddImage(dest, cg, nil)
        return CGImageDestinationFinalize(dest)
    }
}

/// 把一帧画进 381×512 画布（等比缩放到高 512，水平居中 + 平移 shift）
func renderIntoCanvas(_ src: Img, shift: Int) -> Img? {
    let scale = Double(canvasH) / Double(src.h)
    let scaledW = Int((Double(src.w) * scale).rounded())
    let x = (canvasW - scaledW) / 2 + shift
    var buf = [UInt8](repeating: 0, count: canvasW * canvasH * 4)
    buf.withUnsafeMutableBytes { b in
        let ctx = CGContext(data: b.baseAddress, width: canvasW, height: canvasH,
                            bitsPerComponent: 8, bytesPerRow: canvasW * 4,
                            space: CGColorSpaceCreateDeviceRGB(),
                            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
        ctx.interpolationQuality = .high
        // 以 straight 数据建图 → 画进预乘上下文
        var pre = src.px
        for i in 0..<(src.w * src.h) {
            let a = Int(pre[i * 4 + 3])
            guard a < 255 else { continue }
            for c in 0..<3 { pre[i * 4 + c] = UInt8((Int(pre[i * 4 + c]) * a + 127) / 255) }
        }
        pre.withUnsafeMutableBufferPointer { pp in
            let srcCtx = CGContext(data: pp.baseAddress, width: src.w, height: src.h,
                                   bitsPerComponent: 8, bytesPerRow: src.w * 4,
                                   space: CGColorSpaceCreateDeviceRGB(),
                                   bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue)!
            ctx.draw(srcCtx.makeImage()!, in: CGRect(x: x, y: 0, width: scaledW, height: canvasH))
        }
    }
    for i in 0..<(canvasW * canvasH) {
        let a = Int(buf[i * 4 + 3])
        guard a > 0, a < 255 else { continue }
        for c in 0..<3 { buf[i * 4 + c] = UInt8(min(255, (Int(buf[i * 4 + c]) * 255 + a / 2) / a)) }
    }
    return Img(w: canvasW, h: canvasH, px: buf)
}

// MARK: - 基础分析

func alphaStats(_ img: Img) -> (minX: Int, maxX: Int, minY: Int, maxY: Int) {
    var s = (minX: img.w, maxX: -1, minY: img.h, maxY: -1)
    for y in 0..<img.h {
        for x in 0..<img.w where img.px[(y * img.w + x) * 4 + 3] > 24 {
            s.minX = min(s.minX, x); s.maxX = max(s.maxX, x)
            s.minY = min(s.minY, y); s.maxY = max(s.maxY, y)
        }
    }
    return s
}

/// 头部区域（上方 30%）的 alpha 加权质心 X
func headCentroidX(_ img: Img) -> Double {
    var sum = 0.0, weight = 0.0
    let rows = Int(Double(img.h) * 0.30)
    for y in 0..<rows {
        for x in 0..<img.w {
            let a = Double(img.px[(y * img.w + x) * 4 + 3])
            if a > 24 { sum += a * Double(x); weight += a }
        }
    }
    return weight > 0 ? sum / weight : Double(img.w) / 2
}

func erode(_ mask: [Bool], w: Int, h: Int, radius: Int) -> [Bool] {
    var cur = mask
    for _ in 0..<radius {
        var next = cur
        for y in 1..<(h - 1) {
            for x in 1..<(w - 1) {
                let q = y * w + x
                if cur[q] && (!cur[q - 1] || !cur[q + 1] || !cur[q - w] || !cur[q + w]) { next[q] = false }
            }
        }
        cur = next
    }
    return cur
}

/// BFS 最近颜色传播（8 邻域，最多 maxDist 步）
func nearestColor(from sources: [Bool], img: Img, maxDist: Int) -> (dist: [Int], color: [UInt8]) {
    let w = img.w, h = img.h
    var dist = [Int](repeating: Int.max, count: w * h)
    var color = [UInt8](repeating: 0, count: w * h * 3)
    var queue: [Int] = []
    queue.reserveCapacity(w * h / 4)
    for p in 0..<(w * h) where sources[p] {
        dist[p] = 0
        color[p * 3] = img.px[p * 4]
        color[p * 3 + 1] = img.px[p * 4 + 1]
        color[p * 3 + 2] = img.px[p * 4 + 2]
        queue.append(p)
    }
    var head = 0
    while head < queue.count {
        let p = queue[head]; head += 1
        let d = dist[p]
        guard d < maxDist else { continue }
        let x = p % w, y = p / w
        for dy in -1...1 {
            for dx in -1...1 {
                if dx == 0 && dy == 0 { continue }
                let nx = x + dx, ny = y + dy
                if nx < 0 || nx >= w || ny < 0 || ny >= h { continue }
                let q = ny * w + nx
                if dist[q] > d + 1 {
                    dist[q] = d + 1
                    color[q * 3] = color[p * 3]
                    color[q * 3 + 1] = color[p * 3 + 1]
                    color[q * 3 + 2] = color[p * 3 + 2]
                    queue.append(q)
                }
            }
        }
    }
    return (dist, color)
}

// MARK: - 逐帧修复

func polish(_ img: Img) -> (Img, semiBefore: Int, semiAfter: Int) {
    let w = img.w, h = img.h
    var out = img
    var opaque = [Bool](repeating: false, count: w * h)
    var semiBefore = 0
    for p in 0..<(w * h) {
        opaque[p] = out.px[p * 4 + 3] > 24
    }
    let interior = erode(opaque, w: w, h: h, radius: 2)
    for p in 0..<(w * h) where interior[p] && out.px[p * 4 + 3] < 250 {
        semiBefore += 1
    }

    // 1) 内部半透明硬化（低 alpha 颜色取最近不透明像素）
    var fullyOpaque = [Bool](repeating: false, count: w * h)
    for p in 0..<(w * h) { fullyOpaque[p] = out.px[p * 4 + 3] >= 250 }
    let nearestOpaque = nearestColor(from: fullyOpaque, img: out, maxDist: 16)
    for p in 0..<(w * h) where interior[p] {
        let a = out.px[p * 4 + 3]
        guard a < 250 else { continue }
        if a < 200 && nearestOpaque.dist[p] < Int.max {
            out.px[p * 4] = nearestOpaque.color[p * 3]
            out.px[p * 4 + 1] = nearestOpaque.color[p * 3 + 1]
            out.px[p * 4 + 2] = nearestOpaque.color[p * 3 + 2]
        }
        out.px[p * 4 + 3] = 255
    }

    // 2) 封闭小空洞（≤300px）补色
    for p in 0..<(w * h) { opaque[p] = out.px[p * 4 + 3] > 24 }
    var reach = [Bool](repeating: false, count: w * h)
    var queue: [Int] = []
    for x in 0..<w {
        for y in [0, h - 1] {
            let p = y * w + x
            if !opaque[p] && !reach[p] { reach[p] = true; queue.append(p) }
        }
    }
    for y in 0..<h {
        for x in [0, w - 1] {
            let p = y * w + x
            if !opaque[p] && !reach[p] { reach[p] = true; queue.append(p) }
        }
    }
    var head = 0
    while head < queue.count {
        let p = queue[head]; head += 1
        let x = p % w, y = p / w
        for (dx, dy) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
            let nx = x + dx, ny = y + dy
            if nx < 0 || nx >= w || ny < 0 || ny >= h { continue }
            let q = ny * w + nx
            if !opaque[q] && !reach[q] { reach[q] = true; queue.append(q) }
        }
    }
    var seen = [Bool](repeating: false, count: w * h)
    for start in 0..<(w * h) where !opaque[start] && !reach[start] && !seen[start] {
        var comp: [Int] = []
        seen[start] = true
        queue = [start]
        head = 0
        while head < queue.count {
            let p = queue[head]; head += 1
            comp.append(p)
            let x = p % w, y = p / w
            for dy in -1...1 {
                for dx in -1...1 {
                    if dx == 0 && dy == 0 { continue }
                    let nx = x + dx, ny = y + dy
                    if nx < 0 || nx >= w || ny < 0 || ny >= h { continue }
                    let q = ny * w + nx
                    if !opaque[q] && !reach[q] && !seen[q] { seen[q] = true; queue.append(q) }
                }
            }
        }
        if comp.count <= 300 {
            for p in comp {
                if nearestOpaque.dist[p] < Int.max {
                    out.px[p * 4] = nearestOpaque.color[p * 3]
                    out.px[p * 4 + 1] = nearestOpaque.color[p * 3 + 1]
                    out.px[p * 4 + 2] = nearestOpaque.color[p * 3 + 2]
                }
                out.px[p * 4 + 3] = 255
            }
        }
    }

    // 3) 边缘去污：轮廓外 3px 内的半透明像素换成最近内部颜色，保留 alpha
    for p in 0..<(w * h) { opaque[p] = out.px[p * 4 + 3] >= 250 }
    let cleanInterior = erode(opaque, w: w, h: h, radius: 2)
    let edge = nearestColor(from: cleanInterior, img: out, maxDist: 4)
    for p in 0..<(w * h) {
        let a = out.px[p * 4 + 3]
        guard a > 0, a < 250, edge.dist[p] <= 3, edge.dist[p] < Int.max else { continue }
        out.px[p * 4] = edge.color[p * 3]
        out.px[p * 4 + 1] = edge.color[p * 3 + 1]
        out.px[p * 4 + 2] = edge.color[p * 3 + 2]
    }

    // 4) 孤立残点：与主体不连通、面积很小且离主体较远的可见组件清零
    var visible = [Bool](repeating: false, count: w * h)
    for p in 0..<(w * h) { visible[p] = out.px[p * 4 + 3] > 24 }
    var label = [Int](repeating: -1, count: w * h)
    var comps: [(area: Int, minX: Int, maxX: Int, minY: Int, maxY: Int, pixels: [Int])] = []
    for start in 0..<(w * h) where visible[start] && label[start] < 0 {
        var pixels: [Int] = []
        var minX = w, maxX = 0, minY = h, maxY = 0
        label[start] = comps.count
        queue = [start]
        head = 0
        while head < queue.count {
            let p = queue[head]; head += 1
            pixels.append(p)
            let x = p % w, y = p / w
            minX = min(minX, x); maxX = max(maxX, x); minY = min(minY, y); maxY = max(maxY, y)
            for dy in -1...1 {
                for dx in -1...1 {
                    if dx == 0 && dy == 0 { continue }
                    let nx = x + dx, ny = y + dy
                    if nx < 0 || nx >= w || ny < 0 || ny >= h { continue }
                    let q = ny * w + nx
                    if visible[q] && label[q] < 0 { label[q] = comps.count; queue.append(q) }
                }
            }
        }
        comps.append((pixels.count, minX, maxX, minY, maxY, pixels))
    }
    if let main = comps.max(by: { $0.area < $1.area }) {
        let slack = max(6, Int(Double(max(main.maxX - main.minX, main.maxY - main.minY)) * 0.04))
        for c in comps where c.area != main.area {
            let far = c.maxX < main.minX - slack || c.minX > main.maxX + slack
                || c.maxY < main.minY - slack || c.minY > main.maxY + slack
            if far && c.area < w * h / 200 {
                for p in c.pixels { out.px[p * 4 + 3] = 0 }
            }
        }
    }

    var semiAfter = 0
    for p in 0..<(w * h) where interior[p] && out.px[p * 4 + 3] < 250 { semiAfter += 1 }
    return (out, semiBefore, semiAfter)
}

// MARK: - 定点背景残留清除（坐标基于 381×512 画布）

enum ResidueKind {
    case city       // 暖色窗灯 / 青灰屋顶 / 暗红建筑
    case cityOlive  // 城市 + 草木（左下角地面）
    case pink       // 粉色背景窗
    case dark       // 暗色建筑/岩石（仅用于远离主体的区域）
    case grayscape  // 低饱和灰/黑建筑剪影（远离主体处）
}

struct ResidueRule {
    let rect: (Int, Int, Int, Int)  // x0, y0, x1, y1（左上原点）
    let kind: ResidueKind
}

let residueRules: [String: [Int: [ResidueRule]]] = [
    "happy": [
        1: [
            ResidueRule(rect: (0, 195, 130, 430), kind: .city),
            ResidueRule(rect: (0, 432, 100, 512), kind: .cityOlive),
            ResidueRule(rect: (0, 236, 62, 392), kind: .grayscape),
            ResidueRule(rect: (28, 326, 50, 354), kind: .dark),
        ],
        3: [ResidueRule(rect: (35, 190, 90, 258), kind: .pink)],
    ],
    "walk": [
        7: [ResidueRule(rect: (0, 190, 70, 310), kind: .dark)],
    ],
]

func isResidueColor(_ kind: ResidueKind, _ r: Int, _ g: Int, _ b: Int) -> Bool {
    let warm = r >= 130 && r - b >= 50 && g <= 185 && b <= 135 && r - g >= 25
    let maroon = r >= 80 && r <= 160 && g <= 105 && b >= 60 && b <= 125 && r - g >= 30 && r - b >= 15
    let teal = b >= g && g > r && b - r <= 50 && max(r, max(g, b)) <= 185 && max(r, max(g, b)) - min(r, min(g, b)) >= 8
    let olive = g >= r - 15 && b <= g - 14 && g >= 90 && r <= 180 && b <= 150
    let pink = r >= 150 && r - g >= 30 && b >= 90 && b - g >= 5 && g <= 165
    let dark = max(r, max(g, b)) <= 130
    let mn = min(r, min(g, b))
    let grayscape = max(r, max(g, b)) <= 200 && max(r, max(g, b)) - mn <= 60 && b - mn <= 40
    switch kind {
    case .city: return warm || maroon || teal
    case .cityOlive: return warm || maroon || teal || olive
    case .pink: return pink
    case .dark: return dark
    case .grayscape: return grayscape
    }
}

func applyResidueRules(_ base: String, frameIndex: Int, img: inout Img) -> Int {
    guard let rules = residueRules[base]?[frameIndex] else { return 0 }
    var removed = 0
    for rule in rules {
        let (x0, y0, x1, y1) = rule.rect
        for y in max(0, y0)..<min(img.h, y1) {
            for x in max(0, x0)..<min(img.w, x1) {
                let p = y * img.w + x
                guard img.px[p * 4 + 3] > 0 else { continue }
                let r = Int(img.px[p * 4]), g = Int(img.px[p * 4 + 1]), b = Int(img.px[p * 4 + 2])
                if isResidueColor(rule.kind, r, g, b) {
                    img.px[p * 4] = 0; img.px[p * 4 + 1] = 0; img.px[p * 4 + 2] = 0
                    img.px[p * 4 + 3] = 0
                    removed += 1
                }
            }
        }
    }
    return removed
}

// MARK: - 主流程

let fm = FileManager.default
try? fm.createDirectory(atPath: stagingDir, withIntermediateDirectories: true)
let allNames = (try? fm.contentsOfDirectory(atPath: assetDir)) ?? []

func framesFor(_ base: String) -> [String] {
    if base == "static" { return allNames.contains("static.png") ? ["static.png"] : [] }
    return allNames.filter { $0.hasPrefix(base + "_") && $0.hasSuffix(".png") }
        .sorted { SpriteOrder(naturalParts: $0) < SpriteOrder(naturalParts: $1) }
}

struct SpriteOrder: Comparable {
    let parts: [String]
    init(naturalParts name: String) {
        var parts: [String] = []
        var current = ""
        var isNum = false
        for ch in name {
            let n = ch.isNumber
            if n != isNum, !current.isEmpty {
                parts.append(isNum ? String(format: "%09d", Int(current) ?? 0) : current)
                current = ""
            }
            isNum = n
            current.append(ch)
        }
        if !current.isEmpty { parts.append(isNum ? String(format: "%09d", Int(current) ?? 0) : current) }
        self.parts = parts
    }
    static func < (l: SpriteOrder, r: SpriteOrder) -> Bool {
        l.parts.lexicographicallyPrecedes(r.parts)
    }
}

// 1) 先把待机图渲染到统一画布，作为对齐基准
var idleFrames: [Img] = []
for name in framesFor("static") {
    if let src = loadStraight(assetDir + "/" + name), let frame = renderIntoCanvas(src, shift: 0) {
        idleFrames.append(frame)
    }
}
guard let idleRef = idleFrames.first else {
    print("no static.png found")
    exit(1)
}
let idleHeadX = headCentroidX(idleRef)

var report = ["base,frame,w,h,bbox,headX,shift,semiBefore,semiAfter\n"]
for base in bases {
    let files = framesFor(base)
    guard !files.isEmpty else { print("skip \(base): no frames"); continue }

    // 第一遍：计算整段序列的头部质心中位数（static 自身对齐，不用平移）
    var positions: [Double] = []
    var sources: [Img] = []
    for name in files {
        guard let src = loadStraight(assetDir + "/" + name) else { continue }
        sources.append(src)
        if base != "static", let f = renderIntoCanvas(src, shift: 0) { positions.append(headCentroidX(f)) }
    }
    var shift = 0
    if base != "static", !positions.isEmpty {
        let sorted = positions.sorted()
        let median = sorted[sorted.count / 2]
        let desired = Int((idleHeadX - median).rounded())
        // 平移后不能把任何一帧推出画布
        var maxLeft = Int.max, maxRight = Int.max
        for src in sources {
            let scale = Double(canvasH) / Double(src.h)
            let scaledW = Int((Double(src.w) * scale).rounded())
            let pad = (canvasW - scaledW) / 2
            let s = alphaStats(src)
            if s.maxX < 0 { continue }
            let left = pad + Int((Double(s.minX) * scale).rounded())
            let right = canvasW - (pad + Int((Double(s.maxX + 1) * scale).rounded()))
            maxLeft = min(maxLeft, left)
            maxRight = min(maxRight, right)
        }
        shift = max(-max(0, maxLeft), min(max(0, maxRight), desired))
        if shift != desired { print("\(base): shift clamped \(desired) -> \(shift)") }
    }

    let outDir = stagingDir + "/" + base
    try? fm.createDirectory(atPath: outDir, withIntermediateDirectories: true)

    var processed: [Img] = []
    for (i, name) in files.enumerated() {
        guard i < sources.count, var frame = renderIntoCanvas(sources[i], shift: shift) else { continue }
        var semiBefore = 0, semiAfter = 0
        if !normalizeOnly.contains(base) {
            (frame, semiBefore, semiAfter) = polish(frame)
            let residue = applyResidueRules(base, frameIndex: i + 1, img: &frame)
            if residue > 0 { print("\(base) frame \(i + 1): residue removed \(residue) px") }
        }
        let outName = base == "static" ? "static.png" : name
        _ = writePNG(frame, to: outDir + "/" + outName)
        let bbox = alphaStats(frame)
        let hx = headCentroidX(frame)
        report.append("\(base),\(outName),\(frame.w),\(frame.h),\(bbox.minX)-\(bbox.maxX)x\(bbox.minY)-\(bbox.maxY),\(String(format: "%.1f", hx)),\(shift),\(semiBefore),\(semiAfter)\n")
        processed.append(frame)
    }
    print("\(base): frames=\(processed.count) shift=\(shift) -> \(outDir)")
}

try? report.joined().write(toFile: stagingDir + "/report.csv", atomically: true, encoding: .utf8)
print("done")
