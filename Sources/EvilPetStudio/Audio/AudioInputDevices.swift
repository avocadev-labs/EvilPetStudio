import CoreAudio
import Foundation

/// A Core Audio device with at least one input channel.
struct AudioInputDevice: Identifiable, Hashable {
    let id: AudioDeviceID
    /// Persistent across reboots and replugs; what the selection is saved as.
    let uid: String
    let name: String
    let inputChannels: Int

    /// Stereo pairs offered for metering: "1-2", "3-4"…, plus a lone last channel on odd counts.
    var channelPairs: [Int] { Array(stride(from: 0, to: inputChannels, by: 2)) }

    static func pairLabel(_ first: Int, channels: Int) -> String {
        first + 1 < channels ? "\(first + 1)-\(first + 2)" : "\(first + 1)"
    }
}

/// Reads the HAL device list. All calls are cheap property reads made on the main thread.
enum AudioInputDevices {
    static func all() -> [AudioInputDevice] {
        deviceIDs().compactMap(device).sorted { $0.name.localizedStandardCompare($1.name) == .orderedAscending }
    }

    static func defaultInputUID() -> String? {
        var id = AudioDeviceID(0)
        var address = globalAddress(kAudioHardwarePropertyDefaultInputDevice)
        var size = UInt32(MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &address, 0, nil, &size, &id) == noErr, id != 0 else { return nil }
        return string(id, kAudioDevicePropertyDeviceUID)
    }

    /// Calls `onChange` on the main queue when devices appear or disappear, or the default input changes.
    /// - Returns: a token; pass it to `stopObserving`.
    static func observe(_ onChange: @escaping () -> Void) -> AudioObjectPropertyListenerBlock {
        let block: AudioObjectPropertyListenerBlock = { _, _ in onChange() }
        for selector in [kAudioHardwarePropertyDevices, kAudioHardwarePropertyDefaultInputDevice] {
            var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                                     mElement: kAudioObjectPropertyElementMain)
            AudioObjectAddPropertyListenerBlock(AudioObjectID(kAudioObjectSystemObject), &address, .main, block)
        }
        return block
    }

    private static func deviceIDs() -> [AudioDeviceID] {
        var address = globalAddress(kAudioHardwarePropertyDevices)
        var size: UInt32 = 0
        let system = AudioObjectID(kAudioObjectSystemObject)
        guard AudioObjectGetPropertyDataSize(system, &address, 0, nil, &size) == noErr, size > 0 else { return [] }
        var ids = [AudioDeviceID](repeating: 0, count: Int(size) / MemoryLayout<AudioDeviceID>.size)
        guard AudioObjectGetPropertyData(system, &address, 0, nil, &size, &ids) == noErr else { return [] }
        return ids
    }

    private static func device(_ id: AudioDeviceID) -> AudioInputDevice? {
        let channels = inputChannelCount(id)
        guard channels > 0, let uid = string(id, kAudioDevicePropertyDeviceUID) else { return nil }
        return AudioInputDevice(id: id, uid: uid, name: string(id, kAudioObjectPropertyName) ?? uid, inputChannels: channels)
    }

    private static func inputChannelCount(_ id: AudioDeviceID) -> Int {
        var address = AudioObjectPropertyAddress(mSelector: kAudioDevicePropertyStreamConfiguration,
                                                 mScope: kAudioObjectPropertyScopeInput, mElement: kAudioObjectPropertyElementMain)
        var size: UInt32 = 0
        guard AudioObjectGetPropertyDataSize(id, &address, 0, nil, &size) == noErr, size > 0 else { return 0 }
        let raw = UnsafeMutableRawPointer.allocate(byteCount: Int(size), alignment: MemoryLayout<AudioBufferList>.alignment)
        defer { raw.deallocate() }
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, raw) == noErr else { return 0 }
        let buffers = UnsafeMutableAudioBufferListPointer(raw.assumingMemoryBound(to: AudioBufferList.self))
        return buffers.reduce(0) { $0 + Int($1.mNumberChannels) }
    }

    private static func string(_ id: AudioObjectID, _ selector: AudioObjectPropertySelector) -> String? {
        var address = globalAddress(selector)
        var size = UInt32(MemoryLayout<Unmanaged<CFString>?>.size)
        let value = UnsafeMutablePointer<Unmanaged<CFString>?>.allocate(capacity: 1)
        defer { value.deallocate() }
        value.initialize(to: nil)
        guard AudioObjectGetPropertyData(id, &address, 0, nil, &size, value) == noErr, let string = value.pointee else { return nil }
        return string.takeRetainedValue() as String
    }

    private static func globalAddress(_ selector: AudioObjectPropertySelector) -> AudioObjectPropertyAddress {
        AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal, mElement: kAudioObjectPropertyElementMain)
    }
}
