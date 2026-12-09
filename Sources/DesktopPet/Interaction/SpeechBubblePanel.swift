import AppKit

/// 台词气泡：无边框、非激活、置顶，自动消失，点击可关闭。
@MainActor
final class SpeechBubblePanel: NSPanel {
    private var dismissTimer: Timer?

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: 280, height: 80),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary]
        hidesOnDeactivate = false
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }

    func show(text: String, near petFrame: NSRect, autoDismiss: TimeInterval) {
        let view = SpeechBubbleView(text: text)
        // 注意：先取尺寸再设为 contentView——赋值后窗口会把视图拉伸成当前窗口大小
        let size = view.fittingSize
        contentView = view
        setFrame(bubbleFrame(size: size, near: petFrame), display: true)

        // 直接显示：alpha 动画在显示器睡眠/未激活时可能停住，导致气泡透明看不见
        alphaValue = 1
        orderFrontRegardless()

        dismissTimer?.invalidate()
        let timer = Timer(timeInterval: autoDismiss, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.close() }
        }
        RunLoop.main.add(timer, forMode: .common)
        dismissTimer = timer
    }

    /// 宠物移动时让气泡跟着走（气泡已经显示时调用）
    func reposition(near petFrame: NSRect?) {
        guard isVisible, let petFrame, let view = contentView else { return }
        setFrame(bubbleFrame(size: view.fittingSize, near: petFrame), display: false)
    }

    /// 视图四周有透明边距（给阴影和背光留白），窗口相应下移，尾巴尖端仍贴着宠物
    private func bubbleFrame(size: NSSize, near petFrame: NSRect) -> NSRect {
        let frame = NSRect(
            x: petFrame.midX - size.width / 2,
            y: petFrame.maxY + 4 - SpeechBubbleView.margin,
            width: size.width,
            height: size.height
        )
        let screen = ScreenGeometry.screen(containing: NSPoint(x: petFrame.midX, y: petFrame.midY))
        return ScreenGeometry.clamp(frame, to: screen.visibleFrame)
    }

    override func close() {
        dismissTimer?.invalidate()
        dismissTimer = nil
        orderOut(nil)
        contentView = nil
    }
}

/// 台词气泡视图：霜白 → 冰蓝渐变卡片，冰蓝外框 + 金色内线双层描边，
/// 角落有淡雅的祥云纹样，右上角点缀一枚冰晶。
final class SpeechBubbleView: NSView {
    /// 透明边距（留给投影）
    static let margin: CGFloat = 12

    private let textView: BubbleTextView
    private let tailHeight: CGFloat = 10
    private let horizontalPadding: CGFloat = 18
    private let verticalPadding: CGFloat = 13
    private let maxTextWidth: CGFloat = 272
    private let bodyRadius: CGFloat = 15

    private static let inkColor = NSColor(srgbRed: 0.17, green: 0.26, blue: 0.35, alpha: 1)
    private static let borderColor = NSColor(srgbRed: 0.60, green: 0.83, blue: 0.95, alpha: 0.95)
    private static let bottomTint = NSColor(srgbRed: 0.90, green: 0.955, blue: 0.99, alpha: 0.98)
    private static let cloudColor = NSColor(srgbRed: 0.33, green: 0.61, blue: 0.82, alpha: 0.22)
    private static let goldColor = NSColor(srgbRed: 0.79, green: 0.63, blue: 0.37, alpha: 0.42)

    var onTap: (() -> Void)?

    init(text: String) {
        let paragraph = NSMutableParagraphStyle()
        paragraph.alignment = .center
        paragraph.lineSpacing = 3
        paragraph.lineBreakMode = .byWordWrapping
        let attributes: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 13.5),
            .foregroundColor: Self.inkColor,
            .paragraphStyle: paragraph,
            .kern: 0.2,
        ]
        let attributed = NSAttributedString(string: text, attributes: attributes)

        // 自己绘制文本，绕开 NSTextField 的内部留白与截断问题
        let singleLineWidth = ceil(attributed.size().width)
        let textWidth = min(maxTextWidth, singleLineWidth)
        let textHeight = ceil(attributed.boundingRect(
            with: CGSize(width: textWidth, height: 10_000),
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        ).height) + 2

        textView = BubbleTextView(attributed: attributed)

        let m = Self.margin
        let width = max(132, textWidth + horizontalPadding * 2 + m * 2)
        let height = max(72, textHeight + verticalPadding * 2 + tailHeight + m * 2)

        super.init(frame: .zero)
        setFrameSize(NSSize(width: width, height: height))
        textView.frame = NSRect(
            x: m + horizontalPadding,
            y: m + tailHeight + verticalPadding,
            width: width - m * 2 - horizontalPadding * 2,
            height: textHeight
        )
        addSubview(textView)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var fittingSize: NSSize { frame.size }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func draw(_ dirtyRect: NSRect) {
        let m = Self.margin
        let cardRect = NSRect(
            x: m, y: m + tailHeight,
            width: bounds.width - m * 2,
            height: bounds.height - m * 2 - tailHeight
        )
        let card = NSBezierPath(roundedRect: cardRect, xRadius: bodyRadius, yRadius: bodyRadius)
        let midX = bounds.midX

        // 尾巴：两段弧线从卡片底部收拢，指向宠物头顶
        let tailBase = m + tailHeight
        let tail = NSBezierPath()
        tail.move(to: NSPoint(x: midX - 8, y: tailBase + 0.5))
        tail.curve(
            to: NSPoint(x: midX, y: m + 1),
            controlPoint1: NSPoint(x: midX - 4, y: m + tailHeight * 0.25),
            controlPoint2: NSPoint(x: midX - 2.5, y: m + 1.5)
        )
        tail.curve(
            to: NSPoint(x: midX + 8, y: tailBase + 0.5),
            controlPoint1: NSPoint(x: midX + 2.5, y: m + 1.5),
            controlPoint2: NSPoint(x: midX + 4, y: m + tailHeight * 0.25)
        )
        tail.close()

        // 柔和投影（利用四周透明边距）
        NSGraphicsContext.saveGraphicsState()
        let shadow = NSShadow()
        shadow.shadowColor = NSColor(srgbRed: 0.12, green: 0.28, blue: 0.40, alpha: 0.22)
        shadow.shadowBlurRadius = 12
        shadow.shadowOffset = NSSize(width: 0, height: -2)
        shadow.set()
        NSColor.white.setFill()
        card.fill()
        tail.fill()
        NSGraphicsContext.restoreGraphicsState()

        // 霜白 → 冰蓝
        let gradient = NSGradient(
            starting: NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.99),
            ending: Self.bottomTint
        )
        gradient?.draw(in: card, angle: -90)
        Self.bottomTint.setFill()
        tail.fill()

        // 顶部一层柔光
        NSGraphicsContext.saveGraphicsState()
        card.addClip()
        let sheenColors = [
            NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.5),
            NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.0),
        ]
        if let sheen = NSGradient(colors: sheenColors) {
            sheen.draw(
                in: NSRect(
                    x: cardRect.minX,
                    y: cardRect.midY,
                    width: cardRect.width,
                    height: cardRect.height / 2
                ),
                angle: -90
            )
        }
        NSGraphicsContext.restoreGraphicsState()

        // 祥云暗纹
        NSGraphicsContext.saveGraphicsState()
        card.addClip()
        drawCloudPattern(in: cardRect)
        NSGraphicsContext.restoreGraphicsState()

        // 外框（冰蓝）
        Self.borderColor.setStroke()
        card.lineWidth = 1
        card.stroke()
        tail.lineWidth = 1
        tail.stroke()

        // 抹平尾巴与卡片衔接处的一段描边
        Self.bottomTint.setFill()
        NSRect(x: midX - 7.5, y: tailBase - 1, width: 15, height: 2.5).fill()

        // 内层金色细线
        let innerRect = cardRect.insetBy(dx: 3, dy: 3)
        let inner = NSBezierPath(
            roundedRect: innerRect,
            xRadius: bodyRadius - 2.5,
            yRadius: bodyRadius - 2.5
        )
        Self.goldColor.setStroke()
        inner.lineWidth = 0.6
        inner.stroke()

        // 右上角冰晶
        drawSparkle(center: NSPoint(x: cardRect.maxX - 14, y: cardRect.maxY - 14), radius: 3.2)
    }

    // MARK: - 云纹

    private func drawCloudPattern(in rect: NSRect) {
        let scale = max(0.65, min(1.0, rect.height / 88))
        Self.cloudColor.setStroke()

        // 左下：两卷相连的祥云
        drawCloud(
            center: NSPoint(x: rect.minX + 34 * scale, y: rect.minY + 24 * scale),
            radius: 13 * scale,
            mirrored: false
        )
        // 右下：一小段云气
        drawCloud(
            center: NSPoint(x: rect.maxX - 40 * scale, y: rect.minY + 18 * scale),
            radius: 8 * scale,
            mirrored: true
        )
        // 右上：冰晶旁的一缕云气
        drawCloud(
            center: NSPoint(x: rect.maxX - 34 * scale, y: rect.maxY - 26 * scale),
            radius: 6 * scale,
            mirrored: true
        )
    }

    private func drawCloud(center: CGPoint, radius: CGFloat, mirrored: Bool) {
        let direction: CGFloat = mirrored ? -1 : 1

        drawSpiral(
            center: CGPoint(x: center.x - radius * 0.95, y: center.y - radius * 0.1),
            radius: radius * 0.62,
            direction: direction
        )
        drawSpiral(
            center: CGPoint(x: center.x + radius * 0.65, y: center.y + radius * 0.25),
            radius: radius * 0.45,
            direction: -direction
        )

        // 连接两卷的云浪
        let band = NSBezierPath()
        band.lineWidth = 1.2
        band.lineCapStyle = .round
        band.move(to: CGPoint(x: center.x - radius * 1.5, y: center.y - radius * 0.55))
        band.curve(
            to: CGPoint(x: center.x + radius * 1.2, y: center.y - radius * 0.35),
            controlPoint1: CGPoint(x: center.x - radius * 0.6, y: center.y - radius * 1.2),
            controlPoint2: CGPoint(x: center.x + radius * 0.3, y: center.y + radius * 0.5)
        )
        band.stroke()
    }

    private func drawSpiral(center: CGPoint, radius: CGFloat, direction: CGFloat) {
        let spiral = NSBezierPath()
        let turns: CGFloat = 1.45
        let steps = 48
        for i in 0...steps {
            let t = CGFloat(i) / CGFloat(steps)
            let angle = direction * (t * turns * 2 * .pi)
            let r = radius * (1 - 0.74 * t)
            let point = CGPoint(x: center.x + r * cos(angle), y: center.y + r * sin(angle))
            if i == 0 {
                spiral.move(to: point)
            } else {
                spiral.line(to: point)
            }
        }
        spiral.lineWidth = 1.2
        spiral.lineCapStyle = .round
        spiral.stroke()
    }

    // MARK: - 冰晶

    private func drawSparkle(center: CGPoint, radius r: CGFloat) {
        let sparkle = NSBezierPath()
        sparkle.move(to: NSPoint(x: center.x, y: center.y - r))
        sparkle.line(to: NSPoint(x: center.x + r * 0.22, y: center.y - r * 0.22))
        sparkle.line(to: NSPoint(x: center.x + r, y: center.y))
        sparkle.line(to: NSPoint(x: center.x + r * 0.22, y: center.y + r * 0.22))
        sparkle.line(to: NSPoint(x: center.x, y: center.y + r))
        sparkle.line(to: NSPoint(x: center.x - r * 0.22, y: center.y + r * 0.22))
        sparkle.line(to: NSPoint(x: center.x - r, y: center.y))
        sparkle.line(to: NSPoint(x: center.x - r * 0.22, y: center.y - r * 0.22))
        sparkle.close()
        Self.borderColor.withAlphaComponent(0.6).setFill()
        sparkle.fill()
    }

    override func mouseDown(with event: NSEvent) {
        onTap?()
    }
}

/// 单独用一个翻转到「上为下」的视图绘制多行文本，
/// 保证换行与高度测量一致，不会被单元格内边距截断。
private final class BubbleTextView: NSView {
    private let attributed: NSAttributedString

    init(attributed: NSAttributedString) {
        self.attributed = attributed
        super.init(frame: .zero)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override var isFlipped: Bool { true }

    override func hitTest(_ point: NSPoint) -> NSView? { nil }

    override func draw(_ dirtyRect: NSRect) {
        attributed.draw(
            with: bounds,
            options: [.usesLineFragmentOrigin, .usesFontLeading]
        )
    }
}
