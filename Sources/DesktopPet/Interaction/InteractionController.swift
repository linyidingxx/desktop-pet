import AppKit

/// 互动系统：
/// - 单击宠物 → 随机台词气泡
/// - 不定期自发台词（可配置间隔）
/// - 长时间无互动 → 变成哭泣表情；再次互动后恢复
@MainActor
final class InteractionController: NSObject {
    private weak var petView: PetView?
    private weak var petPanel: PetPanel?
    private let store: ConfigStore
    private let speech = SpeechBubblePanel()

    private var chatterTimer: Timer?
    private var sadTimer: Timer?
    private var cryRevertTimer: Timer?
    private(set) var isSad = false

    private let fastMode = ProcessInfo.processInfo.environment["DESKTOP_PET_FAST_CHATTER"] == "1"
    private let forceSad = ProcessInfo.processInfo.environment["DESKTOP_PET_TEST_SAD"] == "1"
    private let forceSpeech = ProcessInfo.processInfo.environment["DESKTOP_PET_TEST_SPEECH"] == "1"
    /// 录屏演示模式：不弹台词气泡，也不触发自发台词 / 冷落计时，画面更干净
    private let demoMode = ProcessInfo.processInfo.environment["DESKTOP_PET_TEST_DEMO"] != nil

    // MARK: - 台词库（全部取自《原神》甘雨官方角色语音）

    private static let clickLines = [
        "请向我下达指令。",
        "临时的工作吗？啊，不用和我具体说。将你的要求写下来，放在这边就好。",
        "今天的工作已经提前完成了。加…加班？我理解了，我会好好完成的。",
        "早上好…唔？是哪里没有梳理好吗，请不要盯着我的…盯着我的头饰看。",
        "啊…需要午觉。如果没有什么特别的事情…我就先行告退了。",
        "我的工作，就是遵循与帝君的「契约」，为璃月多数生命，谋求最大的福祉。",
        "工作…工作还没做完…真的可以提前休息吗？",
        "嗯，空气很适宜。",
        "愿帝君保佑你，愿你的每个梦都踏实而香甜。",
    ]

    private static let chatterLines = [
        "趴在草地上，能听见大地的心跳。",
        "在庭院里听雨的感觉很好，但是，太奢侈了。",
        "生活在璃月的每一只小狗，我都给它们取了名字。",
        "「万商云来、千船继至、百货迭出、诸海历览。」人们用这样的话来称赞璃月。",
        "「饮必甘露，食必嘉禾。」这是我的守则。",
        "「想要了解更多甘雨的事情」…这，这是什么工作要求啊。",
    ]

    private static let sadLines = [
        "我还是太愚钝了，要理解帝君话语中的意思，还得更努力地接触更多事务才行吧。",
        "嗯…我，我一直想知道你对我工作的评价。没，没关系的。我的心理…能承受的住。",
        "为何人们总是拼命证明…自己的存在比其他人更有价值呢？存在本身，就是足够美好的事情了吧？",
    ]

    private static let welcomeBackLines = [
        "早上好…唔？是哪里没有梳理好吗，请不要盯着我的…盯着我的头饰看。",
        "嗯，空气很适宜。",
        "啊，琉璃百合的味道，真好啊…",
        "安逸的氛围…喜欢。",
    ]

    private static let jumpLines = [
        "为了岩王帝君！",
        "如果需要战斗，如果需要为你而战，我会献出自己的全部力量。",
        "力量？…真是久违了。",
    ]

    private static let walkLines = [
        "嗯，空气很适宜。",
        "啊，琉璃百合的味道，真好啊…",
    ]

    private static let stretchLines = [
        "安逸的氛围…喜欢。",
        "啊…需要午觉。如果没有什么特别的事情…我就先行告退了。",
    ]

    // MARK: - 生命周期

    init(petView: PetView, petPanel: PetPanel, store: ConfigStore) {
        self.petView = petView
        self.petPanel = petPanel
        self.store = store
        super.init()
        scheduleChatter()
        scheduleSadTimer()

        if forceSad {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                self?.enterSad()
            }
        }
        if forceSpeech {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                self?.showLine("测试台词：今天也要加油哦～", autoDismiss: 10)
            }
        }
        if let line = ProcessInfo.processInfo.environment["DESKTOP_PET_TEST_LINE"], !line.isEmpty {
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) { [weak self] in
                self?.showLine(line, autoDismiss: 60)
            }
        }
        if let action = ProcessInfo.processInfo.environment["DESKTOP_PET_TEST_ACTION"] {
            DispatchQueue.main.asyncAfter(deadline: .now() + 2) { [weak self] in
                if let petAction = PetAction(rawValue: action) {
                    self?.perform(petAction)
                }
            }
        }
    }

    // MARK: - 动作入口（环绕菜单 / 测试钩子）

    func perform(_ action: PetAction) {
        noteInteraction()

        switch action {
        case .cry:
            enterSad()
            scheduleCryRevert(after: 8)
        case .jump:
            petView?.playJump()
            showLine(Self.jumpLines.randomElement() ?? "")
        case .walk:
            petView?.playWalk()
            showLine(Self.walkLines.randomElement() ?? "")
        case .stretch:
            petView?.playStretch()
            showLine(Self.stretchLines.randomElement() ?? "")
        }
    }

    /// 菜单触发的哭泣是"哭一下"：一段时间后自动恢复。
    private func scheduleCryRevert(after seconds: TimeInterval) {
        cryRevertTimer?.invalidate()
        let timer = Timer(timeInterval: seconds, repeats: false) { [weak self] _ in
            Task { @MainActor in
                guard let self, self.isSad else { return }
                self.exitSad(showWelcome: false)
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        cryRevertTimer = timer
    }

    // MARK: - 用户互动

    func handleClick() {
        noteInteraction()
        showLine(Self.clickLines.randomElement() ?? "")
    }

    func handleDragEnd() {
        noteInteraction()
    }

    /// 宠物被拖动时，台词气泡跟着移动
    func handlePetMoved() {
        guard let frame = petAnchorFrame else { return }
        speech.reposition(near: frame)
    }

    /// 立绘本体的屏幕区域（去掉背光留白）
    private var petAnchorFrame: NSRect? {
        petPanel.map { $0.frame.insetBy(dx: PetView.glowMargin, dy: PetView.glowMargin) }
    }

    /// 喝水打卡后的反馈：开心一下 + 一句确认
    func confirmDrink(count: Int, goal: Int) {
        noteInteraction()
        petView?.playHappy()
        let text = count >= goal
            ? "今天的喝水目标达成了，真了不起。剩下的时间也请好好照顾自己。"
            : "第 \(count) 杯，记下了。身体要紧，别太勉强自己。"
        showLine(text, autoDismiss: 4)
    }

    private func noteInteraction() {
        if isSad {
            exitSad()
        }
        scheduleSadTimer()
    }

    // MARK: - 配置更新

    func updateConfig() {
        scheduleSadTimer()
        scheduleChatter()
    }

    // MARK: - 自发台词

    private func scheduleChatter() {
        chatterTimer?.invalidate()
        chatterTimer = nil
        guard !demoMode, store.config.idleChatterEnabled else { return }

        let interval: TimeInterval
        if fastMode {
            interval = Double.random(in: 3...6)
        } else {
            let minMinutes = max(1, store.config.chatterMinMinutes)
            let maxMinutes = max(minMinutes, store.config.chatterMaxMinutes)
            interval = Double.random(in: Double(minMinutes * 60)...Double(maxMinutes * 60))
        }

        let timer = Timer(timeInterval: interval, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.chatterFired() }
        }
        RunLoop.main.add(timer, forMode: .common)
        chatterTimer = timer
    }

    private func chatterFired() {
        scheduleChatter()
        guard !isSad, petPanel?.isVisible == true else { return }
        showLine(Self.chatterLines.randomElement() ?? "")
    }

    // MARK: - 冷落 → 哭泣

    private func scheduleSadTimer() {
        sadTimer?.invalidate()
        sadTimer = nil
        guard !demoMode, !isSad else { return }

        let interval: TimeInterval = fastMode
            ? 14
            : TimeInterval(max(5, store.config.sadAfterMinutes) * 60)

        let timer = Timer(timeInterval: interval, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.enterSad() }
        }
        RunLoop.main.add(timer, forMode: .common)
        sadTimer = timer
    }

    private func enterSad() {
        guard !isSad else { return }
        isSad = true
        petView?.setSad(true)
        showLine(Self.sadLines.randomElement() ?? "", autoDismiss: 8)
        Log.app.info("pet became sad")
    }

    private func exitSad(showWelcome: Bool = true) {
        guard isSad else { return }
        isSad = false
        petView?.setSad(false)
        cryRevertTimer?.invalidate()
        cryRevertTimer = nil

        if showWelcome {
            showLine(Self.welcomeBackLines.randomElement() ?? "", autoDismiss: 5)
        }

        // 重新武装"被冷落"计时器
        scheduleSadTimer()
        Log.app.info("pet cheered up")
    }

    // MARK: - 气泡

    private func showLine(_ text: String, autoDismiss: TimeInterval = 6) {
        guard !demoMode else { return }
        guard !text.isEmpty, let panel = petPanel, panel.isVisible, let anchor = petAnchorFrame else { return }
        speech.show(text: text, near: anchor, autoDismiss: autoDismiss)
    }
}
