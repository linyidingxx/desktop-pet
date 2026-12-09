import AppKit
import SwiftUI

/// 右键唤出：贴在宠物右侧的竖排动作菜单，按钮只有图标（悬停显示名称）。
/// 面板透明且不抢焦点，点选动作、点空白处或切到别的应用都会自动收起。
@MainActor
final class ActionRingController: NSObject {
    static let panelSize = CGSize(width: 52, height: 224)
    static let buttonSize: CGFloat = 44
    /// 四个按钮在面板内的中心点（SwiftUI 左上角坐标），与 PetAction.allCases 顺序一致
    static let buttonCenters: [CGPoint] = [
        CGPoint(x: 26, y: 34),
        CGPoint(x: 26, y: 86),
        CGPoint(x: 26, y: 138),
        CGPoint(x: 26, y: 190),
    ]

    var onSelect: ((PetAction) -> Void)?

    private var panel: ActionRingPanel?
    private var hideTimer: Timer?
    private var observers: [NSObjectProtocol] = []

    var isVisible: Bool { panel?.isVisible == true }

    override init() {
        super.init()

        let workspaceObserver = NSWorkspace.shared.notificationCenter.addObserver(
            forName: NSWorkspace.didActivateApplicationNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            Task { @MainActor in
                guard let self else { return }
                let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication
                guard app?.bundleIdentifier != Bundle.main.bundleIdentifier else { return }
                self.hide(reason: "app activation: \(app?.bundleIdentifier ?? app?.localizedName ?? "?")")
            }
        }
        observers.append(workspaceObserver)

        let resignObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didResignActiveNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.hide(reason: "app resigned active") }
        }
        observers.append(resignObserver)
    }

    deinit {
        observers.forEach { NotificationCenter.default.removeObserver($0) }
        observers.forEach { NSWorkspace.shared.notificationCenter.removeObserver($0) }
    }

    func toggle(centeredOn petFrame: NSRect) {
        if isVisible {
            hide(reason: "toggle")
        } else {
            show(centeredOn: petFrame)
        }
    }

    func show(centeredOn petFrame: NSRect) {
        let panel = ensurePanel()
        let size = Self.panelSize
        let center = NSPoint(x: petFrame.midX, y: petFrame.midY)
        let screen = ScreenGeometry.screen(containing: center)
        let visible = screen.visibleFrame
        // 优先贴在立绘右侧、垂直居中对齐；右边放不下就换到左侧
        let gap: CGFloat = 0
        var origin = NSPoint(
            x: petFrame.maxX + gap,
            y: petFrame.midY - size.height / 2
        )
        if origin.x + size.width > visible.maxX - 1 {
            origin.x = petFrame.minX - gap - size.width
        }
        origin.x = min(max(origin.x, visible.minX + 2), visible.maxX - size.width - 2)
        origin.y = min(max(origin.y, visible.minY + 2), visible.maxY - size.height - 2)

        panel.setFrame(NSRect(origin: origin, size: size), display: false)
        panel.orderFrontRegardless()
        Log.app.info("action ring shown at \(origin.x), \(origin.y)")

        hideTimer?.invalidate()
        let timer = Timer(timeInterval: 20, repeats: false) { [weak self] _ in
            Task { @MainActor in self?.hide(reason: "timeout") }
        }
        RunLoop.main.add(timer, forMode: .common)
        hideTimer = timer
    }

    func hide(reason: String = "") {
        hideTimer?.invalidate()
        hideTimer = nil
        if panel?.isVisible == true {
            Log.app.info("action ring hidden (\(reason, privacy: .public))")
        }
        panel?.orderOut(nil)
    }

    private func ensurePanel() -> ActionRingPanel {
        if let panel { return panel }

        let actions = PetAction.allCases
        let view = ActionRingView(actions: actions)
        let size = Self.panelSize
        let hosting = RingHostingView(rootView: view)
        hosting.frame = NSRect(x: 0, y: 0, width: size.width, height: size.height)
        hosting.actions = actions
        hosting.onSelect = { [weak self] action in
            guard let self else { return }
            self.hide(reason: "select \(action.rawValue)")
            self.onSelect?(action)
        }
        hosting.onDismiss = { [weak self] in
            self?.hide(reason: "dismiss tap")
        }

        let panel = ActionRingPanel(size: size)
        panel.contentView = hosting
        self.panel = panel
        return panel
    }
}

/// 面板从不成为 key window：SwiftUI 的 tap 手势在这里不一定触发，
/// 第一次点击也容易被系统当成「激活窗口」吞掉。
/// 所以直接在视图层按按钮圆心命中，第一下点击就生效。
private final class RingHostingView: NSHostingView<ActionRingView> {
    var actions: [PetAction] = []
    var onSelect: ((PetAction) -> Void)?
    var onDismiss: (() -> Void)?

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    override func mouseDown(with event: NSEvent) {
        let point = convert(event.locationInWindow, from: nil)
        // SwiftUI 布局坐标以左上角为原点；NSHostingView 一般已是 flipped，
        // 未 flipped 时需要手动翻转 y
        let local = isFlipped
            ? point
            : CGPoint(x: point.x, y: bounds.height - point.y)
        if let action = action(at: local) {
            onSelect?(action)
        } else {
            onDismiss?()
        }
    }

    /// 菜单盖在宠物上方，再点一次右键收起，保持「右键开合」的直觉
    override func rightMouseDown(with event: NSEvent) {
        onDismiss?()
    }

    private func action(at point: CGPoint) -> PetAction? {
        guard !actions.isEmpty else { return nil }
        let radius = Double(ActionRingController.buttonSize) / 2 + 6
        for (index, action) in actions.enumerated() {
            guard index < ActionRingController.buttonCenters.count else { continue }
            let center = ActionRingController.buttonCenters[index]
            let dx = Double(point.x - center.x)
            let dy = Double(point.y - center.y)
            if (dx * dx + dy * dy).squareRoot() <= radius {
                return action
            }
        }
        return nil
    }
}

/// 透明、无边框、不激活的浮层，只承载一条竖排菜单。
@MainActor
final class ActionRingPanel: NSPanel {
    init(size: CGSize) {
        super.init(
            contentRect: NSRect(x: 0, y: 0, width: size.width, height: size.height),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        level = .floating
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle, .stationary]
        isMovableByWindowBackground = false
        hidesOnDeactivate = false
        // 不尝试成为 key window，否则点击会被系统吞掉用于「激活」而到不了按钮
        becomesKeyOnlyIfNeeded = true
        isReleasedWhenClosed = false
        animationBehavior = .none
    }

    override var canBecomeKey: Bool { false }
    override var canBecomeMain: Bool { false }
}

// MARK: - SwiftUI 竖排菜单

private enum RingStyle {
    static let iceDeep = Color(red: 0.14, green: 0.36, blue: 0.58)
    static let iceMid = Color(red: 0.40, green: 0.64, blue: 0.88)
    static let iceLight = Color(red: 0.55, green: 0.78, blue: 0.95)
    static let gold = Color(red: 0.93, green: 0.79, blue: 0.47)
}

private struct ActionRingView: View {
    let actions: [PetAction]

    var body: some View {
        ZStack {
            ForEach(Array(actions.enumerated()), id: \.element) { index, action in
                let center = index < ActionRingController.buttonCenters.count
                    ? ActionRingController.buttonCenters[index]
                    : .zero
                ActionMenuButton(action: action)
                    .position(center)
            }
        }
        .frame(
            width: ActionRingController.panelSize.width,
            height: ActionRingController.panelSize.height
        )
    }
}

private struct ActionMenuButton: View {
    let action: PetAction

    @State private var hovered = false

    /// 冰蓝线性图标，比系统 emoji 更贴合甘雨的气质；缺失时回落到 emoji。
    /// 哭用「站立小人 + 泪滴」组合，保持和其他三个 figure 图标同一种剪影。
    private var symbolName: String {
        switch action {
        case .jump: return "figure.gymnastics"
        case .walk: return "figure.walk"
        case .stretch: return "figure.flexibility"
        case .cry: return "figure.stand"
        }
    }

    private var hasSymbol: Bool {
        NSImage(systemSymbolName: symbolName, accessibilityDescription: nil) != nil
    }

    private var tear: some View {
        Image(systemName: "drop.fill")
            .font(.system(size: 6.5, weight: .semibold))
            .offset(x: 7, y: -6.5)
    }

    private var iconGradient: LinearGradient {
        LinearGradient(
            colors: [RingStyle.iceDeep, RingStyle.iceMid],
            startPoint: .top,
            endPoint: .bottom
        )
    }

    var body: some View {
        ZStack {
            Circle().fill(.ultraThinMaterial)
            Circle().fill(
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.78),
                        Color(red: 0.82, green: 0.92, blue: 1.0).opacity(0.48),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                )
            )
            Circle().strokeBorder(
                LinearGradient(
                    colors: [
                        Color.white.opacity(0.95),
                        RingStyle.iceLight.opacity(0.7),
                    ],
                    startPoint: .topLeading,
                    endPoint: .bottomTrailing
                ),
                lineWidth: 1
            )
            // 常驻的淡金细描，悬停时点亮
            Circle()
                .strokeBorder(
                    RingStyle.gold.opacity(hovered ? 1 : 0.28),
                    lineWidth: hovered ? 1.5 : 0.8
                )
                .padding(3.5)

            if hasSymbol {
                ZStack {
                    Image(systemName: symbolName)
                        .font(.system(size: 22, weight: .medium))
                    if action == .cry {
                        tear
                    }
                }
                .foregroundStyle(iconGradient)
            } else {
                Text(action.emoji)
                    .font(.system(size: 20))
            }
        }
        .frame(width: ActionRingController.buttonSize, height: ActionRingController.buttonSize)
        .shadow(color: Color.black.opacity(0.14), radius: 5, y: 2)
        .shadow(
            color: RingStyle.iceMid.opacity(hovered ? 0.45 : 0.18),
            radius: hovered ? 10 : 6
        )
        .scaleEffect(hovered ? 1.08 : 1)
        .onHover { hovered = $0 }
        .animation(.easeOut(duration: 0.15), value: hovered)
        .help(action.title)
    }
}
