import AppKit

/// 按帧时长驱动精灵帧推进。所有计时器挂在 main runloop 的 .common 模式，
/// 保证拖动等事件跟踪期间动画与提醒不中断。
@MainActor
final class SpriteAnimator {
    private let sprite: Sprite
    private var index = 0
    private var timer: Timer?
    private let onFrame: (Int) -> Void

    init(sprite: Sprite, onFrame: @escaping (Int) -> Void) {
        self.sprite = sprite
        self.onFrame = onFrame
    }

    func start() {
        guard sprite.frames.count > 1 else {
            onFrame(0)
            return
        }
        scheduleNext()
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    private func scheduleNext() {
        timer?.invalidate()
        let delay = sprite.durations.indices.contains(index) ? sprite.durations[index] : SpriteLoader.defaultFrameDuration
        let timer = Timer(timeInterval: max(delay, 0.02), repeats: false) { [weak self] _ in
            Task { @MainActor in self?.advance() }
        }
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func advance() {
        index = (index + 1) % max(sprite.frames.count, 1)
        onFrame(index)
        scheduleNext()
    }
}
