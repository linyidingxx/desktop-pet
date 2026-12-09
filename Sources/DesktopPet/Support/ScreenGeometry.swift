import AppKit

enum ScreenGeometry {
    /// 点所在的屏幕（含负坐标副屏），找不到时回落主屏。
    static func screen(containing point: NSPoint) -> NSScreen {
        NSScreen.screens.first { $0.frame.contains(point) }
            ?? NSScreen.main
            ?? NSScreen.screens.first!
    }

    /// 把矩形 clamp 到屏幕可见区域内。
    static func clamp(_ rect: NSRect, to visible: NSRect) -> NSRect {
        var r = rect
        r.origin.x = max(visible.minX, min(r.origin.x, visible.maxX - r.width))
        r.origin.y = max(visible.minY, min(r.origin.y, visible.maxY - r.height))
        return r
    }

    /// 保存的位置是否仍位于某个屏幕内（防止拔掉显示器后宠物消失）。
    static func isOnAnyScreen(_ origin: NSPoint) -> Bool {
        NSScreen.screens.contains { $0.frame.insetBy(dx: -20, dy: -20).contains(origin) }
    }
}
