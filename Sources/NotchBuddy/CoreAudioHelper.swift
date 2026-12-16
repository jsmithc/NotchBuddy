import AudioToolbox
import CoreAudio
import Foundation

struct AudioOutputDevice: Identifiable, Equatable, Sendable {
    let id: AudioDeviceID
    let name: String
    let isDefault: Bool
}

struct AudioInputDevice: Identifiable, Equatable, Sendable {
    let id: AudioDeviceID
    let name: String
    let isDefault: Bool
}

enum CoreAudioHelper {
    /// Active output processes include browsers and apps without a Now Playing integration.
    static func activeOutputProcesses() -> [(pid_t, String)] {
        guard #available(macOS 14.2, *) else { return [] }
        var address = AudioObjectPropertyAddress(mSelector: kAudioHardwarePropertyProcessObjectList, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr else { return [] }
        var objects = [AudioObjectID](repeating: 0, count: Int(size) / MemoryLayout<AudioObjectID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &objects) == noErr else { return [] }
        return objects.compactMap { object in
            var running: UInt32 = 0
            var valueSize = UInt32(MemoryLayout<UInt32>.size)
            var runningAddress = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyIsRunningOutput, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            guard AudioObjectGetPropertyData(object, &runningAddress, 0, nil, &valueSize, &running) == noErr, running != 0 else { return nil }
            var pid: pid_t = 0
            var pidAddress = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyPID, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            valueSize = UInt32(MemoryLayout<pid_t>.size)
            guard AudioObjectGetPropertyData(object, &pidAddress, 0, nil, &valueSize, &pid) == noErr, pid != getpid() else { return nil }
            var bundle: CFString? = nil
            var bundleAddress = AudioObjectPropertyAddress(mSelector: kAudioProcessPropertyBundleID, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
            valueSize = UInt32(MemoryLayout<CFString?>.size)
            withUnsafeMutablePointer(to: &bundle) { pointer in
                _ = AudioObjectGetPropertyData(object, &bundleAddress, 0, nil, &valueSize, UnsafeMutableRawPointer(pointer))
            }
            return (pid, bundle as String? ?? "")
        }
    }

    static func defaultOutputDeviceID() -> AudioDeviceID? {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &deviceID
        )
        return status == noErr && deviceID != 0 ? deviceID : nil
    }

    static func defaultInputDeviceID() -> AudioDeviceID? {
        var deviceID = AudioDeviceID(0)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = AudioObjectGetPropertyData(
            AudioObjectID(kAudioObjectSystemObject),
            &address,
            0,
            nil,
            &size,
            &deviceID
        )
        return status == noErr && deviceID != 0 ? deviceID : nil
    }

    static func outputVolume() -> Double? {
        guard let deviceID = defaultOutputDeviceID() else { return nil }

        // Primary: VirtualMainVolume (works cleanly across MacBook Speakers, AirPods, USB DACs)
        var virtualAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &virtualAddr) {
            var vol: Float32 = 0
            var size = UInt32(MemoryLayout<Float32>.size)
            if AudioObjectGetPropertyData(deviceID, &virtualAddr, 0, nil, &size, &vol) == noErr {
                return Double(min(max(vol, 0), 1)) * 100.0
            }
        }

        // Fallback: per-channel VolumeScalar
        for element: UInt32 in [kAudioObjectPropertyElementMain, 1, 2] {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: element
            )
            if AudioObjectHasProperty(deviceID, &address) {
                var vol: Float32 = 0
                var size = UInt32(MemoryLayout<Float32>.size)
                if AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &vol) == noErr {
                    return Double(min(max(vol, 0), 1)) * 100.0
                }
            }
        }
        return nil
    }

    static func setOutputVolume(_ percent: Double) {
        guard let deviceID = defaultOutputDeviceID() else { return }
        var scalar = Float32(min(max(percent / 100.0, 0.0), 1.0))
        let size = UInt32(MemoryLayout<Float32>.size)

        var virtualAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwareServiceDeviceProperty_VirtualMainVolume,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var isSettable = DarwinBoolean(false)
        if AudioObjectHasProperty(deviceID, &virtualAddr),
           AudioObjectIsPropertySettable(deviceID, &virtualAddr, &isSettable) == noErr,
           isSettable.boolValue,
           AudioObjectSetPropertyData(deviceID, &virtualAddr, 0, nil, size, &scalar) == noErr {
            return
        }

        var setAny = false
        for element: UInt32 in [kAudioObjectPropertyElementMain, 1, 2] {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: element
            )
            var settable = DarwinBoolean(false)
            if AudioObjectHasProperty(deviceID, &address),
               AudioObjectIsPropertySettable(deviceID, &address, &settable) == noErr,
               settable.boolValue {
                if AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &scalar) == noErr {
                    setAny = true
                }
            }
        }
        if !setAny {
            let clamped = Int(min(max(percent.rounded(), 0), 100))
            DispatchQueue.global(qos: .userInitiated).async {
                var err: NSDictionary?
                NSAppleScript(source: "set volume output volume \(clamped)")?.executeAndReturnError(&err)
            }
        }
    }

    static func isOutputMuted() -> Bool {
        guard let deviceID = defaultOutputDeviceID() else { return false }
        for element: UInt32 in [kAudioObjectPropertyElementMain, 1] {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: element
            )
            if AudioObjectHasProperty(deviceID, &address) {
                var muted: UInt32 = 0
                var size = UInt32(MemoryLayout<UInt32>.size)
                if AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &muted) == noErr {
                    return muted != 0
                }
            }
        }
        return false
    }

    static func setOutputMuted(_ muted: Bool) {
        guard let deviceID = defaultOutputDeviceID() else { return }
        var val: UInt32 = muted ? 1 : 0
        let size = UInt32(MemoryLayout<UInt32>.size)
        var setAny = false
        for element: UInt32 in [kAudioObjectPropertyElementMain, 1, 2] {
            var address = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeOutput,
                mElement: element
            )
            var isSettable = DarwinBoolean(false)
            if AudioObjectHasProperty(deviceID, &address),
               AudioObjectIsPropertySettable(deviceID, &address, &isSettable) == noErr,
               isSettable.boolValue {
                if AudioObjectSetPropertyData(deviceID, &address, 0, nil, size, &val) == noErr {
                    setAny = true
                }
            }
        }
        if !setAny {
            let flag = muted ? "true" : "false"
            DispatchQueue.global(qos: .userInitiated).async {
                var err: NSDictionary?
                NSAppleScript(source: "set volume output muted \(flag)")?.executeAndReturnError(&err)
            }
        }
    }

    static func isInputMuted() -> Bool {
        guard let deviceID = defaultInputDeviceID() else { return false }
        for element: UInt32 in [kAudioObjectPropertyElementMain, 1] {
            var muteAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeInput,
                mElement: element
            )
            if AudioObjectHasProperty(deviceID, &muteAddr) {
                var muted: UInt32 = 0
                var size = UInt32(MemoryLayout<UInt32>.size)
                if AudioObjectGetPropertyData(deviceID, &muteAddr, 0, nil, &size, &muted) == noErr {
                    return muted != 0
                }
            }
        }
        for element: UInt32 in [kAudioObjectPropertyElementMain, 1] {
            var volAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyVolumeScalar,
                mScope: kAudioDevicePropertyScopeInput,
                mElement: element
            )
            if AudioObjectHasProperty(deviceID, &volAddr) {
                var vol: Float32 = 1
                var size = UInt32(MemoryLayout<Float32>.size)
                if AudioObjectGetPropertyData(deviceID, &volAddr, 0, nil, &size, &vol) == noErr {
                    return vol <= 0.005
                }
            }
        }
        return false
    }

    static func setInputMuted(_ muted: Bool) {
        guard let deviceID = defaultInputDeviceID() else { return }
        var val: UInt32 = muted ? 1 : 0
        let u32Size = UInt32(MemoryLayout<UInt32>.size)
        var didSet = false
        for element: UInt32 in [kAudioObjectPropertyElementMain, 1] {
            var muteAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyMute,
                mScope: kAudioDevicePropertyScopeInput,
                mElement: element
            )
            var settable = DarwinBoolean(false)
            if AudioObjectHasProperty(deviceID, &muteAddr),
               AudioObjectIsPropertySettable(deviceID, &muteAddr, &settable) == noErr,
               settable.boolValue {
                if AudioObjectSetPropertyData(deviceID, &muteAddr, 0, nil, u32Size, &val) == noErr {
                    didSet = true
                }
            }
        }
        if !didSet {
            let level = muted ? 0 : 75
            DispatchQueue.global(qos: .userInitiated).async {
                var err: NSDictionary?
                NSAppleScript(source: "set volume input volume \(level)")?.executeAndReturnError(&err)
            }
        }
    }

    static func listOutputDevices() -> [AudioOutputDevice] {
        let currentDefault = defaultOutputDeviceID() ?? 0
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize) == noErr,
              dataSize > 0 else { return [] }

        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var ids = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize, &ids) == noErr else {
            return []
        }

        var result: [AudioOutputDevice] = []
        for id in ids {
            guard hasOutputStreams(id), let name = deviceName(id), !name.isEmpty else { continue }
            result.append(AudioOutputDevice(id: id, name: name, isDefault: id == currentDefault))
        }
        return result
    }

    static func setDefaultOutputDevice(_ id: AudioDeviceID) {
        var target = id
        let size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, size, &target)
    }

    static func listInputDevices() -> [AudioInputDevice] {
        let currentDefault = defaultInputDeviceID() ?? 0
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var dataSize: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize) == noErr,
              dataSize > 0 else { return [] }

        let count = Int(dataSize) / MemoryLayout<AudioDeviceID>.size
        var ids = [AudioDeviceID](repeating: 0, count: count)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &dataSize, &ids) == noErr else {
            return []
        }

        var result: [AudioInputDevice] = []
        for id in ids {
            guard hasInputStreams(id), let name = deviceName(id), !name.isEmpty else { continue }
            result.append(AudioInputDevice(id: id, name: name, isDefault: id == currentDefault))
        }
        return result
    }

    static func setDefaultInputDevice(_ id: AudioDeviceID) {
        var target = id
        let size = UInt32(MemoryLayout<AudioDeviceID>.size)
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultInputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        AudioObjectSetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, size, &target)
    }

    private static func hasInputStreams(_ deviceID: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioDevicePropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &size) == noErr && size > 0
    }

    private static func hasOutputStreams(_ deviceID: AudioDeviceID) -> Bool {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioDevicePropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        var size: UInt32 = 0
        return AudioObjectGetPropertyDataSize(deviceID, &address, 0, nil, &size) == noErr && size > 0
    }

    private static func deviceName(_ deviceID: AudioDeviceID) -> String? {
        var address = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var cfName: Unmanaged<CFString>?
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        guard AudioObjectGetPropertyData(deviceID, &address, 0, nil, &size, &cfName) == noErr,
              let name = cfName?.takeUnretainedValue() as String? else {
            return nil
        }
        return name
    }
}
