import AppKit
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

enum BrightnessReader {
    private typealias GetBrightnessFn = @convention(c) (CGDirectDisplayID, UnsafeMutablePointer<Float>) -> Int32

    private static let fn: GetBrightnessFn? = {
        guard let handle = dlopen("/System/Library/PrivateFrameworks/DisplayServices.framework/DisplayServices", RTLD_LAZY),
              let sym = dlsym(handle, "DisplayServicesGetBrightness") else {
            return nil
        }
        return unsafeBitCast(sym, to: GetBrightnessFn.self)
    }()

    static func currentBrightness() -> Double? {
        guard let fn else { return nil }
        var val: Float = 0
        let status = fn(CGMainDisplayID(), &val)
        guard status == 0 else { return nil }
        return Double(min(max(val, 0), 1))
    }
}

@MainActor
@Observable
final class SystemHUDMonitor {
    var activeHUD: SystemHUDKind?

    private var timer: Timer?
    private var dismissWork: DispatchWorkItem?
    private var lastVolume: Double?
    private var lastMuted: Bool?
    private var lastBrightness: Double?

    var enabled: Bool = true

    init() {
        lastVolume = CoreAudioHelper.outputVolume().map { $0 / 100.0 }
        lastMuted = CoreAudioHelper.isOutputMuted()
        lastBrightness = BrightnessReader.currentBrightness()

        timer = Timer.scheduledTimer(withTimeInterval: 0.14, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.poll() }
        }
        if let timer {
            RunLoop.main.add(timer, forMode: .common)
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
        dismissWork?.cancel()
    }

    private func poll() {
        guard enabled else { return }

        if let volRaw = CoreAudioHelper.outputVolume() {
            let vol = min(max(volRaw / 100.0, 0), 1)
            let muted = CoreAudioHelper.isOutputMuted()
            if let prevV = lastVolume, let prevM = lastMuted,
               (abs(vol - prevV) > 0.015 || muted != prevM) {
                show(.volume(level: vol, muted: muted))
            }
            lastVolume = vol
            lastMuted = muted
        }

        if let bright = BrightnessReader.currentBrightness() {
            if let prevB = lastBrightness, abs(bright - prevB) > 0.015 {
                show(.brightness(level: bright))
            }
            lastBrightness = bright
        }
    }

    func show(_ kind: SystemHUDKind) {
        activeHUD = kind
        dismissWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            Task { @MainActor in
                self?.activeHUD = nil
            }
        }
        dismissWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.85, execute: work)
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
    private var handlerRef: EventHandlerRef?

    var onToggleNotch: (() -> Void)?
    var onOpenClipboard: (() -> Void)?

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
    }

    func unregister() {
        if let toggleRef { UnregisterEventHotKey(toggleRef) }
        if let clipboardRef { UnregisterEventHotKey(clipboardRef) }
        if let handlerRef { RemoveEventHandler(handlerRef) }
        toggleRef = nil
        clipboardRef = nil
        handlerRef = nil
    }
}
