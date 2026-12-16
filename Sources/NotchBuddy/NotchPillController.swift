import AppKit
import CoreAudio
import Foundation
import IOKit.ps
import Observation
import SwiftUI

/// Represents a transient Dynamic Island drop-down pill shown directly below the notch when collapsed.
enum NotchPillKind: Equatable {
    case hardware(title: String, subtitle: String?, icon: String, tintName: String, progress: Double?)
    case download(url: URL, fileName: String, sizeText: String)
    case customNotify(title: String, subtitle: String?, icon: String, tintName: String, actionURL: URL?)

    var isInteractive: Bool {
        switch self {
        case .download: return true
        case .customNotify(_, _, _, _, let url): return url != nil
        case .hardware: return false
        }
    }

    static func resolveTint(_ name: String, fallback: Color) -> Color {
        switch name.lowercased() {
        case "green", "mint", "success": return .green
        case "blue", "sky": return Color(red: 0.24, green: 0.60, blue: 1.0)
        case "orange", "amber", "warn", "warning": return .orange
        case "red", "error", "crimson": return .red
        case "purple", "indigo": return Color(red: 0.70, green: 0.45, blue: 1.0)
        case "cyan", "teal": return .cyan
        case "pink", "magenta": return .pink
        case "yellow", "gold": return .yellow
        case "white", "gray", "neutral": return .white
        default: return fallback
        }
    }
}

/// Manages hardware event pills (Power/MagSafe, Bluetooth/AirPods audio switches, Caps Lock),
/// a live `~/Downloads` tray watcher, and custom `notchbuddy://notify` Dynamic Island notifications.
@MainActor
@Observable
final class NotchPillController {
    var activePill: NotchPillKind?
    var enableHardwarePills: Bool = true
    var enableDownloadsPill: Bool = true {
        didSet {
            if enableDownloadsPill {
                startDownloadsWatcher()
            } else {
                stopDownloadsWatcher()
            }
        }
    }

    var onPillShown: (() -> Void)?
    var onPillVisibilityChanged: (() -> Void)?

    @ObservationIgnored private var dismissTask: Task<Void, Never>?
    @ObservationIgnored private var pollTimer: Timer?
    @ObservationIgnored private var flagsMonitor: Any?
    @ObservationIgnored private var lastPluggedIn: Bool?
    @ObservationIgnored private var lastBatteryPercent: Int?
    @ObservationIgnored private var warnedLowBattery = false
    @ObservationIgnored private var lastOutputDeviceID: AudioDeviceID?
    @ObservationIgnored private var lastCapsLockState: Bool = false

    // ~/Downloads watcher
    @ObservationIgnored private var downloadsFD: Int32 = -1
    @ObservationIgnored private var downloadsSource: DispatchSourceFileSystemObject?
    @ObservationIgnored private var knownDownloadNames: Set<String> = []
    @ObservationIgnored private var pendingCheckTask: Task<Void, Never>?

    init() {
        guard ProcessInfo.processInfo.environment["NOTCHBUDDY_VERIFY"] != "1" else { return }
        let power = Self.readPowerState()
        lastPluggedIn = power.pluggedIn
        lastBatteryPercent = power.percent
        lastOutputDeviceID = CoreAudioHelper.defaultOutputDeviceID()
        lastCapsLockState = NSEvent.modifierFlags.contains(.capsLock)

        startMonitors()
    }

    func stop() {
        dismissTask?.cancel()
        dismissTask = nil
        pendingCheckTask?.cancel()
        pendingCheckTask = nil
        pollTimer?.invalidate()
        pollTimer = nil
        if let flagsMonitor {
            NSEvent.removeMonitor(flagsMonitor)
            self.flagsMonitor = nil
        }
        stopDownloadsWatcher()
    }

    func dismiss() {
        dismissTask?.cancel()
        dismissTask = nil
        if activePill != nil {
            activePill = nil
            onPillVisibilityChanged?()
        }
    }

    func show(_ pill: NotchPillKind, duration: TimeInterval = 3.2) {
        dismissTask?.cancel()
        activePill = pill
        onPillShown?()
        onPillVisibilityChanged?()

        guard duration > 0 else { return }
        dismissTask = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .milliseconds(Int(duration * 1000)))
            guard let self, !Task.isCancelled else { return }
            self.activePill = nil
            self.onPillVisibilityChanged?()
        }
    }

    func showCustomNotification(
        title: String,
        subtitle: String? = nil,
        icon: String = "bell.badge.fill",
        tint: String = "accent",
        duration: TimeInterval = 4.5,
        actionURL: URL? = nil
    ) {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !cleanTitle.isEmpty else { return }
        let cleanSub = subtitle?.trimmingCharacters(in: .whitespacesAndNewlines)
        show(
            .customNotify(
                title: cleanTitle,
                subtitle: (cleanSub?.isEmpty == false) ? cleanSub : nil,
                icon: icon.isEmpty ? "bell.badge.fill" : icon,
                tintName: tint,
                actionURL: actionURL
            ),
            duration: min(max(duration, 1.5), 15.0)
        )
    }

    // MARK: - Monitors (Power, Audio/AirPods Switch, Caps Lock, ~/Downloads)

    private func startMonitors() {
        pollTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.pollHardwareChanges() }
        }
        if let pollTimer { RunLoop.main.add(pollTimer, forMode: .common) }

        flagsMonitor = NSEvent.addGlobalMonitorForEvents(matching: .flagsChanged) { [weak self] event in
            let caps = event.modifierFlags.contains(.capsLock)
            Task { @MainActor in
                self?.handleCapsLockChange(caps)
            }
        }

        if enableDownloadsPill {
            startDownloadsWatcher()
        }
    }

    private func handleCapsLockChange(_ isOn: Bool) {
        guard isOn != lastCapsLockState else { return }
        lastCapsLockState = isOn
        guard enableHardwarePills else { return }
        show(
            .hardware(
                title: isOn ? "Caps Lock On" : "Caps Lock Off",
                subtitle: nil,
                icon: isOn ? "capslock.fill" : "capslock",
                tintName: isOn ? "amber" : "neutral",
                progress: nil
            ),
            duration: 1.4
        )
    }

    private func pollHardwareChanges() {
        guard enableHardwarePills else { return }

        // 1. Power / Charger plug-in & low-battery alert
        let power = Self.readPowerState()
        if let prevPlugged = lastPluggedIn, power.pluggedIn != prevPlugged {
            let watts = Self.readChargeWatts()
            let sub: String? = {
                if power.pluggedIn {
                    if let watts, watts >= 1 {
                        return "\(power.percent)% · \(Int(watts.rounded()))W"
                    }
                    return "\(power.percent)% · Charging"
                }
                return "\(power.percent)% on Battery"
            }()
            show(
                .hardware(
                    title: power.pluggedIn ? "Power Connected" : "On Battery",
                    subtitle: sub,
                    icon: power.pluggedIn ? "bolt.fill" : "battery.75percent",
                    tintName: power.pluggedIn ? "green" : (power.percent <= 20 ? "orange" : "neutral"),
                    progress: Double(power.percent) / 100.0
                ),
                duration: 3.0
            )
            if power.pluggedIn { warnedLowBattery = false }
        } else if !power.pluggedIn && power.percent <= 15 && !warnedLowBattery {
            warnedLowBattery = true
            show(
                .hardware(
                    title: "Low Battery · \(power.percent)%",
                    subtitle: "Connect charger soon",
                    icon: "battery.25percent",
                    tintName: "red",
                    progress: Double(power.percent) / 100.0
                ),
                duration: 4.5
            )
        }
        lastPluggedIn = power.pluggedIn
        lastBatteryPercent = power.percent

        // 2. Audio Output / AirPods / Bluetooth headphones switch
        if let currentOut = CoreAudioHelper.defaultOutputDeviceID(),
           let prevOut = lastOutputDeviceID,
           currentOut != prevOut {
            lastOutputDeviceID = currentOut
            if let device = CoreAudioHelper.listOutputDevices().first(where: { $0.id == currentOut }) {
                let lower = device.name.lowercased()
                let isAirPods = lower.contains("airpods")
                let isHeadphones = isAirPods || lower.contains("beats") || lower.contains("buds") || lower.contains("headphone") || lower.contains("sony") || lower.contains("bose") || lower.contains("ear")
                let icon: String = isAirPods ? "airpodspro" : (isHeadphones ? "headphones" : (lower.contains("macbook") ? "laptopcomputer" : "hifispeaker.fill"))
                let btBattery = isHeadphones ? Self.readBluetoothBattery(matching: device.name) : nil
                let sub = btBattery.map { "Audio Output · \($0)%" } ?? "Audio Output"
                show(
                    .hardware(
                        title: device.name,
                        subtitle: sub,
                        icon: icon,
                        tintName: isHeadphones ? "cyan" : "blue",
                        progress: btBattery.map { Double($0) / 100.0 }
                    ),
                    duration: 3.0
                )
            }
        } else if lastOutputDeviceID == nil {
            lastOutputDeviceID = CoreAudioHelper.defaultOutputDeviceID()
        }
    }

    // MARK: - ~/Downloads Live Watcher

    private func startDownloadsWatcher() {
        guard downloadsSource == nil else { return }
        let downloadsURL = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Downloads")
        snapshotDownloads(at: downloadsURL)

        let fd = open(downloadsURL.path, O_EVTONLY)
        guard fd >= 0 else { return }
        downloadsFD = fd

        let source = DispatchSource.makeFileSystemObjectSource(
            fileDescriptor: fd,
            eventMask: [.write, .rename],
            queue: DispatchQueue.main
        )
        source.setEventHandler { [weak self] in
            Task { @MainActor in
                self?.scheduleDownloadsScan(at: downloadsURL)
            }
        }
        source.setCancelHandler { [fd] in
            close(fd)
        }
        downloadsSource = source
        source.resume()
    }

    private func stopDownloadsWatcher() {
        pendingCheckTask?.cancel()
        pendingCheckTask = nil
        if let source = downloadsSource {
            source.cancel()
            downloadsSource = nil
            downloadsFD = -1
        }
    }

    private func snapshotDownloads(at dir: URL) {
        let entries = (try? FileManager.default.contentsOfDirectory(atPath: dir.path)) ?? []
        knownDownloadNames = Set(entries)
    }

    private func scheduleDownloadsScan(at dir: URL) {
        pendingCheckTask?.cancel()
        pendingCheckTask = Task { @MainActor [weak self] in
            // Let browser rename / flush complete downloads before notifying
            try? await Task.sleep(for: .milliseconds(750))
            guard let self, !Task.isCancelled, self.enableDownloadsPill else { return }
            self.scanForNewDownload(at: dir)
        }
    }

    private func scanForNewDownload(at dir: URL) {
        let fm = FileManager.default
        let entries = (try? fm.contentsOfDirectory(atPath: dir.path)) ?? []
        let currentSet = Set(entries)
        let added = currentSet.subtracting(knownDownloadNames)
        knownDownloadNames = currentSet

        let ignoredExts: Set<String> = ["download", "crdownload", "part", "tmp", "partial", "opdownload"]
        let candidates = added
            .filter { name in
                guard !name.hasPrefix(".") else { return false }
                let ext = (name as NSString).pathExtension.lowercased()
                return !ignoredExts.contains(ext)
            }
            .map { dir.appendingPathComponent($0) }
            .sorted { a, b in
                let da = (try? a.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                let db = (try? b.resourceValues(forKeys: [.contentModificationDateKey]).contentModificationDate) ?? .distantPast
                return da > db
            }

        guard let newest = candidates.first, fm.fileExists(atPath: newest.path) else { return }
        let attrs = try? fm.attributesOfItem(atPath: newest.path)
        let size = (attrs?[.size] as? Int64) ?? 0
        let sizeStr = ByteCountFormatter.string(fromByteCount: size, countStyle: .file)

        show(.download(url: newest, fileName: newest.lastPathComponent, sizeText: sizeStr), duration: 7.0)
    }

    // MARK: - Power & Bluetooth Helpers

    private static func readPowerState() -> (percent: Int, pluggedIn: Bool) {
        guard let blob = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(blob)?.takeRetainedValue() as? [CFTypeRef] else {
            return (100, true)
        }
        for src in list {
            if let desc = IOPSGetPowerSourceDescription(blob, src)?.takeUnretainedValue() as? [String: Any] {
                let pct = desc[kIOPSCurrentCapacityKey] as? Int ?? 100
                let stateStr = desc[kIOPSPowerSourceStateKey] as? String ?? ""
                return (pct, stateStr == kIOPSACPowerValue)
            }
        }
        return (100, true)
    }

    private static func readChargeWatts() -> Double? {
        let svc = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSmartBattery"))
        guard svc != 0 else { return nil }
        defer { IOObjectRelease(svc) }
        var propsRef: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(svc, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let props = propsRef?.takeRetainedValue() as? [String: Any] else { return nil }
        if let adapter = props["AdapterDetails"] as? [String: Any],
           let watts = (adapter["Watts"] as? NSNumber)?.doubleValue, watts > 0 {
            return watts
        }
        if let telemetry = props["PowerTelemetryData"] as? [String: Any],
           let powerInMW = (telemetry["SystemPowerIn"] as? NSNumber)?.doubleValue, powerInMW > 0 {
            return powerInMW / 1000.0
        }
        return nil
    }

    private static func readBluetoothBattery(matching deviceName: String) -> Int? {
        let target = deviceName.lowercased()
        let matching = IOServiceMatching("AppleDeviceManagementHIDEventService")
        var iter: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iter) == KERN_SUCCESS else { return nil }
        defer { IOObjectRelease(iter) }
        while true {
            let service = IOIteratorNext(iter)
            guard service != 0 else { break }
            defer { IOObjectRelease(service) }
            var propsRef: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let props = propsRef?.takeRetainedValue() as? [String: Any],
                  let product = (props["Product"] as? String)?.lowercased(),
                  let pct = props["BatteryPercent"] as? Int else { continue }
            if target.contains(product) || product.contains(target) {
                return min(max(pct, 0), 100)
            }
        }
        return nil
    }
}
