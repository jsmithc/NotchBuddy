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
    private var globalScrollMonitor: Any?
    private var localScrollMonitor: Any?
    private var pointerPollTimer: Timer?
    private var fullscreenTimer: Timer?
    private var screenObserver: NSObjectProtocol?
    private let hotkeys = GlobalHotKeyManager()
    private var currentScreenID: CGDirectDisplayID = 0
    private var pointerOutsideExpanded = false

    private let panelMaxWidth: CGFloat = 720
    private let panelMaxHeight: CGFloat = 336

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(.accessory)
        setupEditMenu()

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
        state.pills.onPillShown = { [weak self] in
            self?.panel.orderFrontRegardless()
            self?.syncPanelInteraction()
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
        if let globalScrollMonitor { NSEvent.removeMonitor(globalScrollMonitor) }
        if let localScrollMonitor { NSEvent.removeMonitor(localScrollMonitor) }
        if let screenObserver { NotificationCenter.default.removeObserver(screenObserver) }
    }

    // MARK: - URL Scheme (`notchbuddy://notify`, `ask`, `timer`, `tab`, `toggle`)

    func application(_ application: NSApplication, open urls: [URL]) {
        for url in urls {
            handleDeepLink(url)
        }
    }

    func handleDeepLink(_ url: URL) {
        guard url.scheme?.lowercased() == "notchbuddy" else { return }
        let host = (url.host ?? "").lowercased()
        let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems ?? []
        func query(_ name: String) -> String? {
            items.first(where: { $0.name.lowercased() == name })?.value
        }

        switch host {
        case "notify":
            let title = query("title") ?? query("text") ?? "NotchBuddy"
            let subtitle = query("subtitle") ?? query("body")
            let icon = query("icon") ?? "bell.badge.fill"
            let tint = query("tint") ?? query("color") ?? "accent"
            let duration = query("duration").flatMap(Double.init) ?? 4.5
            let actionURL = query("url").flatMap(URL.init(string:))
            state.pills.showCustomNotification(
                title: title,
                subtitle: subtitle,
                icon: icon,
                tint: tint,
                duration: duration,
                actionURL: actionURL
            )
            panel.orderFrontRegardless()

        case "ask":
            let prompt = (query("q") ?? query("prompt") ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            if let modeRaw = query("mode")?.lowercased() {
                if modeRaw == "coder" { state.aiChat.persona = .coder }
                else if modeRaw == "concise" { state.aiChat.persona = .concise }
                else if modeRaw == "chat" || modeRaw == "assistant" { state.aiChat.persona = .assistant }
            }
            state.expand(tab: .buddy)
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
            if !prompt.isEmpty {
                state.aiChat.sendVoicePrompt(prompt, using: state.prefs)
            }

        case "timer":
            let mins = max(1, query("min").flatMap(Int.init) ?? query("minutes").flatMap(Int.init) ?? 15)
            state.timer.setPreset(minutes: mins)
            state.timer.start()
            state.pills.showCustomNotification(
                title: "Timer Started · \(mins)m",
                subtitle: "Counting down in your right wing",
                icon: "timer",
                tint: "orange",
                duration: 2.5
            )

        case "tab":
            let raw = (query("name") ?? "home").lowercased()
            let target: BuddyTab = {
                switch raw {
                case "audio", "music": return .audio
                case "clip", "clipboard": return .clipboard
                case "files", "cache": return .files
                case "buddy", "ai", "chat": return .buddy
                case "more", "tools", "timer", "notes": return .tools
                case "settings", "customize": return .settings
                default: return .home
                }
            }()
            DiagnosticsLog.append("Deep link tab: \(target.rawValue)")
            state.expand(tab: target)
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)

        case "toggle":
            state.toggleExpanded()
            if state.isExpanded {
                NSApp.activate(ignoringOtherApps: true)
                panel.makeKeyAndOrderFront(nil)
            }

        case "palette":
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)
            state.openCommandPalette()

        case "agent":
            let tool = query("tool") ?? query("name") ?? "Codex"
            let agentState = query("state") ?? query("status") ?? "done"
            let title = query("title") ?? query("message")
            let repo = query("repo") ?? query("project")
            state.agentMonitor.handleHookEvent(toolRaw: tool, stateRaw: agentState, title: title, repo: repo)

        case "focus-agent":
            let raw = (query("tool") ?? "").lowercased()
            let target = ExternalCodingAgent.allCases.first { $0.rawValue.lowercased() == raw || raw.contains($0.rawValue.lowercased()) } ?? .antigravity
            state.agentMonitor.focusApp(for: target)

        case "brief", "morning-brief":
            state.runMorningBriefNow()

        case "open-chat":
            if let idStr = query("id"), let uuid = UUID(uuidString: idStr) {
                state.aiChat.selectChat(uuid)
            }
            state.expand(tab: .buddy)
            NSApp.activate(ignoringOtherApps: true)
            panel.makeKeyAndOrderFront(nil)

        default:
            break
        }
    }

    private func showBuddyWindow() {
        if buddyWindow == nil {
            let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 820, height: 550), styleMask: [.titled, .closable, .miniaturizable, .resizable], backing: .buffered, defer: false)
            window.title = "Buddy"
            window.delegate = self
            window.minSize = NSSize(width: 680, height: 420)
            window.isReleasedWhenClosed = false
            let hosting = NSHostingView(rootView: BuddyChatTabView(state: state).padding(18).background(Color.black).preferredColorScheme(.dark))
            // minSize is set above; skip per-update intrinsic size/constraint work (see setupPanel).
            hosting.sizingOptions = []
            window.contentView = hosting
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

    /// Accessory apps have no visible menu bar, but macOS needs Edit menu items to route
    /// Cmd+C, Cmd+V, Cmd+X, Cmd+A and undo/redo to the focused text field.
    private func setupEditMenu() {
        let mainMenu = NSMenu()

        let appItem = NSMenuItem()
        mainMenu.addItem(appItem)
        let appMenu = NSMenu()
        appMenu.addItem(withTitle: "Quit NotchBuddy", action: #selector(NSApplication.terminate(_:)), keyEquivalent: "q")
        appItem.submenu = appMenu

        let editItem = NSMenuItem()
        mainMenu.addItem(editItem)
        let editMenu = NSMenu(title: "Edit")
        editMenu.addItem(withTitle: "Undo", action: Selector(("undo:")), keyEquivalent: "z")
        editMenu.addItem(withTitle: "Redo", action: Selector(("redo:")), keyEquivalent: "Z")
        editMenu.addItem(.separator())
        editMenu.addItem(withTitle: "Cut", action: #selector(NSText.cut(_:)), keyEquivalent: "x")
        editMenu.addItem(withTitle: "Copy", action: #selector(NSText.copy(_:)), keyEquivalent: "c")
        editMenu.addItem(withTitle: "Paste", action: #selector(NSText.paste(_:)), keyEquivalent: "v")
        editMenu.addItem(withTitle: "Select All", action: #selector(NSText.selectAll(_:)), keyEquivalent: "a")
        editItem.submenu = editMenu

        NSApp.mainMenu = mainMenu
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
        hotkeys.onSelectionQuickAction = { [weak self] in
            guard let self else { return }
            self.state.selectionActions.triggerFromHotkey()
            self.panel.orderFrontRegardless()
            self.syncPanelInteraction()
        }
        hotkeys.onOpenPalette = { [weak self] in
            guard let self else { return }
            NSApp.activate(ignoringOtherApps: true)
            self.panel.makeKeyAndOrderFront(nil)
            self.state.openCommandPalette()
        }
        hotkeys.register()
    }

    private func setupFullscreenMonitor() {
        fullscreenTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.updateFullscreenVisibility() }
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
        // The panel is a fixed-size, manually positioned window. With the default sizing
        // options NSHostingView recomputes the whole tree's min/ideal/max size and pushes
        // Auto Layout constraint updates on every SwiftUI change, so each frame of any
        // TimelineView (equalizer, wing progress, coffee icon, pets) re-laid out the
        // entire notch workspace. Nothing needs the hosting view's intrinsic size.
        hosting.sizingOptions = []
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
        let needsMouse = state.isExpanded || state.hasInteractiveDropDown
        panel.ignoresMouseEvents = !needsMouse
        if needsMouse {
            panel.orderFrontRegardless()
        }
    }

    private func collapsedInteractiveRect(screen: NSRect) -> NSRect? {
        if state.selectionActions.isPresented {
            let w: CGFloat = 468
            let h: CGFloat = geometry.notchHeight + 178
            return NSRect(x: screen.midX - w / 2.0, y: screen.maxY - h, width: w, height: h)
        }
        if state.calendar.showPreflightPill {
            let w: CGFloat = 428
            let h: CGFloat = geometry.notchHeight + 66
            return NSRect(x: screen.midX - w / 2.0, y: screen.maxY - h, width: w, height: h)
        }
        if let pill = state.pills.activePill, pill.isInteractive {
            let w: CGFloat = 428
            let h: CGFloat = geometry.notchHeight + 54
            return NSRect(x: screen.midX - w / 2.0, y: screen.maxY - h, width: w, height: h)
        }
        return nil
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

        globalScrollMonitor = NSEvent.addGlobalMonitorForEvents(matching: [.scrollWheel]) { [weak self] event in
            let deltaY = event.scrollingDeltaY
            let precise = event.hasPreciseScrollingDeltas
            let optionHeld = event.modifierFlags.contains(.option)
            let location = NSEvent.mouseLocation
            Task { @MainActor in
                self?.handleNotchScroll(at: location, deltaY: deltaY, precise: precise, optionHeld: optionHeld)
            }
        }

        localScrollMonitor = NSEvent.addLocalMonitorForEvents(matching: [.scrollWheel]) { [weak self] event in
            let deltaY = event.scrollingDeltaY
            let precise = event.hasPreciseScrollingDeltas
            let optionHeld = event.modifierFlags.contains(.option)
            let location = NSEvent.mouseLocation
            Task { @MainActor in
                self?.handleNotchScroll(at: location, deltaY: deltaY, precise: precise, optionHeld: optionHeld)
            }
            return event
        }

        // Reliable 30 Hz pointer check so entering behind the notch or leaving the window is never missed
        pointerPollTimer = Timer.scheduledTimer(withTimeInterval: 0.033, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated {
                let location = NSEvent.mouseLocation
                let isDragging = (NSEvent.pressedMouseButtons & 1) != 0
                self?.handlePointer(at: location, isDragging: isDragging, isClick: false)
            }
        }
        if let pointerPollTimer {
            RunLoop.main.add(pointerPollTimer, forMode: .common)
        }
    }

    private func handlePointer(at point: NSPoint, isDragging: Bool, isClick: Bool) {
        // Multi-monitor follow when enabled and collapsed. Skip the screen lookup while the
        // pointer is still on the current screen — doing it on every 30 Hz tick hits SkyLight.
        if !state.isExpanded, state.prefs.followActiveScreen, !geometry.screenFrame.contains(point) {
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
                pointerOutsideExpanded = false
                state.cancelCollapse()
                if isClick {
                    NSApp.activate(ignoringOtherApps: true)
                    panel.makeKeyAndOrderFront(nil)
                }
            } else if state.isCommandPaletteOpen {
                // The palette stays open while the mouse is outside the notch. A click outside closes it.
                if isClick {
                    state.closeCommandPalette(reason: "outside click")
                    state.scheduleCollapse(delay: 0.14)
                }
            } else {
                // The mouse left the notch: clear the SwiftUI focus request once and drop
                // text-field focus so a pending refocus cannot keep the panel open.
                if !pointerOutsideExpanded {
                    pointerOutsideExpanded = true
                    state.chatFocusResetRequest &+= 1
                }
                if state.isTypingFieldActive {
                    state.isTypingFieldActive = false
                    panel.makeFirstResponder(nil)
                }
                state.scheduleCollapse(delay: 0.14)
            }
        } else {
            pointerOutsideExpanded = false
            // Enable clicking directly on interactive collapsed wings or active drop-down pills without blocking the rest of the screen
            let wingHitWidth = geometry.notchWidth + 230
            let wingStripRect = NSRect(
                x: screen.midX - wingHitWidth / 2.0,
                y: screen.maxY - geometry.notchHeight,
                width: wingHitWidth,
                height: geometry.notchHeight
            )
            let activePillRect = collapsedInteractiveRect(screen: screen)
            let overInteractiveSurface = (activePillRect?.contains(point) == true)
                || (wingStripRect.contains(point) && !notchRect.contains(point))

            if panel.ignoresMouseEvents == overInteractiveSurface {
                panel.ignoresMouseEvents = !overInteractiveSurface
            }

            if notchRect.contains(point) {
                if isDragging {
                    let optionHeld = NSEvent.modifierFlags.contains(.option)
                    state.expand(tab: optionHeld ? .buddy : .files)
                } else if isClick || state.prefs.hoverToOpen {
                    state.expand()
                }
            }
        }
    }

    private func handleNotchScroll(at point: NSPoint, deltaY: CGFloat, precise: Bool, optionHeld: Bool) {
        guard state.prefs.enableNotchScroll, !state.isExpanded, abs(deltaY) > 0.1 else { return }
        let screen = geometry.screenFrame
        let scrollZone = NSRect(
            x: screen.midX - (geometry.notchWidth / 2.0 + 115),
            y: screen.maxY - (geometry.notchHeight + 12),
            width: geometry.notchWidth + 230,
            height: geometry.notchHeight + 16
        )
        guard scrollZone.contains(point) else { return }
        let step = precise ? Double(deltaY) * 0.0045 : Double(deltaY) * 0.035
        if optionHeld {
            state.hud.adjustBrightnessByScroll(delta: step)
        } else {
            state.hud.adjustVolumeByScroll(delta: step)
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

        let paletteItem = NSMenuItem(title: "Command Palette...", action: #selector(openPalette), keyEquivalent: "")
        paletteItem.target = self
        menu.addItem(paletteItem)

        let helpItem = NSMenuItem(title: "Help & What's New...", action: #selector(openHelp), keyEquivalent: "")
        helpItem.target = self
        menu.addItem(helpItem)

        let permissionsItem = NSMenuItem(title: "Permissions...", action: #selector(openPermissions), keyEquivalent: "")
        permissionsItem.target = self
        menu.addItem(permissionsItem)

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

    @objc private func openPalette() {
        NSApp.activate(ignoringOtherApps: true)
        panel.makeKeyAndOrderFront(nil)
        state.openCommandPalette()
    }

    @objc private func openHelp() {
        state.settingsSection = .help
        state.expand(tab: .settings)
    }

    @objc private func openPermissions() {
        state.settingsSection = .permissions
        state.expand(tab: .settings)
    }

    @objc private func grantHUDPermission() {
        state.hud.requestAccessibilityForHUDSuppression()
    }

    @objc private func checkUpdates() {
        state.settingsSection = .general
        state.expand(tab: .settings)
        state.updater.checkForUpdates()
    }

    @objc private func quitApp() {
        NSApp.terminate(nil)
    }
}
