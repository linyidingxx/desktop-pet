import AppKit

/// 提醒气泡：无边框、非激活、置顶，自动消失。
@MainActor
final class BubblePanel: NSPanel {
    static let bubbleWidth: CGFloat = 360
    static let bubbleHeight: CGFloat = 190   // 含底部尾巴

    private var dismissTimer: Timer?

    init() {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: Self.bubbleWidth, height: Self.bubbleHeight),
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

    /// 在宠物上方弹出提醒气泡。
    func show(
        kind: ReminderKind,
        title: String,
        message: String,
        avatar: CGImage?,
        progressText: String?,
        progress: Double?,
        near petFrame: NSRect,
        autoDismiss: TimeInterval,
        soundEnabled: Bool,
        onConfirm: @escaping () -> Void,
        onSnooze: @escaping () -> Void
    ) {
        let view = BubbleView(frame: NSRect(origin: .zero, size: NSSize(width: Self.bubbleWidth, height: Self.bubbleHeight)))
        view.configure(
            title: title,
            message: message,
            confirmButtonTitle: kind.confirmButtonTitle,
            avatar: avatar,
            progressText: progressText,
            progress: progress,
            onConfirm: { [weak self] in
                self?.close()
                onConfirm()
            },
            onSnooze: { [weak self] in
                self?.close()
                onSnooze()
            },
            onDismiss: { [weak self] in
                self?.close()
            }
        )
        contentView = view

        setFrame(bubbleFrame(near: petFrame), display: true)

        alphaValue = 1
        orderFrontRegardless()

        if soundEnabled {
            NSSound(named: NSSound.Name(kind.soundName))?.play()
        }

        dismissTimer?.invalidate()
        let timer = Timer(timeInterval: autoDismiss, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.close() }
        }
        RunLoop.main.add(timer, forMode: .common)
        dismissTimer = timer
    }

    /// 宠物移动时让气泡跟着走（气泡已经显示时调用）
    func reposition(near petFrame: NSRect?) {
        guard isVisible, let petFrame else { return }
        setFrame(bubbleFrame(near: petFrame), display: false)
    }

    /// 气泡底边（含尾巴）贴在宠物上方，并限制在屏幕内
    private func bubbleFrame(near petFrame: NSRect) -> NSRect {
        let frame = NSRect(
            x: petFrame.midX - Self.bubbleWidth / 2,
            y: petFrame.maxY + 4,
            width: Self.bubbleWidth,
            height: Self.bubbleHeight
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
