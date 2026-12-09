import AppKit

/// 非激活窗口内仍能响应首次点击的按钮。
final class FirstMouseButton: NSButton {
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }
}

/// 甘雨主题的提醒气泡：霜白 → 冰蓝渐变卡片 + 头像 + 文案 + 喝水进度 + 两个按钮。
final class BubbleView: NSView {
    private let titleLabel = NSTextField(labelWithString: "")
    private let messageLabel = NSTextField(wrappingLabelWithString: "")
    private let progressLabel = NSTextField(labelWithString: "")
    private let avatarView = NSImageView()
    private let confirmButton = FirstMouseButton(title: "", target: nil, action: nil)
    private let snoozeButton = FirstMouseButton(title: "稍后提醒", target: nil, action: nil)

    private var onConfirm: (() -> Void)?
    private var onSnooze: (() -> Void)?
    private var onDismiss: (() -> Void)?
    private var progressValue: Double?

    private let tailHeight: CGFloat = 12

    private static let ink = NSColor(srgbRed: 0.17, green: 0.26, blue: 0.35, alpha: 1)
    private static let inkSoft = NSColor(srgbRed: 0.44, green: 0.54, blue: 0.62, alpha: 1)
    private static let ice = NSColor(srgbRed: 0.60, green: 0.83, blue: 0.95, alpha: 1)
    private static let iceDeep = NSColor(srgbRed: 0.33, green: 0.62, blue: 0.82, alpha: 1)
    private static let bottomTint = NSColor(srgbRed: 0.90, green: 0.955, blue: 0.99, alpha: 0.98)
    private static let gold = NSColor(srgbRed: 0.79, green: 0.63, blue: 0.37, alpha: 0.42)

    override init(frame: NSRect) {
        super.init(frame: frame)
        buildSubviews()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func configure(
        title: String,
        message: String,
        confirmButtonTitle: String,
        avatar: CGImage?,
        progressText: String?,
        progress: Double?,
        onConfirm: @escaping () -> Void,
        onSnooze: @escaping () -> Void,
        onDismiss: @escaping () -> Void
    ) {
        titleLabel.stringValue = title
        messageLabel.stringValue = message

        if let avatar, let face = Self.faceCrop(from: avatar) {
            avatarView.image = NSImage(cgImage: face, size: NSSize(width: face.width, height: face.height))
        } else {
            avatarView.image = NSImage(systemSymbolName: "snowflake", accessibilityDescription: nil)
        }

        progressLabel.stringValue = progressText ?? ""
        progressLabel.isHidden = progressText == nil
        progressValue = progressText == nil ? nil : progress

        confirmButton.attributedTitle = NSAttributedString(
            string: confirmButtonTitle,
            attributes: [
                .font: NSFont.systemFont(ofSize: 12.5, weight: .medium),
                .foregroundColor: NSColor.white,
            ]
        )
        snoozeButton.attributedTitle = NSAttributedString(
            string: "稍后提醒",
            attributes: [
                .font: NSFont.systemFont(ofSize: 12.5, weight: .medium),
                .foregroundColor: Self.ink,
            ]
        )

        self.onConfirm = onConfirm
        self.onSnooze = onSnooze
        self.onDismiss = onDismiss
        needsDisplay = true
    }

    private func configureButton(
        _ button: NSButton,
        background: NSColor,
        border: NSColor?,
        textColor: NSColor,
        action: Selector
    ) {
        button.isBordered = false
        button.wantsLayer = true
        button.layer?.backgroundColor = background.cgColor
        button.layer?.cornerRadius = 8
        button.layer?.masksToBounds = true
        if let border {
            button.layer?.borderWidth = 1
            button.layer?.borderColor = border.cgColor
        }
        button.contentTintColor = textColor
        button.target = self
        button.action = action
    }

    private func buildSubviews() {
        avatarView.imageScaling = .scaleProportionallyUpOrDown
        avatarView.wantsLayer = true
        avatarView.layer?.cornerRadius = 27
        avatarView.layer?.masksToBounds = true
        avatarView.layer?.borderWidth = 1.5
        avatarView.layer?.borderColor = NSColor.white.withAlphaComponent(0.9).cgColor
        addSubview(avatarView)

        titleLabel.font = NSFont(name: "STSongti-SC-Regular", size: 16)
            ?? .systemFont(ofSize: 15, weight: .semibold)
        titleLabel.textColor = Self.ink
        addSubview(titleLabel)

        messageLabel.font = .systemFont(ofSize: 12.5)
        messageLabel.textColor = Self.inkSoft
        messageLabel.maximumNumberOfLines = 2
        addSubview(messageLabel)

        progressLabel.font = .systemFont(ofSize: 11.5)
        progressLabel.textColor = Self.inkSoft
        addSubview(progressLabel)

        configureButton(
            confirmButton,
            background: Self.iceDeep,
            border: nil,
            textColor: .white,
            action: #selector(confirmTapped)
        )
        configureButton(
            snoozeButton,
            background: NSColor.white.withAlphaComponent(0.78),
            border: Self.ice.withAlphaComponent(0.9),
            textColor: Self.ink,
            action: #selector(snoozeTapped)
        )
        addSubview(confirmButton)
        addSubview(snoozeButton)

        let top = bounds.height - tailHeight
        avatarView.frame = NSRect(x: 18, y: top - 16 - 54, width: 54, height: 54)
        titleLabel.frame = NSRect(x: 86, y: top - 16 - 24, width: bounds.width - 86 - 18, height: 24)
        messageLabel.frame = NSRect(x: 86, y: top - 16 - 24 - 6 - 38, width: bounds.width - 86 - 18, height: 38)
        progressLabel.frame = NSRect(x: 86, y: top - 16 - 24 - 6 - 38 - 8 - 16, width: bounds.width - 86 - 18, height: 16)

        let buttonHeight: CGFloat = 26
        let buttonY = tailHeight + 14
        let confirmWidth: CGFloat = 84
        confirmButton.frame = NSRect(
            x: bounds.width - 18 - confirmWidth, y: buttonY,
            width: confirmWidth, height: buttonHeight
        )
        snoozeButton.frame = NSRect(
            x: bounds.width - 18 - confirmWidth - 8 - 92, y: buttonY,
            width: 92, height: buttonHeight
        )
    }

    override func mouseDown(with event: NSEvent) {
        onDismiss?()
    }

    // MARK: - 绘制

    override func draw(_ dirtyRect: NSRect) {
        let cardRect = NSRect(
            x: 0.5, y: tailHeight,
            width: bounds.width - 1, height: bounds.height - tailHeight - 0.5
        )
        let card = NSBezierPath(roundedRect: cardRect, xRadius: 16, yRadius: 16)
        let midX = bounds.midX
        let tailBase = tailHeight

        let tail = NSBezierPath()
        tail.move(to: NSPoint(x: midX - 10, y: tailBase + 0.5))
        tail.curve(
            to: NSPoint(x: midX, y: 1),
            controlPoint1: NSPoint(x: midX - 5, y: tailHeight * 0.25),
            controlPoint2: NSPoint(x: midX - 3, y: 1.5)
        )
        tail.curve(
            to: NSPoint(x: midX + 10, y: tailBase + 0.5),
            controlPoint1: NSPoint(x: midX + 3, y: 1.5),
            controlPoint2: NSPoint(x: midX + 5, y: tailHeight * 0.25)
        )
        tail.close()

        let gradient = NSGradient(
            starting: NSColor(srgbRed: 1.0, green: 1.0, blue: 1.0, alpha: 0.99),
            ending: Self.bottomTint
        )
        gradient?.draw(in: card, angle: -90)
        Self.bottomTint.setFill()
        tail.fill()

        // 顶部柔光
        NSGraphicsContext.saveGraphicsState()
        card.addClip()
        if let sheen = NSGradient(colors: [
            NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.45),
            NSColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.0),
        ]) {
            sheen.draw(
                in: NSRect(x: cardRect.minX, y: cardRect.midY, width: cardRect.width, height: cardRect.height / 2),
                angle: -90
            )
        }
        NSGraphicsContext.restoreGraphicsState()

        // 冰蓝外框
        Self.ice.setStroke()
        card.lineWidth = 1
        card.stroke()
        tail.lineWidth = 1
        tail.stroke()

        // 抹平尾巴衔接处
        Self.bottomTint.setFill()
        NSRect(x: midX - 9.5, y: tailBase - 1, width: 19, height: 2.5).fill()

        // 金色内线
        let innerRect = cardRect.insetBy(dx: 3, dy: 3)
        let inner = NSBezierPath(roundedRect: innerRect, xRadius: 13, yRadius: 13)
        Self.gold.setStroke()
        inner.lineWidth = 0.6
        inner.stroke()

        // 喝水进度条
        if progressValue != nil, !progressLabel.isHidden {
            let barRect = NSRect(
                x: 86, y: progressLabel.frame.minY - 11,
                width: bounds.width - 86 - 18, height: 5
            )
            let track = NSBezierPath(roundedRect: barRect, xRadius: 2.5, yRadius: 2.5)
            Self.ice.withAlphaComponent(0.25).setFill()
            track.fill()

            let fraction = min(1, max(0, progressValue ?? 0))
            if fraction > 0 {
                let fillRect = NSRect(
                    x: barRect.minX, y: barRect.minY,
                    width: max(barRect.height, barRect.width * CGFloat(fraction)),
                    height: barRect.height
                )
                let fill = NSBezierPath(roundedRect: fillRect, xRadius: 2.5, yRadius: 2.5)
                (fraction >= 1 ? Self.gold : Self.iceDeep).setFill()
                fill.fill()
            }
        }

        // 右上角冰晶
        drawSparkle(center: NSPoint(x: cardRect.maxX - 16, y: cardRect.maxY - 16), radius: 3.4)
    }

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
        Self.ice.withAlphaComponent(0.6).setFill()
        sparkle.fill()
    }

    // MARK: - 动作

    @objc private func confirmTapped() {
        onConfirm?()
    }

    @objc private func snoozeTapped() {
        onSnooze?()
    }

    // MARK: - 头像裁剪

    /// 从立绘上裁出脸部做圆形头像（与对话面板相同的比例）。
    private static func faceCrop(from image: CGImage) -> CGImage? {
        let w = CGFloat(image.width)
        let h = CGFloat(image.height)
        guard w > 20, h > 20 else { return nil }
        // 近方形一般是圆形/头像型宠物（含程序生成的占位精灵），整张取正方形即可；
        // 竖构图立绘才按人物脸部位置裁切。
        if w / h > 0.9 {
            let s = min(w, h)
            return image.cropping(to: CGRect(x: (w - s) / 2, y: (h - s) / 2, width: s, height: s).integral)
        }
        let side = min(w * 0.34, h * 0.34)
        let center = CGPoint(x: w * 0.445, y: h * 0.27)
        let rect = CGRect(x: center.x - side / 2, y: center.y - side / 2, width: side, height: side)
            .intersection(CGRect(x: 0, y: 0, width: w, height: h)).integral
        guard rect.width > 10 else { return nil }
        return image.cropping(to: rect)
    }
}
