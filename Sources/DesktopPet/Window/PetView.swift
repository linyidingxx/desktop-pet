import AppKit

/// 绘制精灵并处理拖动/点击。
enum PetExpression {
    case normal, cry, happy, jump, walk, stretch
}

@MainActor
final class PetView: NSView {
    /// 立绘四周留出的透明边距（用于身后的背光）
    static let glowMargin: CGFloat = 24

    let sprite: Sprite
    /// 可选的表情素材（cry.png / happy.png），存在时切换整张图
    let stateSprites: [PetExpression: Sprite]
    /// 无 cry 素材时，基于基础图程序生成哭脸
    private let generatedCrySprite: Sprite?
    private(set) var expression: PetExpression = .normal
    private var currentFrame = 0

    var onClick: (() -> Void)?
    var onDragMove: ((NSPoint) -> Void)?
    var onDragEnd: ((NSPoint) -> Void)?
    /// 右键唤出环绕动作菜单
    var onRightClick: (() -> Void)?

    private var dragStartMouse = NSPoint.zero
    private var dragStartWindow = NSPoint.zero
    private var didDrag = false

    // MARK: - 哭泣表情（在立绘上叠加眼泪动画）

    private(set) var isSad = false
    private var sparkleLayers: [CAShapeLayer] = []

    func setSad(_ sad: Bool) {
        guard sad != isSad else { return }
        isSad = sad
        if sad {
            if let cry = stateSprites[.cry], cry.frames.count > 1 {
                // AI 哭泣序列本身带泪光，播完后停在最后一帧继续哭，
                // 不再叠加按旧立绘坐标校准的程序化泪花。
                cancelAction()
                playOneShot(cry, expression: .cry, holdLastFrame: true)
            } else {
                cancelAction()
                if stateSprites[.cry] != nil || generatedCrySprite != nil {
                    expression = .cry
                    needsDisplay = true
                }
                addEyeSparkles()
            }
        } else {
            cancelAction()
            expression = .normal
            removeEyeSparkles()
            needsDisplay = true
        }
    }

    /// 眼睛位置按当前立绘实测校准（2% 标尺测量）：
    /// 左右眼中心约在画面宽度的 40% / 50%、高度的 76% 处。
    /// 换素材后如位置不合适，调整这些比例即可。
    private static let eyeAnchors: [(CGFloat, CGFloat)] = [(0.400, 0.760), (0.500, 0.760)]

    /// 哭泣时在眼睛里闪烁的泪花（脉动的星形光点）
    private func addEyeSparkles() {
        guard sparkleLayers.isEmpty else { return }

        // (相对x, 相对y, 半径) —— 每只眼睛两个光点，交错闪烁
        // 窗口约 145pt 宽，眼睛直径约 8pt：光点半径控制在 2.5pt 内，避免糊住整只眼睛
        let sparkles: [(CGFloat, CGFloat, CGFloat)] = [
            (0.392, 0.753, 2.4),
            (0.410, 0.745, 1.5),
            (0.492, 0.753, 2.4),
            (0.510, 0.745, 1.5),
        ]

        for (index, spec) in sparkles.enumerated() {
            let sparkle = CAShapeLayer()
            sparkle.path = Self.starPath(radius: spec.2)
            sparkle.fillColor = NSColor(calibratedRed: 0.88, green: 0.96, blue: 1.0, alpha: 1.0).cgColor
            sparkle.shadowColor = NSColor(calibratedRed: 0.70, green: 0.88, blue: 1.0, alpha: 1.0).cgColor
            sparkle.shadowRadius = 2.5
            sparkle.shadowOpacity = 0.9
            sparkle.shadowOffset = .zero
            sparkle.position = NSPoint(x: bounds.width * spec.0, y: bounds.height * spec.1)
            layer?.addSublayer(sparkle)
            sparkleLayers.append(sparkle)

            let scale = CAKeyframeAnimation(keyPath: "transform.scale")
            scale.values = [0, 1.15, 0.85, 0]
            scale.keyTimes = [0, 0.3, 0.65, 1]
            scale.duration = 1.7
            scale.repeatCount = .infinity
            scale.beginTime = CACurrentMediaTime() + Double(index) * 0.42
            scale.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)

            let fade = CAKeyframeAnimation(keyPath: "opacity")
            fade.values = [0, 1, 0.85, 0]
            fade.keyTimes = [0, 0.3, 0.65, 1]
            fade.duration = 1.7
            fade.repeatCount = .infinity
            fade.beginTime = CACurrentMediaTime() + Double(index) * 0.42

            sparkle.add(scale, forKey: "sparkle.scale")
            sparkle.add(fade, forKey: "sparkle.fade")
        }
    }

    /// 四角星路径
    private static func starPath(radius: CGFloat) -> CGPath {
        let path = CGMutablePath()
        path.move(to: CGPoint(x: 0, y: -radius))
        path.addQuadCurve(to: CGPoint(x: radius, y: 0), control: CGPoint(x: radius * 0.18, y: -radius * 0.18))
        path.addQuadCurve(to: CGPoint(x: 0, y: radius), control: CGPoint(x: radius * 0.18, y: radius * 0.18))
        path.addQuadCurve(to: CGPoint(x: -radius, y: 0), control: CGPoint(x: -radius * 0.18, y: radius * 0.18))
        path.addQuadCurve(to: CGPoint(x: 0, y: -radius), control: CGPoint(x: -radius * 0.18, y: -radius * 0.18))
        path.closeSubpath()
        return path
    }

    private func removeEyeSparkles() {
        sparkleLayers.forEach { $0.removeFromSuperlayer() }
        sparkleLayers.removeAll()
    }

    // MARK: - 动作：走两步 / 伸个懒腰

    /// 有 AI 素材（walk.gif / walk_*.png）时播放序列帧，否则用程序化动画兜底
    func playWalk() {
        if let walk = stateSprites[.walk], walk.frames.count > 1 {
            playOneShot(walk, expression: .walk)
            return
        }
        playProceduralWalk()
    }

    func playStretch() {
        if let stretch = stateSprites[.stretch], stretch.frames.count > 1 {
            playOneShot(stretch, expression: .stretch)
            return
        }
        playProceduralStretch()
    }

    private func playProceduralWalk() {
        guard let layer else { return }
        cancelActionTimer()
        layer.removeAnimation(forKey: Self.breathKey)
        layer.removeAnimation(forKey: "pet.action")

        let bob = CAKeyframeAnimation(keyPath: "transform.translation.y")
        bob.values = [0, -3.0, 0, -3.0, 0]
        bob.keyTimes = [0, 0.22, 0.5, 0.72, 1]

        let sway = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        sway.values = [0, 0.02, 0, -0.02, 0]
        sway.keyTimes = [0, 0.24, 0.5, 0.74, 1]

        let step = CAKeyframeAnimation(keyPath: "transform.translation.x")
        step.values = [0, 1.5, 0, -1.5, 0]
        step.keyTimes = [0, 0.22, 0.5, 0.72, 1]

        let group = CAAnimationGroup()
        group.animations = [bob, sway, step]
        group.duration = 0.9
        group.repeatCount = 2
        group.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            Task { @MainActor in
                self?.setBreathing(self?.breathingEnabled ?? true)
            }
        }
        layer.add(group, forKey: "pet.action")
        CATransaction.commit()
    }

    private func playProceduralStretch() {
        guard let layer else { return }
        cancelActionTimer()
        layer.removeAnimation(forKey: Self.breathKey)
        layer.removeAnimation(forKey: "pet.action")

        let stretchY = CAKeyframeAnimation(keyPath: "transform.scale.y")
        stretchY.values = [1.0, 1.05, 1.10, 1.02, 1.0]
        stretchY.keyTimes = [0, 0.3, 0.55, 0.8, 1]

        let stretchX = CAKeyframeAnimation(keyPath: "transform.scale.x")
        stretchX.values = [1.0, 0.99, 0.98, 1.01, 1.0]
        stretchX.keyTimes = [0, 0.3, 0.55, 0.8, 1]

        let lean = CAKeyframeAnimation(keyPath: "transform.rotation.z")
        lean.values = [0, 0.015, 0.025, 0, 0]
        lean.keyTimes = [0, 0.3, 0.55, 0.8, 1]

        let group = CAAnimationGroup()
        group.animations = [stretchY, stretchX, lean]
        group.duration = 1.5
        group.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            Task { @MainActor in
                self?.setBreathing(self?.breathingEnabled ?? true)
            }
        }
        layer.add(group, forKey: "pet.action")
        CATransaction.commit()
    }

    // MARK: - 序列帧动作（AI 素材）

    private var actionTimer: Timer?
    private var actionFrame = 0
    private var actionExpression: PetExpression?
    private var actionDurationScale = 1.0

    private var actionHoldsLastFrame = false

    /// 播放一次性序列帧动作；`holdLastFrame` 为 true 时停在最后一帧（用于哭泣）。
    /// `durationScale` 可整体压缩/放慢每帧时长（跳跃素材节奏偏慢时用来提速）。
    private func playOneShot(
        _ sprite: Sprite,
        expression newExpression: PetExpression,
        holdLastFrame: Bool = false,
        durationScale: Double = 1
    ) {
        cancelAction()
        layer?.removeAnimation(forKey: "pet.action")
        setBreathing(breathingEnabled)
        actionExpression = newExpression
        actionHoldsLastFrame = holdLastFrame
        actionDurationScale = max(0.1, durationScale)
        actionFrame = 0
        expression = newExpression
        scheduleActionFrame(sprite)
    }

    private func scheduleActionFrame(_ sprite: Sprite) {
        guard actionExpression != nil else { return }
        guard actionFrame < sprite.frames.count else {
            if actionHoldsLastFrame, let actionExpression {
                // 停在最后一帧，等待外部结束表情
                actionTimer = nil
                actionFrame = max(0, sprite.frames.count - 1)
                expression = actionExpression
                needsDisplay = true
            } else {
                finishAction()
            }
            return
        }
        needsDisplay = true
        let duration = (sprite.durations[safeFrame: actionFrame] ?? 0.12) * actionDurationScale
        let timer = Timer(timeInterval: max(0.02, duration), repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.actionFrame += 1
                self.scheduleActionFrame(sprite)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        actionTimer = timer
    }

    private func finishAction() {
        actionTimer?.invalidate()
        actionTimer = nil
        stopWindowMotion(restore: true)
        if let actionExpression, expression == actionExpression {
            expression = .normal
            needsDisplay = true
        }
        actionExpression = nil
        actionHoldsLastFrame = false
    }

    private func cancelAction() {
        cancelActionTimer()
        stopWindowMotion(restore: true)
        if let actionExpression, expression == actionExpression {
            expression = .normal
            needsDisplay = true
        }
        actionExpression = nil
        actionHoldsLastFrame = false
    }

    private func cancelActionTimer() {
        actionTimer?.invalidate()
        actionTimer = nil
    }

    // MARK: - 动作：跳一跳

    func playJump() {
        if let jump = stateSprites[.jump], jump.frames.count > 1 {
            // 素材是「微蹲 → 跃起浮空 → 下落」的镜头推近，画面里没有真实位移，
            // 所以配合窗口做一次完整的起跳弧线，并把序列压到约 1.9 秒。
            let total = jump.durations.prefix(jump.frames.count).reduce(0, +)
            let target = min(2.1, max(1.6, total * 0.70))
            playOneShot(jump, expression: .jump, durationScale: target / max(0.1, total))
            startWindowHop(duration: target)
            return
        }
        guard let layer else { return }
        cancelAction()
        layer.removeAnimation(forKey: Self.breathKey)
        layer.removeAnimation(forKey: "pet.action")

        let jump = CAKeyframeAnimation(keyPath: "transform.translation.y")
        jump.values = [0, 30, 0, 14, 0]
        jump.keyTimes = [0, 0.32, 0.62, 0.78, 1.0]
        jump.duration = 0.95
        jump.timingFunction = CAMediaTimingFunction(name: .easeOut)

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            Task { @MainActor in
                self?.setBreathing(self?.breathingEnabled ?? true)
            }
        }
        layer.add(jump, forKey: "pet.jump")
        CATransaction.commit()
    }

    // MARK: - 窗口位移（让序列帧动作有真实的空间感）

    private struct WindowMotionKey {
        let t: Double
        let dx: CGFloat
        let dy: CGFloat
    }

    private var hopTimer: Timer?
    private var hopBaseOrigin: NSPoint?
    private var motionKeys: [WindowMotionKey] = []

    /// 跳跃：和帧序列节奏对齐的微蹲 → 跃起 → 高空浮动 → 下落归位。
    private static let hopKeys: [WindowMotionKey] = [
        WindowMotionKey(t: 0.00, dx: 0, dy: 0),
        WindowMotionKey(t: 0.16, dx: 0, dy: -6),
        WindowMotionKey(t: 0.32, dx: 0, dy: 30),
        WindowMotionKey(t: 0.46, dx: 0, dy: 58),
        WindowMotionKey(t: 0.80, dx: 0, dy: 54),
        WindowMotionKey(t: 1.00, dx: 0, dy: 0),
    ]

    private func startWindowHop(duration: TimeInterval) {
        startWindowMotion(Self.hopKeys, duration: duration)
    }

    private func startWindowMotion(_ keys: [WindowMotionKey], duration: TimeInterval) {
        guard let window else { return }
        stopWindowMotion(restore: true)
        motionKeys = keys
        hopBaseOrigin = window.frame.origin
        let started = CACurrentMediaTime()

        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.stepWindowMotion(started: started, duration: duration)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        hopTimer = timer
    }

    private func stepWindowMotion(started: CFTimeInterval, duration: TimeInterval) {
        guard let window, let base = hopBaseOrigin else {
            stopWindowMotion(restore: false)
            return
        }
        let progress = (CACurrentMediaTime() - started) / duration
        guard progress < 1 else {
            stopWindowMotion(restore: true)
            return
        }
        let offset = Self.motionOffset(motionKeys, at: progress)
        window.setFrameOrigin(NSPoint(x: base.x + offset.x, y: base.y + offset.y))
    }

    private func stopWindowMotion(restore: Bool) {
        hopTimer?.invalidate()
        hopTimer = nil
        if restore, let base = hopBaseOrigin {
            window?.setFrameOrigin(base)
        }
        hopBaseOrigin = nil
        motionKeys = []
    }

    /// 关键帧之间用 smoothstep 插值，动作更柔和。
    private static func motionOffset(_ keys: [WindowMotionKey], at progress: Double) -> CGPoint {
        guard let first = keys.first else { return .zero }
        guard progress > 0 else { return CGPoint(x: first.dx, y: first.dy) }
        for index in 1..<keys.count where progress <= keys[index].t {
            let previous = keys[index - 1]
            let current = keys[index]
            let span = max(0.0001, current.t - previous.t)
            let u = (progress - previous.t) / span
            let eased = CGFloat(u * u * (3 - 2 * u))
            return CGPoint(
                x: previous.dx + (current.dx - previous.dx) * eased,
                y: previous.dy + (current.dy - previous.dy) * eased
            )
        }
        let last = keys[keys.count - 1]
        return CGPoint(x: last.dx, y: last.dy)
    }

    // MARK: - 动作：笑一下（弹跳 + 星星特效）

    func playHappy() {
        if let happy = stateSprites[.happy], happy.frames.count > 1 {
            playOneShot(happy, expression: .happy)
            addSparkles()
            return
        }
        guard let layer else { return }
        cancelAction()
        layer.removeAnimation(forKey: Self.breathKey)
        layer.removeAnimation(forKey: "pet.action")

        let pop = CAKeyframeAnimation(keyPath: "transform.scale")
        pop.values = [1.0, 1.07, 0.98, 1.05, 1.0]
        pop.keyTimes = [0, 0.2, 0.4, 0.7, 1.0]
        pop.duration = 0.8

        CATransaction.begin()
        CATransaction.setCompletionBlock { [weak self] in
            Task { @MainActor in
                self?.setBreathing(self?.breathingEnabled ?? true)
            }
        }
        layer.add(pop, forKey: "pet.happy")
        CATransaction.commit()

        addSparkles()

        if stateSprites[.happy] != nil {
            expression = .happy
            needsDisplay = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.8) { [weak self] in
                guard let self, !self.isSad else { return }
                self.expression = .normal
                self.needsDisplay = true
            }
        }
    }

    private func addSparkles() {
        let positions: [(CGFloat, CGFloat)] = [(0.28, 0.82), (0.60, 0.88), (0.45, 0.95), (0.72, 0.72)]
        let radius: CGFloat = 6

        for (index, pos) in positions.enumerated() {
            let sparkle = CAShapeLayer()
            let path = CGMutablePath()
            path.move(to: CGPoint(x: 0, y: -radius))
            path.addQuadCurve(to: CGPoint(x: radius, y: 0), control: CGPoint(x: 2, y: -2))
            path.addQuadCurve(to: CGPoint(x: 0, y: radius), control: CGPoint(x: 2, y: 2))
            path.addQuadCurve(to: CGPoint(x: -radius, y: 0), control: CGPoint(x: -2, y: 2))
            path.addQuadCurve(to: CGPoint(x: 0, y: -radius), control: CGPoint(x: -2, y: -2))
            path.closeSubpath()
            sparkle.path = path
            sparkle.fillColor = NSColor(calibratedRed: 1.0, green: 0.86, blue: 0.35, alpha: 1).cgColor
            sparkle.position = CGPoint(x: bounds.width * pos.0, y: bounds.height * pos.1)
            layer?.addSublayer(sparkle)

            let scale = CAKeyframeAnimation(keyPath: "transform.scale")
            scale.values = [0, 1.2, 1.0, 0]
            scale.keyTimes = [0, 0.3, 0.7, 1]
            scale.duration = 1.4
            scale.beginTime = CACurrentMediaTime() + Double(index) * 0.15
            sparkle.add(scale, forKey: "sparkle")

            DispatchQueue.main.asyncAfter(deadline: .now() + 2.4 + Double(index) * 0.15) {
                sparkle.removeFromSuperlayer()
            }
        }
    }

    // MARK: - 右键菜单

    override func rightMouseDown(with event: NSEvent) {
        onRightClick?()
    }

    init(frame: NSRect, sprite: Sprite, stateSprites: [PetExpression: Sprite] = [:]) {
        self.sprite = sprite
        self.stateSprites = stateSprites
        if stateSprites[.cry] == nil, let first = sprite.frames.first,
           let cryImage = CryFaceFactory.makeCryFrame(from: first) {
            generatedCrySprite = Sprite(frames: [cryImage], durations: [3600])
            Log.app.info("generated cry face from base sprite")
        } else {
            generatedCrySprite = nil
        }
        super.init(frame: frame)
        wantsLayer = true
    }

    /// 当前应用到画面上的精灵（表情图优先，其次生成的哭脸，最后基础图）
    private var displaySprite: Sprite {
        switch expression {
        case .normal: return sprite
        case .cry: return stateSprites[.cry] ?? generatedCrySprite ?? sprite
        case .happy: return stateSprites[.happy] ?? sprite
        case .jump: return stateSprites[.jump] ?? sprite
        case .walk: return stateSprites[.walk] ?? sprite
        case .stretch: return stateSprites[.stretch] ?? sprite
        }
    }

    override func viewDidMoveToWindow() {
        super.viewDidMoveToWindow()
        setBreathing(breathingEnabled)
    }

    // MARK: - 呼吸浮动动画（让静态立绘“活”起来）

    private var breathingEnabled = true
    private static let breathKey = "pet.breathing"

    func setBreathing(_ enabled: Bool) {
        breathingEnabled = enabled
        guard let layer else { return }
        layer.removeAnimation(forKey: Self.breathKey)
        guard enabled, window != nil else { return }

        // 上下浮动
        let bob = CABasicAnimation(keyPath: "transform.translation.y")
        bob.fromValue = 0
        bob.toValue = 2.5

        // 轻微缩放（呼吸感）
        let breathe = CABasicAnimation(keyPath: "transform.scale")
        breathe.fromValue = 1.0
        breathe.toValue = 1.008

        let group = CAAnimationGroup()
        group.animations = [bob, breathe]
        group.duration = 1.9
        group.autoreverses = true
        group.repeatCount = .infinity
        group.timingFunction = CAMediaTimingFunction(name: .easeInEaseOut)
        layer.add(group, forKey: Self.breathKey)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) { fatalError("init(coder:) has not been implemented") }

    func setFrameIndex(_ index: Int) {
        guard index != currentFrame else { return }
        currentFrame = index
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        guard let context = NSGraphicsContext.current?.cgContext else { return }
        context.clear(bounds)
        guard sprite.frames.indices.contains(currentFrame) else { return }

        let image: CGImage?
        switch expression {
        case .normal:
            image = sprite.frames[safeFrame: currentFrame]
        case .jump, .walk, .stretch:
            image = displaySprite.frames[safeFrame: actionFrame]
        case .cry, .happy:
            if actionExpression == expression {
                image = displaySprite.frames[safeFrame: actionFrame]
            } else {
                image = displaySprite.frames.first
            }
        }
        guard let image else { return }
        let imageSize = CGSize(width: image.width, height: image.height)
        guard imageSize.width > 0, imageSize.height > 0 else { return }

        let content = bounds.insetBy(dx: Self.glowMargin, dy: Self.glowMargin)
        let ratio = min(content.width / imageSize.width, content.height / imageSize.height)
        let drawSize = CGSize(width: imageSize.width * ratio, height: imageSize.height * ratio)
        let rect = NSRect(
            x: content.midX - drawSize.width / 2,
            y: content.midY - drawSize.height / 2,
            width: drawSize.width,
            height: drawSize.height
        )
        context.interpolationQuality = .high

        // 身后的冰蓝色背光：用两层模糊剪影叠出柔和的 halo
        context.saveGState()
        context.setShadow(
            offset: .zero,
            blur: 22,
            color: NSColor(srgbRed: 0.40, green: 0.72, blue: 0.97, alpha: 0.45).cgColor
        )
        context.draw(image, in: rect)
        context.restoreGState()

        context.saveGState()
        context.setShadow(
            offset: .zero,
            blur: 11,
            color: NSColor(srgbRed: 0.55, green: 0.84, blue: 1.0, alpha: 0.70).cgColor
        )
        context.draw(image, in: rect)
        context.restoreGState()

        context.draw(image, in: rect)
    }

    override var wantsUpdateLayer: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    // MARK: - 拖动 / 点击

    override func mouseDown(with event: NSEvent) {
        // 跳跃中按住宠物时先落回原位，避免和拖动抢窗口位置
        stopWindowMotion(restore: true)
        dragStartMouse = NSEvent.mouseLocation
        dragStartWindow = window?.frame.origin ?? .zero
        didDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        guard let window else { return }
        let now = NSEvent.mouseLocation
        let dx = now.x - dragStartMouse.x
        let dy = now.y - dragStartMouse.y
        if abs(dx) + abs(dy) > 3 {
            didDrag = true
        }
        window.setFrameOrigin(NSPoint(x: dragStartWindow.x + dx, y: dragStartWindow.y + dy))
        onDragMove?(window.frame.origin)
    }

    override func mouseUp(with event: NSEvent) {
        if didDrag {
            onDragEnd?(window?.frame.origin ?? .zero)
            return
        }
        // 单击立即回应；双击的第二下不再重复说台词
        if event.clickCount == 1 {
            onClick?()
        }
    }
}

private extension Array {
    subscript(safeFrame index: Int) -> Element? {
        indices.contains(index) ? self[index] : first
    }
}
