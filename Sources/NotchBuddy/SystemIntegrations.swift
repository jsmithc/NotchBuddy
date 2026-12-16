import AppKit
import ApplicationServices
import Carbon
import Darwin
import Foundation
import IOKit
import Observation

// MARK: - Live System HUD (Volume & Brightness changes in the notch wings)

enum SystemHUDKind: Equatable {
    case volume(level: Double, muted: Bool)
    case brightness(level: Double)

    var icon: String {
        switch self {
        case .volume(let level, let muted):
            if muted || level <= 0.01 { return "speaker.slash.fill" }
            if level < 0.35 { return "speaker.wave.1.fill" }
            if level < 0.70 { return "speaker.wave.2.fill" }
            return "speaker.wave.3.fill"
        case .brightness:
            return "sun.max.fill"
        }
    }

    var fraction: Double {
        switch self {
        case .volume(let level, let muted): return muted ? 0 : level
        case .brightness(let level): return level
        }
    }

    var label: String {
        switch self {
        case .volume(let level, let muted):
            return muted ? "Mute" : "\(Int((level * 100).rounded()))%"
        case .brightness(let level):
            return "\(Int((level * 100).rounded()))%"
        }
    }
}

@MainActor
enum BrightnessController {
    private typealias GetBrightnessFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32
    private typealias SetBrightnessFn = @convention(c) (CGDirectDisplayID, Float) -> Int32

    private static let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY)

    private static let getFn: GetBrightnessFn? = {
        guard let handle, let sym = dlsym(handle, "DisplayServicesGetBrightness") else { return nil }
        return unsafeBitCast(sym, to: GetBrightnessFn.self)
    }()

    private static let setFn: SetBrightnessFn? = {
        guard let handle, let sym = dlsym(handle, "DisplayServicesSetBrightness") else { return nil }
        return unsafeBitCast(sym, to: SetBrightnessFn.self)
    }()

    static func targetDisplayID() -> CGDirectDisplayID {
        var displayCount: UInt32 = 0
        var activeDisplays = [CGDirectDisplayID](repeating: 0, count: 8)
        if CGGetActiveDisplayList(8, &activeDisplays, &displayCount) == .success {
            for i in 0..<Int(displayCount) {
                if CGDisplayIsBuiltin(activeDisplays[i]) != 0 {
                    return activeDisplays[i]
                }
            }
        }
        return CGMainDisplayID()
    }

    static func currentBrightness() -> Double? {
        guard let getFn else { return nil }
        var val: Float = 0
        let status = getFn(targetDisplayID(), &val)
        guard status == 0 else { return nil }
        return Double(min(max(val, 0), 1))
    }

    @discardableResult
    static func setBrightness(_ level: Double) -> Double? {
        guard let setFn else { return nil }
        let clamped = Float(min(max(level, 0.0), 1.0))
        let status = setFn(targetDisplayID(), clamped)
        guard status == 0 else { return nil }
        return Double(clamped)
    }
}

/// Intercepts macOS volume & brightness hardware keys via CGEventTap (when Accessibility is granted)
/// so the redundant native macOS HUD never appears while NotchBuddy's slim drop-down HUD is active.
private enum MediaKeyCode: Int {
    case soundUp = 0       // NX_KEYTYPE_SOUND_UP
    case soundDown = 1     // NX_KEYTYPE_SOUND_DOWN
    case brightnessUp = 2  // NX_KEYTYPE_BRIGHTNESS_UP
    case brightnessDown = 3 // NX_KEYTYPE_BRIGHTNESS_DOWN
    case mute = 7          // NX_KEYTYPE_MUTE
}

@MainActor
@Observable
final class SystemHUDMonitor {
    var activeHUD: SystemHUDKind?
    var isInterceptingNativeHUD: Bool = false
    var hasAccessibilityPermission: Bool = false
    var accessibilityStatus: String = ""
    var runningAppPath: String { Bundle.main.bundleURL.path }
    var onHUDShown: (() -> Void)?
    var onVolumeChanged: (() -> Void)?
    var onAccessibilityRechecked: (() -> Void)?

    private var timer: Timer?
    private var axCheckTimer: Timer?
    private var dismissWork: DispatchWorkItem?
    private var lastVolume: Double?
    private var lastMuted: Bool?
    private var lastBrightness: Double?

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?

    private static weak var shared: SystemHUDMonitor?

    var enabled: Bool = true {
        didSet {
            if enabled {
                tryStartMediaKeyTap()
            } else {
                stopMediaKeyTap()
                activeHUD = nil
            }
        }
    }

    init() {
        Self.shared = self
        hasAccessibilityPermission = AXIsProcessTrusted()
        lastVolume = CoreAudioHelper.outputVolume().map { $0 / 100.0 }
        lastMuted = CoreAudioHelper.isOutputMuted()
        lastBrightness = BrightnessController.currentBrightness()

        tryStartMediaKeyTap()

        // Fallback poll (also catches Touch Bar / Control Center / AirPods stem volume changes)
        timer = Timer.scheduledTimer(withTimeInterval: 0.14, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        if let timer { RunLoop.main.add(timer, forMode: .common) }

        // Automatically attach event tap as soon as user grants Accessibility permission
        axCheckTimer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                self.recheckAccessibility()
            }
        }
        if let axCheckTimer { RunLoop.main.add(axCheckTimer, forMode: .common) }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        axCheckTimer?.invalidate()
        axCheckTimer = nil
        dismissWork?.cancel()
        stopMediaKeyTap()
    }

    func requestAccessibilityForHUDSuppression() {
        recheckAccessibility()
        if !hasAccessibilityPermission {
            let key = "AXTrustedCheckOptionPrompt" as CFString
            let opts = [key: kCFBooleanTrue!] as CFDictionary
            _ = AXIsProcessTrustedWithOptions(opts)
        }
        if let url = URL(string: "x-apple.systempreferences:com.apple.preference.security?Privacy_Accessibility") {
            NSWorkspace.shared.open(url)
        }
    }

    func revealRunningApp() {
        NSWorkspace.shared.activateFileViewerSelecting([Bundle.main.bundleURL])
    }

    func recheckAccessibility() {
        hasAccessibilityPermission = AXIsProcessTrusted()
        if !hasAccessibilityPermission {
            if eventTap != nil { stopMediaKeyTap() }
            activeHUD = nil
            accessibilityStatus = "This running copy is not authorized. An enabled entry may belong to an older build."
        } else {
            if enabled && eventTap == nil { tryStartMediaKeyTap() }
            accessibilityStatus = enabled && !isInterceptingNativeHUD
                ? "Accessibility is granted to this copy, but media-key monitoring could not start. Restart NotchBuddy and recheck."
                : "Accessibility is granted to this running copy."
        }
        // Diagnostics must read the GUI app's authorization, not its terminal parent's identity.
        if !CommandLine.arguments.dropFirst().contains(where: { $0.hasPrefix("--") }) {
            let report: [String: Any] = ["pid": Int(getpid()), "path": runningAppPath, "trusted": hasAccessibilityPermission, "mediaKeyTap": isInterceptingNativeHUD]
            let defaults = UserDefaults.standard
            if defaults.dictionary(forKey: "nb.liveAccessibilityStatus") as NSDictionary? != report as NSDictionary {
                defaults.set(report, forKey: "nb.liveAccessibilityStatus")
            }
        }
        onAccessibilityRechecked?()
    }

    private func tryStartMediaKeyTap() {
        guard enabled, eventTap == nil else { return }
        hasAccessibilityPermission = AXIsProcessTrusted()
        guard hasAccessibilityPermission else {
            isInterceptingNativeHUD = false
            return
        }

        // NX_SYSDEFINED = 14
        let mask: CGEventMask = (1 << 14)
        let callback: CGEventTapCallBack = { _, type, cgEvent, _ in
            if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
                Task { @MainActor in
                    if let tap = SystemHUDMonitor.shared?.eventTap {
                        CGEvent.tapEnable(tap: tap, enable: true)
                    }
                }
                return Unmanaged.passUnretained(cgEvent)
            }

            guard let nsEvent = NSEvent(cgEvent: cgEvent),
                  nsEvent.type == .systemDefined,
                  nsEvent.subtype.rawValue == 8 else {
                return Unmanaged.passUnretained(cgEvent)
            }

            let data1 = nsEvent.data1
            let keyCode = Int((data1 & 0xFFFF_0000) >> 16)
            let keyFlags = data1 & 0x0000_FFFF
            let keyState = (keyFlags & 0xFF00) >> 8
            let isKeyDown = (keyState == 0x0A)
            let isKeyUp = (keyState == 0x0B)
            let fineStep = nsEvent.modifierFlags.contains(.option) && nsEvent.modifierFlags.contains(.shift)

            guard let mediaKey = MediaKeyCode(rawValue: keyCode) else {
                return Unmanaged.passUnretained(cgEvent)
            }

            // Swallow BOTH key-down and key-up so macOS never pops its redundant OSD!
            if isKeyDown {
                Task { @MainActor in
                    SystemHUDMonitor.shared?.handleInterceptedKey(mediaKey, fineStep: fineStep)
                }
                return nil
            } else if isKeyUp {
                return nil
            }
            return Unmanaged.passUnretained(cgEvent)
        }

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: callback,
            userInfo: nil
        ) else {
            isInterceptingNativeHUD = false
            return
        }

        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)

        self.eventTap = tap
        self.runLoopSource = source
        self.isInterceptingNativeHUD = true
    }

    private func stopMediaKeyTap() {
        if let tap = eventTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        eventTap = nil
        runLoopSource = nil
        isInterceptingNativeHUD = false
    }

    private func handleInterceptedKey(_ key: MediaKeyCode, fineStep: Bool) {
        let step: Double = fineStep ? (1.0 / 64.0) : (1.0 / 16.0)

        switch key {
        case .soundUp, .soundDown:
            let current = (CoreAudioHelper.outputVolume() ?? ((lastVolume ?? 0.5) * 100.0)) / 100.0
            let delta = (key == .soundUp) ? step : -step
            let next = min(max(current + delta, 0.0), 1.0)
            let muted = next <= 0.001
            CoreAudioHelper.setOutputMuted(muted)
            CoreAudioHelper.setOutputVolume(next * 100.0)
            lastVolume = next
            lastMuted = muted
            onVolumeChanged?()
            show(.volume(level: next, muted: muted))

        case .mute:
            let nextMuted = !CoreAudioHelper.isOutputMuted()
            CoreAudioHelper.setOutputMuted(nextMuted)
            let current = (CoreAudioHelper.outputVolume() ?? ((lastVolume ?? 0.5) * 100.0)) / 100.0
            lastVolume = current
            lastMuted = nextMuted
            onVolumeChanged?()
            show(.volume(level: current, muted: nextMuted))

        case .brightnessUp, .brightnessDown:
            let current = BrightnessController.currentBrightness() ?? (lastBrightness ?? 0.5)
            let delta = (key == .brightnessUp) ? step : -step
            let target = min(max(current + delta, 0.0), 1.0)
            let actual = BrightnessController.setBrightness(target) ?? target
            lastBrightness = actual
            show(.brightness(level: actual))
        }
    }

    private func poll() {
        guard enabled, isInterceptingNativeHUD else { return }

        if let volRaw = CoreAudioHelper.outputVolume() {
            let vol = min(max(volRaw / 100.0, 0), 1)
            let muted = CoreAudioHelper.isOutputMuted()
            if let prevV = lastVolume, let prevM = lastMuted,
               (abs(vol - prevV) > 0.012 || muted != prevM) {
                show(.volume(level: vol, muted: muted))
            }
            lastVolume = vol
            lastMuted = muted
        }

        if let bright = BrightnessController.currentBrightness() {
            if let prevB = lastBrightness, abs(bright - prevB) > 0.012 {
                show(.brightness(level: bright))
            }
            lastBrightness = bright
        }
    }

    func show(_ kind: SystemHUDKind, bypassTapRequirement: Bool = false) {
        guard enabled, (bypassTapRequirement || isInterceptingNativeHUD) else { return }
        activeHUD = kind
        onHUDShown?()
        dismissWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.activeHUD = nil
            }
        }
        dismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.65, execute: work)
    }

    func adjustVolumeByScroll(delta: Double) {
        let current = (CoreAudioHelper.outputVolume() ?? ((lastVolume ?? 0.5) * 100.0)) / 100.0
        let next = min(max(current + delta, 0.0), 1.0)
        let muted = next <= 0.001
        CoreAudioHelper.setOutputMuted(muted)
        CoreAudioHelper.setOutputVolume(next * 100.0)
        lastVolume = next
        lastMuted = muted
        onVolumeChanged?()
        show(.volume(level: next, muted: muted), bypassTapRequirement: true)
    }

    func adjustBrightnessByScroll(delta: Double) {
        let current = BrightnessController.currentBrightness() ?? (lastBrightness ?? 0.5)
        let target = min(max(current + delta, 0.0), 1.0)
        let actual = BrightnessController.setBrightness(target) ?? target
        lastBrightness = actual
        show(.brightness(level: actual), bypassTapRequirement: true)
    }
}

// MARK: - Lightweight System Telemetry (RAM / CPU / Power)

struct TelemetrySnapshot: Sendable {
    var ramFraction: Double = 0
    var cpuFraction: Double = 0
    var watts: Double = 0
}

@MainActor
@Observable
final class SystemTelemetryMonitor {
    var stats = TelemetrySnapshot()
    private var prevCPUTicks: [UInt32] = []
    private var timer: Timer?

    init() {
        _ = sampleCPU()
        refresh()
        timer = Timer.scheduledTimer(withTimeInterval: 2.5, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.refresh() }
        }
        if let timer { RunLoop.main.add(timer, forMode: .common) }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func refresh() {
        stats = TelemetrySnapshot(
            ramFraction: sampleRAM(),
            cpuFraction: sampleCPU(),
            watts: samplePowerWatts()
        )
    }

    private func sampleRAM() -> Double {
        let total = ProcessInfo.processInfo.physicalMemory
        guard total > 0 else { return 0 }
        var pageSize: vm_size_t = 0
        host_page_size(mach_host_self(), &pageSize)
        var vm = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &vm) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return 0 }
        let internalP = UInt64(vm.internal_page_count)
        let purgeP = UInt64(vm.purgeable_count)
        let appP = internalP > purgeP ? (internalP - purgeP) : 0
        let used = (appP + UInt64(vm.wire_count) + UInt64(vm.compressor_page_count)) * UInt64(pageSize)
        return min(max(Double(used) / Double(total), 0), 1)
    }

    private func sampleCPU() -> Double {
        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numInfo: mach_msg_type_number_t = 0
        guard host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &numCPUs, &cpuInfo, &numInfo) == KERN_SUCCESS,
              let info = cpuInfo else { return 0 }
        defer {
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), vm_size_t(numInfo) * vm_size_t(MemoryLayout<integer_t>.stride))
        }
        let count = Int(numInfo)
        let ticks = (0..<count).map { UInt32(bitPattern: info[$0]) }
        defer { prevCPUTicks = ticks }
        guard prevCPUTicks.count == ticks.count else { return 0 }

        var active: UInt64 = 0
        var idle: UInt64 = 0
        let stride = Int(CPU_STATE_MAX)
        for i in 0..<Int(numCPUs) {
            let b = i * stride
            guard b + Int(CPU_STATE_NICE) < count else { break }
            active += UInt64(ticks[b + Int(CPU_STATE_USER)] &- prevCPUTicks[b + Int(CPU_STATE_USER)])
            active += UInt64(ticks[b + Int(CPU_STATE_SYSTEM)] &- prevCPUTicks[b + Int(CPU_STATE_SYSTEM)])
            active += UInt64(ticks[b + Int(CPU_STATE_NICE)] &- prevCPUTicks[b + Int(CPU_STATE_NICE)])
            idle += UInt64(ticks[b + Int(CPU_STATE_IDLE)] &- prevCPUTicks[b + Int(CPU_STATE_IDLE)])
        }
        let total = Double(active + idle)
        return total > 0 ? min(max(Double(active) / total, 0), 1) : 0
    }

    private func samplePowerWatts() -> Double {
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard svc != 0 else { return 0 }
        defer { IOObjectRelease(svc) }
        var propsRef: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(svc, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let props = propsRef?.takeRetainedValue() as? [String: Any],
              let telemetry = props["PowerTelemetryData"] as? [String: Any],
              let loadMW = (telemetry["SystemLoad"] as? NSNumber)?.doubleValue else {
            return 0
        }
        return max(0, loadMW / 1000.0)
    }
}

// MARK: - Global Carbon Hotkeys (Option+Space to toggle, Option+Shift+V for Clipboard)

@MainActor
final class GlobalHotKeyManager {
    private var toggleRef: EventHotKeyRef?
    private var clipboardRef: EventHotKeyRef?
    private var selectionRef: EventHotKeyRef?
    private var paletteRef: EventHotKeyRef?
    private var handlerRef: EventHandlerRef?

    var onToggleNotch: (() -> Void)?
    var onOpenClipboard: (() -> Void)?
    var onSelectionQuickAction: (() -> Void)?
    var onOpenPalette: (() -> Void)?

    private static weak var shared: GlobalHotKeyManager?

    func register() {
        Self.shared = self
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard), eventKind: UInt32(kEventHotKeyPressed))
        let callback: EventHandlerUPP = { _, event, _ in
            var hotKeyID = EventHotKeyID()
            GetEventParameter(
                event,
                EventParamName(kEventParamDirectObject),
                EventParamType(typeEventHotKeyID),
                nil,
                MemoryLayout<EventHotKeyID>.size,
                nil,
                &hotKeyID
            )
            let id = hotKeyID.id
            Task { @MainActor in
                if id == 1 {
                    GlobalHotKeyManager.shared?.onToggleNotch?()
                } else if id == 2 {
                    GlobalHotKeyManager.shared?.onOpenClipboard?()
                } else if id == 3 {
                    GlobalHotKeyManager.shared?.onSelectionQuickAction?()
                } else if id == 4 {
                    GlobalHotKeyManager.shared?.onOpenPalette?()
                }
            }
            return noErr
        }

        InstallEventHandler(GetApplicationEventTarget(), callback, 1, &eventType, nil, &handlerRef)

        // Option + Space (keyCode 49) -> Toggle NotchBuddy
        let id1 = EventHotKeyID(signature: 0x4E424459, id: 1) // 'NBDY'
        RegisterEventHotKey(UInt32(kVK_Space), UInt32(optionKey), id1, GetApplicationEventTarget(), 0, &toggleRef)

        // Option + Shift + V (keyCode 9) -> Open Clipboard History
        let id2 = EventHotKeyID(signature: 0x4E424459, id: 2)
        RegisterEventHotKey(UInt32(kVK_ANSI_V), UInt32(optionKey | shiftKey), id2, GetApplicationEventTarget(), 0, &clipboardRef)

        // Option + Shift + B (keyCode 11) -> Selection Quick Actions with Buddy
        let id3 = EventHotKeyID(signature: 0x4E424459, id: 3)
        RegisterEventHotKey(UInt32(kVK_ANSI_B), UInt32(optionKey | shiftKey), id3, GetApplicationEventTarget(), 0, &selectionRef)

        // Option + Shift + P (keyCode 35) -> Command Palette
        let id4 = EventHotKeyID(signature: 0x4E424459, id: 4)
        RegisterEventHotKey(UInt32(kVK_ANSI_P), UInt32(optionKey | shiftKey), id4, GetApplicationEventTarget(), 0, &paletteRef)
    }

    func unregister() {
        if let toggleRef { UnregisterEventHotKey(toggleRef) }
        if let clipboardRef { UnregisterEventHotKey(clipboardRef) }
        if let selectionRef { UnregisterEventHotKey(selectionRef) }
        if let paletteRef { UnregisterEventHotKey(paletteRef) }
        if let handlerRef { RemoveEventHandler(handlerRef) }
        toggleRef = nil
        clipboardRef = nil
        selectionRef = nil
        paletteRef = nil
        handlerRef = nil
    }
}
