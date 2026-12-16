import AppKit
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSWindowDelegate {
    private var panel: NotchPanel!
    private var statusItem: NSStatusItem!
    private var buddyWindow: NSWindow?
    private let state = BuddyState()
    private var geometry = NotchGeometry.current()

    private var globalMouseMonitor: Any?
    private var localMouseMonitor: Any?
    private var pointerPollTimer: Timer?
    private var fullscreenTimer: Timer?
    private var screenObserver: NSObjectProtocol?
    private let hotkeys = GlobalHotKeyManager()
    private var currentScreenID: CGDirectDisplayID = 0

    private let panelMaxWidth: CGFloat = 720
    private let panelMaxHeight: CGFloat = 336

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)

        state.onOpenBuddyWindow = { [weak self] in self?.showBuddyWindow() }
        setupPanel()
        setupStatusItem()
        setupMouseMonitoring()
        setupHotkeys()
        setupFullscreenMonitor()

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
        state.hud.onHUDShown = { [weak self] in
            self?.panel.orderFrontRegardless()
        }
        state.voice.onVoiceHUDShown = { [weak self] in
            self?.panel.orderFrontRegardless()
        }
        state.onRequestKeyFocus = { [weak self] in
            guard let self else { return }
            NSApp.activate(ignoringOtherApps: true)
            self.panel.makeKeyAndOrderFront(nil)
        }

        // Permission requests are explicit in Wings settings; never repeat a launch-time prompt.
        state.hud.recheckAccessibility()
        if CommandLine.arguments.contains("--request-media-access") { state.audio.requestMediaAccess() }
        if CommandLine.arguments.contains("--inspect-media-ui") {
            Task.detached {
                let snapshot = ["Music": AccessibilityMediaReader.elements(bundle: "com.apple.Music"), "Safari": AccessibilityMediaReader.elements(bundle: "com.apple.Safari")]
                if let data = try? JSONEncoder().encode(snapshot) {
                    try? data.write(to: FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Logs/NotchBuddy/media-accessibility.json"), options: .atomic)
                }
            }
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        state.stop()
        hotkeys.unregister()
        pointerPollTimer?.invalidate()
        pointerPollTimer = nil
        fullscreenTimer?.invalidate()
        fullscreenTimer = nil
        if let globalMouseMonitor { NSEvent.removeMonitor(globalMouseMonitor) }
        if let localMouseMonitor { NSEvent.removeMonitor(localMouseMonitor) }
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
    }

    private func showBuddyWindow() {
        if buddyWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 550), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
            window.title = "Buddy"
            window.delegate = self
            window.minSize = NSSize(width: 680, height: 420)
            window.isReleasedWhenClosed = false
            window.contentView = NSHostingView(rootView: BuddyChatTabView(state: state).padding(18).background(Color.black).preferredColorScheme(.dark))
            window.center()
            buddyWindow = window
        }
        NSApp.activate(ignoringOtherApps: true)
        buddyWindow?.makeKeyAndOrderFront(nil)
    }

    func windowWillClose(_ notification: Notification) {
        if let window = notification.object as? NSWindow, window === buddyWindow {
            window.contentView = nil
            buddyWindow = nil
            state.isTypingFieldActive = false
        }
    }

    private func setupHotkeys() {
        hotkeys.onToggleNotch = { [weak self] in
            guard let self else { return }
            self.state.toggleExpanded()
            if self.state.isExpanded {
                NSApp.activate(ignoringOtherApps: true)
                self.panel.makeKeyAndOrderFront(nil)
            }
        }
        hotkeys.onOpenClipboard = { [weak self] in
            guard let self else { return }
            self.state.expand(tab: .clipboard)
            NSApp.activate(ignoringOtherApps: true)
            self.panel.makeKeyAndOrderFront(nil)
        }
        hotkeys.register()
    }

    private func setupFullscreenMonitor() {
        fullscreenTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.updateFullscreenVisibility() }
        }
        if let fullscreenTimer { RunLoop.main.add(fullscreenTimer, forMode: .common) }
    }

    private func updateFullscreenVisibility() {
        guard state.prefs.hideInFullscreen else {
            if state.isHiddenForFullscreen { state.isHiddenForFullscreen = false }
            return
        }
        let targetScreen = preferredScreen(for: NSEvent.mouseLocation)
        let screenFrame = targetScreen.frame
        // Check if an active non-system window fills the entire display frame (fullscreen video/app)
        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let list = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else { return }
        let myPID = ProcessInfo.processInfo.processIdentifier
        var foundFullscreen = false
        for win in list {
            guard let layer = win[kCGWindowLayer as String] as? Int, layer == 0,
                  let pid = win[kCGWindowOwnerPID as String] as? pid_t, pid != myPID,
                  let owner = win[kCGWindowOwnerName as String] as? String,
                  owner != "Dock" && owner != "Window Server" && owner != "Finder",
                  let bounds = win[kCGWindowBounds as String] as? [String: CGFloat],
                  let w = bounds["Width"], let h = bounds["Height"] else {
                continue
            }
            if abs(w - screenFrame.width) < 4 && abs(h - screenFrame.height) < 4 {
                foundFullscreen = true
                break
            }
        }
        if state.isHiddenForFullscreen != foundFullscreen {
            state.isHiddenForFullscreen = foundFullscreen
        }
    }

    private func preferredScreen(for point: NSPoint) -> NSScreen {
        if state.prefs.followActiveScreen,
           let underCursor = NSScreen.screens.first(where: { $0.frame.contains(point) }) {
            return underCursor
        }
        if let notched = NSScreen.screens.first(where: { $0.safeAreaInsets.top > 0 }) {
            return notched
        }
        return NSScreen.main ?? NSScreen.screens.first!
    }

    private func displayID(for screen: NSScreen) -> CGDirectDisplayID {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? CGDirectDisplayID) ?? 0
    }

    private func setupPanel() {
        let target = preferredScreen(for: NSEvent.mouseLocation)
        currentScreenID = displayID(for: target)
        geometry = NotchGeometry.current(for: target)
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

    private func repositionPanel(to screen: NSScreen? = nil) {
        let target = screen ?? preferredScreen(for: NSEvent.mouseLocation)
        currentScreenID = displayID(for: target)
        geometry = NotchGeometry.current(for: target)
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
        // Multi-monitor follow when enabled and collapsed
        if !state.isExpanded {
            let target = preferredScreen(for: point)
            let targetID = displayID(for: target)
            if targetID != 0 && targetID != currentScreenID {
                repositionPanel(to: target)
            }
        }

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
        let h = state.currentExpandedHeight + 6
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
                    state.expand(tab: .files)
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

        let hudPermItem = NSMenuItem(title: "Hide Native macOS HUD (Accessibility)...", action: #selector(grantHUDPermission), keyEquivalent: "")
        hudPermItem.target = self
        menu.addItem(hudPermItem)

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

    @objc private func grantHUDPermission() {
        state.hud.requestAccessibilityForHUDSuppression()
    }

    @objc private func checkUpdates() {
        state.expand(tab: .settings)
        state.updater.checkForUpdates()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
