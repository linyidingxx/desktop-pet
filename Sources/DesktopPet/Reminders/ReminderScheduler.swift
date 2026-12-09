import AppKit

/// 喝水 / 久坐双定时提醒。
/// 提醒时间持久化到 state.json：退出重开、电脑睡眠后都会接着上次的进度，
/// 不会每次启动都从头重新计时。
/// 计时器挂在 RunLoop.main 的 .common 模式，拖动宠物期间也能按时触发。
@MainActor
final class ReminderScheduler {
    var onFire: ((ReminderKind) -> Void)?

    private(set) var isPaused = false
    private var config: AppConfig
    private let state: StateStore
    private var timers: [ReminderKind: Timer] = [:]
    private var wakeObserver: NSObjectProtocol?
    private let fastMode = ProcessInfo.processInfo.environment["DESKTOP_PET_FAST_REMINDERS"] == "1"

    var nextDrinkFireDate: Date? { state.nextFireDate(for: .drink) }

    init(config: AppConfig, state: StateStore) {
        self.config = config
        self.state = state
    }

    // MARK: - 生命周期

    func start() {
        isPaused = false
        observeWake()

        let now = Date()
        var catchUpIndex = 0
        for kind in ReminderKind.allCases {
            if let next = state.nextFireDate(for: kind) {
                if next <= now {
                    // 关机 / 睡眠期间错过了提醒：回来后错峰补一次
                    let delay = 6.0 + Double(catchUpIndex) * 45
                    catchUpIndex += 1
                    state.setNextFireDate(now.addingTimeInterval(delay), for: kind)
                }
            } else {
                state.setNextFireDate(now.addingTimeInterval(interval(for: kind)), for: kind)
            }
            schedule(kind)
        }
        Log.reminders.info("started, drink=\(self.config.drinkIntervalMinutes)min sit=\(self.config.sitIntervalMinutes)min")
    }

    func pause() {
        isPaused = true
        cancelTimers()
        Log.reminders.info("paused")
    }

    func resume() {
        isPaused = false
        observeWake()

        let now = Date()
        for kind in ReminderKind.allCases {
            state.setNextFireDate(now.addingTimeInterval(interval(for: kind)), for: kind)
            schedule(kind)
        }
        Log.reminders.info("resumed")
    }

    func update(config newConfig: AppConfig) {
        let oldConfig = config
        config = newConfig
        guard !isPaused else { return }

        let now = Date()
        for kind in ReminderKind.allCases {
            let intervalChanged = interval(for: kind, config: oldConfig) != interval(for: kind, config: newConfig)
            let overdue = state.nextFireDate(for: kind).map { $0 <= now } ?? true
            if intervalChanged || overdue {
                state.setNextFireDate(now.addingTimeInterval(interval(for: kind)), for: kind)
            }
            schedule(kind)
        }
    }

    // MARK: - 操作

    func snooze(_ kind: ReminderKind) {
        let delay = TimeInterval(max(30, config.snoozeMinutes * 60))
        state.setNextFireDate(Date().addingTimeInterval(delay), for: kind)
        schedule(kind)
        Log.reminders.info("snoozed \(kind.rawValue, privacy: .public) for \(Int(delay))s")
    }

    /// 确认喝了一杯水：下一杯提醒从现在重新计时
    func noteDrinkLogged() {
        guard !isPaused else { return }
        state.setNextFireDate(Date().addingTimeInterval(interval(for: .drink)), for: .drink)
        schedule(.drink)
    }

    /// 手动触发一次提醒（菜单 / 右键），暂停状态下也可以使用
    func fireNow(_ kind: ReminderKind) {
        if !isPaused {
            state.setNextFireDate(Date().addingTimeInterval(interval(for: kind)), for: kind)
            schedule(kind)
        }
        Log.reminders.info("manual fire \(kind.rawValue, privacy: .public)")
        onFire?(kind)
    }

    // MARK: - 内部

    private func schedule(_ kind: ReminderKind) {
        timers[kind]?.invalidate()
        timers[kind] = nil
        guard !isPaused, let next = state.nextFireDate(for: kind) else { return }

        let delay = max(0.2, next.timeIntervalSinceNow)
        let timer = Timer(timeInterval: delay, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.timerFired(kind) }
        }
        RunLoop.main.add(timer, forMode: .common)
        timers[kind] = timer
    }

    private func timerFired(_ kind: ReminderKind) {
        state.setNextFireDate(Date().addingTimeInterval(interval(for: kind)), for: kind)
        schedule(kind)
        Log.reminders.info("fired \(kind.rawValue, privacy: .public)")
        onFire?(kind)
    }

    private func interval(for kind: ReminderKind) -> TimeInterval {
        interval(for: kind, config: config)
    }

    private func interval(for kind: ReminderKind, config: AppConfig) -> TimeInterval {
        if fastMode {
            return kind == .drink ? 8 : 20
        }
        let minutes = kind == .drink ? config.drinkIntervalMinutes : config.sitIntervalMinutes
        return TimeInterval(max(60, minutes * 60))
    }

    private func cancelTimers() {
        timers.values.forEach { $0.invalidate() }
        timers.removeAll()
    }

    // MARK: - 睡眠唤醒

    private func observeWake() {
        guard wakeObserver == nil else { return }
        wakeObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didWakeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.handleWake() }
        }
    }

    private func handleWake() {
        guard !isPaused else { return }

        let now = Date()
        var catchUpIndex = 0
        for kind in ReminderKind.allCases {
            if let next = state.nextFireDate(for: kind), next <= now {
                let delay = 5.0 + Double(catchUpIndex) * 45
                catchUpIndex += 1
                state.setNextFireDate(now.addingTimeInterval(delay), for: kind)
            }
            schedule(kind)
        }
        Log.reminders.info("woke up, rescheduled")
    }
}
