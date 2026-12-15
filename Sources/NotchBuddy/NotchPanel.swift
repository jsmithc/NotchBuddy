import AppKit

struct NotchGeometry {
    let screenFrame: NSRect
    let notchWidth: CGFloat
    let notchHeight: CGFloat
    let hasPhysicalNotch: Bool

    static func current(for screen: NSScreen? = NSScreen.main ?? NSScreen.screens.first) -> NotchGeometry {
        guard let screen else {
            return NotchGeometry(
                screenFrame: NSRect(x: 0, y: 0, width: 1512, height: 982),
                notchWidth: 196,
                notchHeight: 32,
                hasPhysicalNotch: false
            )
        }

        let frame = screen.frame
        let topInset = screen.safeAreaInsets.top

        if topInset > 0,
           let leftArea = screen.auxiliaryTopLeftArea,
           let rightArea = screen.auxiliaryTopRightArea {
            let gap = max(0, rightArea.minX - leftArea.maxX)
            let width = gap > 80 ? gap : 196
            return NotchGeometry(
                screenFrame: frame,
                notchWidth: width,
                notchHeight: topInset,
                hasPhysicalNotch: true
            )
        } else {
            let menuBarHeight = max(24, frame.maxY - screen.visibleFrame.maxY)
            return NotchGeometry(
                screenFrame: frame,
                notchWidth: 186,
                notchHeight: min(menuBarHeight, 32),
                hasPhysicalNotch: false
            )
        }
    }
}

final class NotchPanel: NSPanel {
    override var canBecomeKey: Bool { true }
    override var canBecomeMain: Bool { false }

    init(contentRect: NSRect) {
        super.init(
            contentRect: contentRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        isFloatingPanel = true
        level = .statusBar + 3
        collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary, .ignoresCycle]
        isOpaque = false
        backgroundColor = .clear
        hasShadow = false
        isMovable = false
        hidesOnDeactivate = false
        acceptsMouseMovedEvents = true
        ignoresMouseEvents = true
    }
}
