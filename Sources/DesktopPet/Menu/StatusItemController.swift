import AppKit

@MainActor
final class StatusItemController: NSObject, NSMenuDelegate {
    weak var appDelegate: AppDelegate?

    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.variableLength)

    private static let timeFormatter: DateFormatter = {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.timeStyle = .short
        return formatter
    }()

    init(appDelegate: AppDelegate) {
        self.appDelegate = appDelegate
        super.init()
        if let button = statusItem.button {
            button.image = NSImage(systemSymbolName: "pawprint.fill", accessibilityDescription: "桌面宠物")
            button.image?.isTemplate = true
        }
        let menu = NSMenu()
        menu.delegate = self
        statusItem.menu = menu
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        appDelegate?.hideActionRing()
        menu.removeAllItems()

        let visible = appDelegate?.isPetVisible ?? true
        let showItem = NSMenuItem(
            title: visible ? "隐藏宠物" : "显示宠物",
            action: #selector(togglePetVisibility),
            keyEquivalent: ""
        )
        showItem.target = self
        menu.addItem(showItem)

        let paused = appDelegate?.isReminderPaused ?? false
        let pauseItem = NSMenuItem(
            title: paused ? "恢复提醒" : "暂停提醒",
            action: #selector(toggleReminders),
            keyEquivalent: ""
        )
        pauseItem.target = self
        menu.addItem(pauseItem)

        menu.addItem(.separator())

        let summary = appDelegate?.drinkSummary
        let today = summary?.today ?? 0
        let goal = summary?.goal ?? 8
        let week = summary?.week ?? 0

        for title in ["今日喝水：\(today) / \(goal) 杯", "本周已喝：\(week) 杯"] {
            let item = NSMenuItem(title: title, action: nil, keyEquivalent: "")
            item.isEnabled = false
            menu.addItem(item)
        }
        if let next = summary?.nextFire {
            let item = NSMenuItem(
                title: "下次喝水提醒：\(Self.timeFormatter.string(from: next))",
                action: nil,
                keyEquivalent: ""
            )
            item.isEnabled = false
            menu.addItem(item)
        }

        if appDelegate?.isWeatherEnabled == true {
            let weatherItem = NSMenuItem(
                title: "天气：\(appDelegate?.weatherSummary ?? "获取中…")",
                action: nil,
                keyEquivalent: ""
            )
            weatherItem.isEnabled = false
            menu.addItem(weatherItem)

            let refreshItem = NSMenuItem(title: "刷新天气", action: #selector(refreshWeather), keyEquivalent: "")
            refreshItem.target = self
            menu.addItem(refreshItem)
        }

        let drinkItem = NSMenuItem(title: "喝一杯水 ✓", action: #selector(drinkWater), keyEquivalent: "")
        drinkItem.target = self
        menu.addItem(drinkItem)

        let remindItem = NSMenuItem(title: "现在提醒我喝水", action: #selector(remindDrinkNow), keyEquivalent: "")
        remindItem.target = self
        menu.addItem(remindItem)

        menu.addItem(.separator())

        let settingsItem = NSMenuItem(title: "打开设置…", action: #selector(openSettings), keyEquivalent: ",")
        settingsItem.target = self
        menu.addItem(settingsItem)

        if let configURL = appDelegate?.configFileURL {
            let finderItem = NSMenuItem(title: "在 Finder 中显示配置", action: #selector(revealConfig), keyEquivalent: "")
            finderItem.target = self
            finderItem.representedObject = configURL
            menu.addItem(finderItem)
        }

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "退出", action: #selector(quit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)
    }

    @objc private func togglePetVisibility() {
        appDelegate?.togglePetVisibility()
    }

    @objc private func toggleReminders() {
        appDelegate?.toggleReminders()
    }

    @objc private func drinkWater() {
        appDelegate?.drinkWater()
    }

    @objc private func remindDrinkNow() {
        appDelegate?.remindDrinkNow()
    }

    @objc private func refreshWeather() {
        appDelegate?.refreshWeather()
    }

    @objc private func openSettings() {
        appDelegate?.openSettings()
    }

    @objc private func revealConfig() {
        guard let item = statusItem.menu?.highlightedItem, let url = item.representedObject as? URL else { return }
        NSWorkspace.shared.activateFileViewerSelecting([url])
    }

    @objc private func quit() {
        NSApp.terminate(nil)
    }
}
