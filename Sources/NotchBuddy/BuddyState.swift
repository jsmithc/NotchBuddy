import AppKit
import Foundation
import IOKit
import Observation
import ServiceManagement
import SwiftUI

@MainActor
@Observable
final class BuddyState {
    var isExpanded: Bool = false
    var isPinned: Bool = false
    var isDragTargeted: Bool = false
    var isTypingFieldActive: Bool = false
    var selectedTab: BuddyTab = .home
    var showMirror: Bool = false
    var launchAtLogin: Bool = false
    var isCaffeineActive: Bool = false
    var isDesktopHidden: Bool = false
    var isHiddenForFullscreen: Bool = false

    var batteryPercent: Int = 100
    var isPluggedIn: Bool = false
    var clockText: String = ""

    let prefs = BuddyPreferences()
    let audio = AudioController()
    let clipboard = ClipboardMonitor()
    let fileCache = FileCacheStore()
    let dropFolders = DropFoldersStore()
    let aiChat = AIChatController()
    let voice = BuddyVoiceController()
    let pills = NotchPillController()
    let selectionActions = SelectionActionController()
    let calendar = CalendarMeetingController()
    let timer = TimerController()
    let updater = UpdateManager()
    let hud = SystemHUDMonitor()
    let telemetry = SystemTelemetryMonitor()
    let modelScanner = LocalModelScanner()
    let accounts = AccountController()
    let buddyRouter = AutomaticBuddyRouter()
    let openAIAccount = OpenAIAccount()
    var settingsSection: SettingsSection = .accounts
    var onOpenBuddyWindow: (() -> Void)?
    func openBuddyWindow() { onOpenBuddyWindow?() }
    func scanModels() {
        modelScanner.scan(customEndpoint: prefs.aiEndpoint, provider: prefs.aiProvider, apiKey: prefs.aiApiKey, folders: prefs.modelSearchFolders)
    }

    func configureLocalDefaults() {
        if prefs.localServerPath.isEmpty {
            prefs.localServerPath = modelScanner.serverBinaries.first(where: { $0.hasPrefix("/opt/homebrew") || $0.contains("/Library/Application Support/") }) ?? modelScanner.serverBinaries.first ?? ""
        }
        if prefs.aiProvider == .local, prefs.localModelPath.isEmpty,
           prefs.aiModel.isEmpty || prefs.aiModel == AIProviderKind.recommendedModelName,
           let model = modelScanner.discoveredModels.first(where: { $0.source == "GGUF" && $0.name.lowercased().contains("ornith") }) {
            prefs.selectDiscoveredModel(model)
        }
    }

    func refreshProviderModels() {
        let provider = prefs.aiProvider, endpoint = prefs.aiEndpoint, configuredKey = prefs.aiApiKey
        if provider == .local { scanModels(); return }
        if provider == .lapis || provider == .lapisCrew {
            Task {
                await accounts.refreshLapis(prefs: prefs, scanner: modelScanner)
                if modelScanner.discoveredModels.contains(where: { $0.source == AIProviderKind.lapisCrew.rawValue }) {
                    buddyRouter.noteCrewCatalogReachable(state: self)
                }
            }
            return
        }
        Task {
            do {
                let key = provider == .openAICompatible && configuredKey.isEmpty && OpenAIAccount.isConnected
                    ? try await OpenAIAccount.accessToken() : configuredKey
                let models = try await LocalModelScanner.probe(endpoint: endpoint, source: provider.rawValue, apiKey: key)
                modelScanner.discoveredModels.removeAll { $0.source == provider.rawValue }
                modelScanner.discoveredModels += models
            } catch {
                modelScanner.scanMessage = "Could not refresh \(provider.rawValue): \(error.localizedDescription)"
            }
        }
    }

    private var caffeineProcess: Process?

    var hasInteractiveDropDown: Bool {
        selectionActions.isPresented
            || calendar.showPreflightPill
            || (pills.activePill?.isInteractive == true)
    }

    var currentExpandedHeight: CGFloat {
        if prefs.widthPreset == .standard { return 234 }
        if selectedTab == .home && !showMirror {
            switch prefs.widthPreset {
            case .compact: return 224
            case .standard: return 234
            case .wide: return 244
            }
        }
        return prefs.widthPreset.height
    }

    var onLayoutChange: (() -> Void)?
    var onRequestKeyFocus: (() -> Void)?

    private var clockTimer: Timer?
    private var collapseWork: DispatchWorkItem?
    private var lastCollapsedAt: Date?
    private let resumeTabWindow: TimeInterval = 10.0
    private let formatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "h:mm a"
        return df
    }()

    init() {
        self.launchAtLogin = (SMAppService.mainApp.status == .enabled)
        self.selectedTab = prefs.visibleMainTabs.contains(.home) ? .home : (prefs.visibleMainTabs.first ?? .home)
        self.hud.enabled = prefs.enableHUDs
        self.hud.onVolumeChanged = { [weak self] in
            self?.audio.refreshSystemAudio()
        }
        self.hud.onAccessibilityRechecked = { [weak self] in
            self?.voice.recheckAccessibilityAndPermissions()
        }
        self.voice.enabled = prefs.micKeyPushToTalk
        self.voice.onTranscriptReady = { [weak self] transcript in
            guard let self else { return }
            self.aiChat.sendVoicePrompt(transcript, using: self.prefs)
        }
        self.pills.enableHardwarePills = prefs.enableHardwarePills
        self.pills.enableDownloadsPill = prefs.enableDownloadsPill
        self.pills.onPillVisibilityChanged = { [weak self] in
            self?.onLayoutChange?()
        }
        self.selectionActions.onPresentationChanged = { [weak self] in
            self?.onLayoutChange?()
        }
        self.calendar.onPreflightChanged = { [weak self] in
            self?.onLayoutChange?()
        }
        self.aiChat.onStartTimerMinutes = { [weak self] mins in
            self?.timer.setPreset(minutes: mins)
            self?.timer.start()
        }
        self.aiChat.onApplyCustomStyle = { [weak self] style in
            guard let self else { return }
            withAnimation(.spring(response: 0.32, dampingFraction: 0.78)) {
                self.prefs.saveAndEquipCustomStyle(style)
            }
            self.aiChat.recentHappyBurst = true
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) { [weak self] in
                self?.aiChat.recentHappyBurst = false
            }
        }
        updateSystemPill()
        modelScanner.onDiscovery = { [weak self] in self?.configureLocalDefaults() }
        configureLocalDefaults()
        if ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] != "1" {
            scanModels()
            buddyRouter.start(state: self)
            aiChat.onProviderFailure = { [weak self] provider in
                if provider == .lapisCrew, self?.prefs.automaticBuddyRouting == true { self?.buddyRouter.noteCrewFailure() }
            }
            aiChat.beforeSend = { [weak self] in
                guard let self else { return }
                await self.buddyRouter.prepare(state: self)
            }
            Task {
                await accounts.refreshLapis(prefs: prefs, scanner: modelScanner)
                if modelScanner.discoveredModels.contains(where: { $0.source == AIProviderKind.lapisCrew.rawValue }) {
                    buddyRouter.noteCrewCatalogReachable(state: self)
                }
            }
        }

        clockTimer = Timer.scheduledTimer(withTimeInterval: 10.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.updateSystemPill() }
        }
        if let clockTimer { RunLoop.main.add(clockTimer, forMode: .common) }
    }

    func stop() {
        clockTimer?.invalidate()
        clockTimer = nil
        buddyRouter.stop()
        aiChat.stop()
        voice.stop()
        pills.stop()
        calendar.stop()
        LocalModelRuntime.shared.shutdown()
        accounts.cancelConnection()
        audio.stop()
        clipboard.stop()
        timer.pause()
        updater.stop()
        hud.stop()
        telemetry.stop()
        stopCaffeine()
        fileCache.clear()
    }

    func toggleCaffeine() {
        if isCaffeineActive {
            stopCaffeine()
        } else {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: "/usr/bin/caffeinate")
            proc.arguments = ["-di"]
            do {
                try proc.run()
                caffeineProcess = proc
                isCaffeineActive = true
            } catch {
                isCaffeineActive = false
            }
        }
    }

    private func stopCaffeine() {
        if let proc = caffeineProcess, proc.isRunning {
            proc.terminate()
        }
        caffeineProcess = nil
        isCaffeineActive = false
    }

    func toggleDarkMode() {
        DispatchQueue.global(qos: .userInitiated).async {
            var err: NSDictionary?
            NSAppleScript(source: "tell application \"System Events\" to tell appearance preferences to set dark mode to not dark mode")?.executeAndReturnError(&err)
        }
    }

    func toggleHideDesktop() {
        isDesktopHidden.toggle()
        let showDesktop = isDesktopHidden ? "false" : "true"
        DispatchQueue.global(qos: .userInitiated).async {
            let defaults = Process()
            defaults.executableURL = URL(fileURLWithPath: "/usr/bin/defaults")
            defaults.arguments = ["write", "com.apple.finder", "CreateDesktop", "-bool", showDesktop]
            try? defaults.run()
            defaults.waitUntilExit()

            let kill = Process()
            kill.executableURL = URL(fileURLWithPath: "/usr/bin/killall")
            kill.arguments = ["Finder"]
            try? kill.run()
        }
    }

    func expand(tab: BuddyTab? = nil) {
        collapseWork?.cancel()
        collapseWork = nil
        if let tab {
            selectedTab = tab
        } else if !isExpanded {
            let withinResumeWindow = lastCollapsedAt.map { Date().timeIntervalSince($0) <= resumeTabWindow } ?? false
            let canResumeCurrent = withinResumeWindow && (selectedTab == .settings || prefs.visibleMainTabs.contains(selectedTab))
            if !canResumeCurrent {
                selectedTab = prefs.visibleMainTabs.contains(.home) ? .home : (prefs.visibleMainTabs.first ?? .home)
            }
        } else if selectedTab != .settings && !prefs.visibleMainTabs.contains(selectedTab) {
            selectedTab = prefs.visibleMainTabs.first ?? .home
        }
        if !isExpanded {
            updateSystemPill()
            audio.refresh()
            withAnimation(.spring(response: 0.36, dampingFraction: 0.84, blendDuration: 0.12)) {
                isExpanded = true
            }
            onLayoutChange?()
        }
        if selectedTab == .buddy || selectedTab == .settings {
            onRequestKeyFocus?()
        }
    }

    func scheduleCollapse(delay: TimeInterval = 0.16) {
        guard !isPinned, !isDragTargeted, !isTypingFieldActive else { return }
        guard collapseWork == nil else { return } // Don't reset an already-pending collapse!
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                guard let self else { return }
                self.collapseWork = nil
                guard !self.isPinned, !self.isDragTargeted else { return }
                self.isTypingFieldActive = false
                self.showMirror = false
                self.lastCollapsedAt = Date()
                withAnimation(.spring(response: 0.26, dampingFraction: 0.90, blendDuration: 0.10)) {
                    self.isExpanded = false
                }
                self.onLayoutChange?()
            }
        }
        collapseWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
    }

    func cancelCollapse() {
        collapseWork?.cancel()
        collapseWork = nil
    }

    func toggleExpanded() {
        if isExpanded {
            isPinned = false
            isTypingFieldActive = false
            showMirror = false
            lastCollapsedAt = Date()
            withAnimation(.spring(response: 0.26, dampingFraction: 0.90, blendDuration: 0.10)) {
                isExpanded = false
            }
            onLayoutChange?()
        } else {
            expand()
        }
    }

    func setLaunchAtLogin(_ enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        } catch {
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        }
    }

    func updateSystemPill() {
        clockText = formatter.string(from: Date())
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard service != 0 else { return }
        defer { IOObjectRelease(service) }
        var propsRef: Unmanaged<CFMutableDictionary>?
        if IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
           let props = propsRef?.takeRetainedValue() as? [String: Any] {
            batteryPercent = (props["CurrentCapacity"] as? NSNumber)?.intValue ?? batteryPercent
            isPluggedIn = (props["ExternalConnected"] as? Bool) ?? isPluggedIn
        }
    }
}
