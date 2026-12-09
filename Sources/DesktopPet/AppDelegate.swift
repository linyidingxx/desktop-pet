import AppKit

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private let store = ConfigStore.shared
    private lazy var stateStore = StateStore(baseDirectory: store.baseDirectory)

    private var petPanel: PetPanel!
    private var petView: PetView!
    private var animator: SpriteAnimator!
    private var reminders: ReminderScheduler!
    private var bubble: BubblePanel!
    private var weather: WeatherService!
    private var settings: SettingsWindowController!
    private var statusItem: StatusItemController!
    private var interaction: InteractionController!
    private var actionRing: ActionRingController!

    var isPetVisible: Bool { petPanel?.isVisible ?? false }
    var isReminderPaused: Bool { reminders?.isPaused ?? false }
    var configFileURL: URL? { store.configURL }

    // MARK: - Lifecycle

    func applicationDidFinishLaunching(_ notification: Notification) {
        let states = SpriteLoader.loadStates(dirs: candidateAssetDirs())
        let sprite = states.idle
        let size = Self.petWindowSize(for: sprite, scale: store.config.petScale)

        var stateSprites: [PetExpression: Sprite] = [:]
        if let cry = states.cry { stateSprites[.cry] = cry }
        if let happy = states.happy { stateSprites[.happy] = happy }
        if let jump = states.jump { stateSprites[.jump] = jump }
        if let walk = states.walk { stateSprites[.walk] = walk }
        if let stretch = states.stretch { stateSprites[.stretch] = stretch }

        petPanel = PetPanel(contentRect: NSRect(origin: .zero, size: size))
        petView = PetView(frame: NSRect(origin: .zero, size: size), sprite: sprite, stateSprites: stateSprites)
        petView.setBreathing(store.config.petBreathing)
        petPanel.contentView = petView

        restorePosition(size: size)
        petPanel.orderFrontRegardless()

        animator = SpriteAnimator(sprite: sprite) { [weak self] index in
            self?.petView.setFrameIndex(index)
        }
        animator.start()

        bubble = BubblePanel()
        weather = WeatherService(store: store)
        weather.start()
        reminders = ReminderScheduler(config: store.config, state: stateStore)
        reminders.onFire = { [weak self] kind in
            self?.presentReminder(kind)
        }
        // 演示模式只按脚本弹提醒，避免真实定时提醒乱入
        if ProcessInfo.processInfo.environment["DESKTOP_PET_TEST_DEMO"] == nil {
            reminders.start()
        }

        interaction = InteractionController(petView: petView, petPanel: petPanel, store: store)

        actionRing = ActionRingController()
        actionRing.onSelect = { [weak self] action in
            self?.interaction.perform(action)
        }
        petView.onRightClick = { [weak self] in
            guard let self else { return }
            self.actionRing.toggle(centeredOn: self.petPanel.frame)
        }

        settings = SettingsWindowController(store: store)
        statusItem = StatusItemController(appDelegate: self)

        petView.onClick = { [weak self] in
            self?.interaction.handleClick()
        }
        // 拖动时让正在显示的气泡跟着宠物走
        petView.onDragMove = { [weak self] _ in
            guard let self else { return }
            self.interaction.handlePetMoved()
            self.bubble.reposition(near: self.petAnchorFrame)
        }
        petView.onDragEnd = { [weak self] origin in
            guard let self else { return }
            // 松手后把宠物完整留在当前屏幕内（避免半截在屏幕外）
            let size = self.petPanel.frame.size
            let center = NSPoint(x: origin.x + size.width / 2, y: origin.y + size.height / 2)
            let screen = ScreenGeometry.screen(containing: center)
            let clamped = ScreenGeometry.clamp(
                NSRect(origin: origin, size: size),
                to: screen.visibleFrame
            )
            if clamped.origin != origin {
                self.petPanel.setFrameOrigin(clamped.origin)
            }
            self.stateStore.setPetOrigin(clamped.origin)
            self.interaction.handleDragEnd()
            self.interaction.handlePetMoved()
            self.bubble.reposition(near: self.petAnchorFrame)
        }
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(configChanged),
            name: .desktopPetConfigChanged,
            object: nil
        )

        // 测试钩子：自动打开设置窗口
        let env = ProcessInfo.processInfo.environment
        if env["DESKTOP_PET_OPEN_SETTINGS"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                self?.settings.show()
            }
        }
        if env["DESKTOP_PET_TEST_RING"] == "1" {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                guard let self else { return }
                self.actionRing.show(centeredOn: self.petPanel.frame)
            }
        }
        let demoMode = env["DESKTOP_PET_TEST_DEMO"]
        if demoMode == "1" || demoMode == "2" {
            // 演示时挪到右侧留出菜单空间（只改这一次的窗口位置，不写入保存位置）
            let screen = ScreenGeometry.screen(containing: NSPoint(
                x: petPanel.frame.midX, y: petPanel.frame.midY
            ))
            let size = petPanel.frame.size
            petPanel.setFrameOrigin(NSPoint(
                x: screen.visibleFrame.maxX - size.width - 110,
                y: screen.visibleFrame.minY + 320
            ))
        }
        if demoMode == "1" {
            // GIF 演示序列：菜单 → 走两步 → 伸懒腰 → 跳一跳 → 喝水提醒
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.0) { [weak self] in
                guard let self else { return }
                self.actionRing.show(centeredOn: self.petPanel.frame)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.4) { [weak self] in
                guard let self else { return }
                self.actionRing.hide(reason: "demo")
                self.interaction.perform(.walk)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 6.1) { [weak self] in
                self?.interaction.perform(.stretch)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 8.7) { [weak self] in
                self?.interaction.perform(.jump)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 11.0) { [weak self] in
                self?.presentReminder(.drink)
            }
        }
        if demoMode == "2" {
            // 宣传视频序列：喝水提醒 → 菜单 → 走两步 → 伸懒腰 → 跳一跳
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.4) { [weak self] in
                self?.presentReminder(.drink)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 6.6) { [weak self] in
                self?.bubble.close()
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 7.2) { [weak self] in
                guard let self else { return }
                self.actionRing.show(centeredOn: self.petPanel.frame)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 9.4) { [weak self] in
                guard let self else { return }
                self.actionRing.hide(reason: "demo")
                self.interaction.perform(.walk)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 11.6) { [weak self] in
                self?.interaction.perform(.stretch)
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 13.6) { [weak self] in
                self?.interaction.perform(.jump)
            }
        }

        Log.app.info("launched")
    }

    func applicationShouldTerminateAfterLastWindowClosed(_ sender: NSApplication) -> Bool {
        false
    }

    func applicationWillTerminate(_ notification: Notification) {
        animator?.stop()
    }

    // MARK: - 菜单动作

    func hideActionRing() {
        actionRing?.hide()
    }

    func togglePetVisibility() {
        actionRing?.hide()
        if petPanel.isVisible {
            petPanel.orderOut(nil)
        } else {
            restorePosition(size: petPanel.frame.size)
            petPanel.orderFrontRegardless()
        }
    }

    func toggleReminders() {
        if reminders.isPaused {
            reminders.resume()
        } else {
            reminders.pause()
        }
    }

    func openSettings() {
        settings.show()
    }

    // MARK: - 提醒展示

    private func presentReminder(_ kind: ReminderKind) {
        actionRing?.hide()
        let goal = max(1, store.config.dailyWaterGoal)
        let today = stateStore.drinkCountToday()
        let progressText: String? = kind == .drink
            ? "今天已喝 \(today) 杯 · 目标 \(goal) 杯"
            : "起身活动一下，顺便喝口水吧"
        let progress: Double? = kind == .drink ? min(1, Double(today) / Double(goal)) : nil

        // 小小跳一下，让她更显眼
        petView.playJump()

        let now = Date()
        let title = ReminderCopy.title(for: kind, at: now)
        let message = ReminderCopy.message(for: kind, at: now, weather: weather.snapshot)

        bubble.show(
            kind: kind,
            title: title,
            message: message,
            avatar: petView.sprite.frames.first,
            progressText: progressText,
            progress: progress,
            near: petAnchorFrame,
            autoDismiss: TimeInterval(max(12, store.config.bubbleAutoDismissSeconds)),
            soundEnabled: store.config.soundEnabled,
            onConfirm: { [weak self] in
                guard let self, kind == .drink else { return }
                self.drinkWater()
            },
            onSnooze: { [weak self] in
                self?.reminders.snooze(kind)
            }
        )
    }

    // MARK: - 喝水打卡

    var drinkSummary: (today: Int, goal: Int, week: Int, nextFire: Date?) {
        (
            stateStore.drinkCountToday(),
            max(1, store.config.dailyWaterGoal),
            stateStore.weeklyDrinkCount(),
            reminders.nextDrinkFireDate
        )
    }

    func drinkWater() {
        let count = stateStore.recordDrink()
        reminders.noteDrinkLogged()
        interaction.confirmDrink(count: count, goal: max(1, store.config.dailyWaterGoal))
    }

    func remindDrinkNow() {
        reminders.fireNow(.drink)
    }

    @objc private func configChanged() {
        reminders.update(config: store.config)
        petView.setBreathing(store.config.petBreathing)
        interaction.updateConfig()
        weather.updateConfig()
    }

    // MARK: - 天气

    var weatherSummary: String? { weather?.summary }

    var isWeatherEnabled: Bool { store.config.weatherEnabled }

    func refreshWeather() {
        weather?.refreshIfNeeded(force: true)
    }

    // MARK: - 位置

    private func restorePosition(size: CGSize) {
        // NSScreen.main 会随焦点屏幕变化，默认位置固定使用主显示器（screens[0]）
        let primaryScreen = NSScreen.screens.first ?? NSScreen.main!
        // 默认位置让立绘本体距屏幕边缘 40pt（窗口还包含背光留白）
        let defaultOrigin = NSPoint(
            x: primaryScreen.visibleFrame.maxX - size.width - 40 + PetView.glowMargin,
            y: primaryScreen.visibleFrame.minY + 40 - PetView.glowMargin
        )
        var origin = stateStore.petOrigin ?? defaultOrigin

        if let saved = origin as NSPoint?, !ScreenGeometry.isOnAnyScreen(saved) {
            origin = defaultOrigin
        }

        let center = NSPoint(x: origin.x + size.width / 2, y: origin.y + size.height / 2)
        let screen = ScreenGeometry.screen(containing: center)
        let rect = ScreenGeometry.clamp(NSRect(origin: origin, size: size), to: screen.visibleFrame)
        petPanel.setFrameOrigin(rect.origin)
        Log.app.info("pet positioned at \(rect.origin.x), \(rect.origin.y)")
    }

    // MARK: - 素材目录

    private func candidateAssetDirs() -> [URL] {
        // 演示 / 测试时可以指定独立素材目录，避免用到本机自备素材
        if let custom = ProcessInfo.processInfo.environment["DESKTOP_PET_ASSETS_DIR"],
           !custom.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            return [URL(fileURLWithPath: custom, isDirectory: true)]
        }
        var dirs: [URL] = [store.assetsDirectory]
        if let resources = Bundle.main.resourceURL {
            dirs.append(resources.appendingPathComponent("Assets/ganyu", isDirectory: true))
        }
        let cwd = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
        dirs.append(cwd.appendingPathComponent("Assets/ganyu", isDirectory: true))
        return dirs
    }

    private static func petWindowSize(for sprite: Sprite, scale: Double) -> CGSize {
        let maxSide = 200.0 * max(0.3, min(scale, 3.0))
        let size = sprite.size
        guard size.width > 0, size.height > 0 else {
            return CGSize(
                width: maxSide + PetView.glowMargin * 2,
                height: maxSide + PetView.glowMargin * 2
            )
        }
        let ratio = min(maxSide / size.width, maxSide / size.height)
        // 四周额外留出背光空间
        return CGSize(
            width: size.width * ratio + PetView.glowMargin * 2,
            height: size.height * ratio + PetView.glowMargin * 2
        )
    }

    /// 立绘本体的屏幕区域（去掉背光留白），气泡尾巴按这个区域对齐
    private var petAnchorFrame: NSRect {
        petPanel.frame.insetBy(dx: PetView.glowMargin, dy: PetView.glowMargin)
    }
}
