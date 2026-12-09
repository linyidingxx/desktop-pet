import AppKit

@main
struct DesktopPetMain {
    @MainActor
    static func main() {
        let app = NSApplication.shared
        // 无 Info.plist（swift run）时的兜底：不显示 Dock 图标
        app.setActivationPolicy(.accessory)
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }
}
