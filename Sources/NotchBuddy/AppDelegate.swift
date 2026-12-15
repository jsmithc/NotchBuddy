import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate {
    private var panel: NotchPanel!
    private var statusItem: NSStatusItem!
    private let state = BuddyState()
    private var geometry = NotchGeometry.current()

    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var pointerPollTimer: Timer?
    private var screenObserver: NSObjectProtocol?

    private let panelMaxWidth: CGFloat = 720
    private let panelMaxHeight: CGFloat = 310

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        setupPanel()
        setupStatusItem()
        setupMouseMonitoring()

        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in self?.repositionPanel() }
        }

        state.onLayoutChange = { [weak self] in
            self?.syncPanelInteraction()
        }
        state.onRequestKeyFocus = { [weak self] in
            guard let self else { return }
            NSApp.activate(ignoringOtherApps: true)
            self.panel.makeKeyAndOrderFront(nil)
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        state.stop()
        pointerPollTimer?.invalidate()
        pointerPollTimer = nil
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
    }

    private func setupPanel() {
        geometry = NotchGeometry.current()
        let rect = panelFrame(for: geometry)
        panel = NotchPanel(contentRect: rect)

        let rootView = NotchBuddyView(state: state, geometry: geometry)
        let hosting = NSHostingView(rootView: rootView)
        hosting.frame = NSRect(origin: .zero, size: rect.size)
        hosting.autoresizingMask = [.width, .height]
        panel.contentView = hosting
        panel.ignoresMouseEvents = true
        panel.orderFrontRegardless()
    }

    private func repositionPanel() {
        geometry = NotchGeometry.current()
        let rect = panelFrame(for: geometry)
        panel.setFrame(rect, display: true)
        if let hosting = panel.contentView as? NSHostingView<NotchBuddyView> {
            hosting.rootView = NotchBuddyView(state: state, geometry: geometry)
        }
    }

    private func panelFrame(for geom: NotchGeometry) -> NSRect {
        let x = round(geom.screenFrame.midX - panelMaxWidth / 2.0)
        let y = geom.screenFrame.maxY - panelMaxHeight
        return NSRect(x: x, y: y, width: panelMaxWidth, height: panelMaxHeight)
    }

    private func syncPanelInteraction() {
        panel.ignoresMouseEvents = !state.isExpanded
        if state.isExpanded {
            panel.orderFrontRegardless()
        }
    }

    private func setupMouseMonitoring() {
        globalMouseMonitor = NSEvent.addGlobalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDragged, .leftMouseDown]
        ) { [weak self] event in
            let isDragging = (event.type == .leftMouseDragged)
            let isClick = (event.type == .leftMouseDown)
            let location = NSEvent.mouseLocation
            Task { @MainActor in
                self?.handlePointer(at: location, isDragging: isDragging, isClick: isClick)
            }
        }

        localMouseMonitor = NSEvent.addLocalMonitorForEvents(
            matching: [.mouseMoved, .leftMouseDragged, .leftMouseDown]
        ) { [weak self] event in
            let isDragging = (event.type == .leftMouseDragged)
            let isClick = (event.type == .leftMouseDown)
            let location = NSEvent.mouseLocation
            Task { @MainActor in
                self?.handlePointer(at: location, isDragging: isDragging, isClick: isClick)
            }
            return event
        }

        // Reliable 30 Hz pointer check so entering behind the notch or leaving the window is never missed
        pointerPollTimer = Timer.scheduledTimer(withTimeInterval: 0.033, repeats: true) { [weak self] _ in
            let location = NSEvent.mouseLocation
            let isDragging = (NSEvent.pressedMouseButtons & 1) != 0
            Task { @MainActor in
                self?.handlePointer(at: location, isDragging: isDragging, isClick: false)
            }
        }
        if let pointerPollTimer {
            RunLoop.main.add(pointerPollTimer, forMode: .common)
        }
    }

    private func handlePointer(at point: NSPoint, isDragging: Bool, isClick: Bool) {
        let screen = geometry.screenFrame

        // Exact physical notch zone (triggers when cursor moves behind the notch at top-center)
        let notchRect = NSRect(
            x: screen.midX - (geometry.notchWidth / 2.0 + 4),
            y: screen.maxY - geometry.notchHeight,
            width: geometry.notchWidth + 8,
            height: geometry.notchHeight + 4
        )

        // Expanded NotchBuddy window bounds (small 6pt outer margin for smooth edge tolerance)
        let w = state.prefs.widthPreset.width + 12
        let h = state.prefs.widthPreset.height + 6
        let expandedRect = NSRect(
            x: screen.midX - w / 2.0,
            y: screen.maxY - h,
            width: w,
            height: h + 4
        )

        if state.isExpanded {
            if expandedRect.contains(point) {
                state.cancelCollapse()
            } else {
                state.scheduleCollapse(delay: 0.14)
            }
        } else {
            if notchRect.contains(point) {
                if isDragging {
                    state.expand(tab: .ramShelf)
                } else if isClick || state.prefs.hoverToOpen {
                    state.expand()
                }
            }
        }
    }

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(
                systemSymbolName: "macwindow.on.rectangle",
                accessibilityDescription: "NotchBuddy"
            )
            button.image?.isTemplate = true
        }

        let menu = NSMenu()
        let toggleItem = NSMenuItem(title: "Toggle NotchBuddy", action: #selector(toggleNotch), keyEquivalent: "")
        toggleItem.target = self
        menu.addItem(toggleItem)

        let customizeItem = NSMenuItem(title: "Customize...", action: #selector(openCustomize), keyEquivalent: ",")
        customizeItem.target = self
        menu.addItem(customizeItem)

        let updateItem = NSMenuItem(title: "Check for Updates...", action: #selector(checkUpdates), keyEquivalent: "")
        updateItem.target = self
        menu.addItem(updateItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit NotchBuddy", action: #selector(quitApp), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        statusItem.menu = menu
    }

    @objc private func toggleNotch() {
        state.toggleExpanded()
    }

    @objc private func openCustomize() {
        state.expand(tab: .settings)
    }

    @objc private func checkUpdates() {
        state.expand(tab: .settings)
        state.updater.checkForUpdates()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
