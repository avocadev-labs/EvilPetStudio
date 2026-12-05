import AudioToolbox
import CoreAudio
import EvilPetCore
import Foundation

/// Everything the input callback touches, in one raw allocation: no Swift objects, no ARC, no locks.
private struct CaptureState {
    var unit: AudioUnit?
    var bufferList: UnsafeMutableAudioBufferListPointer
    var left: UnsafeMutablePointer<Float>
    var right: UnsafeMutablePointer<Float>
    var channels: Int
    var maxFrames: UInt32
    var ring: Unmanaged<LevelBlockRing>
}

/// Core Audio input callback (real-time thread): pull the samples, measure, push one `LevelBlock`.
private let inputCallback: AURenderCallback = { refCon, flags, timeStamp, bus, frames, _ in
    let state = refCon.assumingMemoryBound(to: CaptureState.self)
    guard let unit = state.pointee.unit, frames <= state.pointee.maxFrames else { return noErr }
    let bytes = frames * UInt32(MemoryLayout<Float>.size)
    let buffers = state.pointee.bufferList
    buffers[0] = AudioBuffer(mNumberChannels: 1, mDataByteSize: bytes, mData: state.pointee.left)
    if state.pointee.channels == 2 {
        buffers[1] = AudioBuffer(mNumberChannels: 1, mDataByteSize: bytes, mData: state.pointee.right)
    }
    let status = AudioUnitRender(unit, flags, timeStamp, bus, frames, buffers.unsafeMutablePointer)
    guard status == noErr else { return status }
    let block = LevelAnalyzer.analyze(left: state.pointee.left,
                                      right: state.pointee.channels == 2 ? UnsafePointer(state.pointee.right) : nil,
                                      frames: Int(frames))
    _ = state.pointee.ring._withUnsafeGuaranteedRef { $0.push(block) }
    return noErr
}

struct AudioCaptureError: Error, CustomStringConvertible {
    let step: String
    let status: OSStatus
    var description: String { "\(step) failed (\(status))" }
}

/// Live capture of one stereo pair (or one mono channel) from a Core Audio input device through the
/// HAL output unit with output disabled. Measurements arrive in `ring`; nothing is recorded.
/// `onInvalidated` fires on the main queue when the device dies or changes sample rate.
final class AudioInputCapture {
    let deviceID: AudioDeviceID
    let firstChannel: Int
    let ring = LevelBlockRing()
    private(set) var sampleRate: Double = 0
    private let state: UnsafeMutablePointer<CaptureState>
    private var listener: AudioObjectPropertyListenerBlock?
    private var running = false

    /// - Parameter deviceID: the input device.
    /// - Parameter firstChannel: zero-based device channel for L; R = the next one when it exists.
    /// - Parameter onInvalidated: called (main queue) when the capture must be restarted or dropped.
    init(deviceID: AudioDeviceID, firstChannel: Int, onInvalidated: @escaping () -> Void) throws {
        self.deviceID = deviceID
        self.firstChannel = firstChannel
        let maxFrames: UInt32 = 8192
        state = .allocate(capacity: 1)
        state.initialize(to: CaptureState(unit: nil, bufferList: AudioBufferList.allocate(maximumBuffers: 2),
                                          left: .allocate(capacity: Int(maxFrames)), right: .allocate(capacity: Int(maxFrames)),
                                          channels: 1, maxFrames: maxFrames, ring: .passRetained(ring)))
        do {
            try configure()
            observeDevice(onInvalidated)
        } catch {
            stop()
            throw error
        }
    }

    deinit {
        stop()
        state.pointee.bufferList.unsafeMutablePointer.deallocate()
        state.pointee.left.deallocate()
        state.pointee.right.deallocate()
        state.pointee.ring.release()
        state.deinitialize(count: 1)
        state.deallocate()
    }

    /// Stops the unit; once `AudioOutputUnitStop` returns no callback is running, so the buffers stay valid until deinit.
    func stop() {
        if let listener { forEachDeviceProperty { AudioObjectRemovePropertyListenerBlock(deviceID, &$0, .main, listener) } }
        listener = nil
        guard let unit = state.pointee.unit else { return }
        if running { AudioOutputUnitStop(unit) }
        AudioUnitUninitialize(unit)
        AudioComponentInstanceDispose(unit)
        state.pointee.unit = nil
        running = false
    }

    private func configure() throws {
        var description = AudioComponentDescription(componentType: kAudioUnitType_Output, componentSubType: kAudioUnitSubType_HALOutput,
                                                    componentManufacturer: kAudioUnitManufacturer_Apple, componentFlags: 0, componentFlagsMask: 0)
        guard let component = AudioComponentFindNext(nil, &description) else { throw AudioCaptureError(step: "Find HAL unit", status: -1) }
        var unit: AudioUnit?
        try check("Open HAL unit", AudioComponentInstanceNew(component, &unit))
        guard let unit else { throw AudioCaptureError(step: "Open HAL unit", status: -1) }
        state.pointee.unit = unit

        var on: UInt32 = 1, off: UInt32 = 0
        try set(unit, kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Input, 1, &on, "Enable input")
        try set(unit, kAudioOutputUnitProperty_EnableIO, kAudioUnitScope_Output, 0, &off, "Disable output")
        var device = deviceID
        try set(unit, kAudioOutputUnitProperty_CurrentDevice, kAudioUnitScope_Global, 0, &device, "Select device")

        var hardware = AudioStreamBasicDescription()
        var size = UInt32(MemoryLayout<AudioStreamBasicDescription>.size)
        try check("Read device format", AudioUnitGetProperty(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Input, 1, &hardware, &size))
        let deviceChannels = Int(hardware.mChannelsPerFrame)
        guard firstChannel < deviceChannels else { throw AudioCaptureError(step: "Channel \(firstChannel + 1)", status: -1) }
        let channels = min(2, deviceChannels - firstChannel)
        state.pointee.channels = channels
        sampleRate = hardware.mSampleRate

        var client = AudioStreamBasicDescription(
            mSampleRate: hardware.mSampleRate, mFormatID: kAudioFormatLinearPCM,
            mFormatFlags: kAudioFormatFlagIsFloat | kAudioFormatFlagIsPacked | kAudioFormatFlagIsNonInterleaved | kAudioFormatFlagsNativeEndian,
            mBytesPerPacket: 4, mFramesPerPacket: 1, mBytesPerFrame: 4, mChannelsPerFrame: UInt32(channels), mBitsPerChannel: 32, mReserved: 0)
        try set(unit, kAudioUnitProperty_StreamFormat, kAudioUnitScope_Output, 1, &client, "Set client format")
        // Client channel i ← device channel firstChannel + i (picks the pair on multi-input interfaces).
        var map = (0..<channels).map { Int32(firstChannel + $0) }
        try check("Map channels", AudioUnitSetProperty(unit, kAudioOutputUnitProperty_ChannelMap, kAudioUnitScope_Output, 1,
                                                       &map, UInt32(map.count * MemoryLayout<Int32>.size)))
        var maxFrames = state.pointee.maxFrames
        try set(unit, kAudioUnitProperty_MaximumFramesPerSlice, kAudioUnitScope_Global, 0, &maxFrames, "Set max frames")

        var callback = AURenderCallbackStruct(inputProc: inputCallback, inputProcRefCon: UnsafeMutableRawPointer(state))
        try set(unit, kAudioOutputUnitProperty_SetInputCallback, kAudioUnitScope_Global, 0, &callback, "Install callback")
        try check("Initialize", AudioUnitInitialize(unit))
        try check("Start", AudioOutputUnitStart(unit))
        running = true
    }

    /// Device unplugged or its sample rate changed: the owner restarts or drops the capture.
    private func observeDevice(_ onInvalidated: @escaping () -> Void) {
        let block: AudioObjectPropertyListenerBlock = { _, _ in onInvalidated() }
        forEachDeviceProperty { AudioObjectAddPropertyListenerBlock(deviceID, &$0, .main, block) }
        listener = block
    }

    private func forEachDeviceProperty(_ body: (inout AudioObjectPropertyAddress) -> OSStatus) {
        for selector in [kAudioDevicePropertyDeviceIsAlive, kAudioDevicePropertyNominalSampleRate] {
            var address = AudioObjectPropertyAddress(mSelector: selector, mScope: kAudioObjectPropertyScopeGlobal,
                                                     mElement: kAudioObjectPropertyElementMain)
            _ = body(&address)
        }
    }

    private func set<T: BitwiseCopyable>(_ unit: AudioUnit, _ property: AudioUnitPropertyID, _ scope: AudioUnitScope, _ element: AudioUnitElement,
                        _ value: inout T, _ step: String) throws {
        let status = withUnsafePointer(to: &value) { AudioUnitSetProperty(unit, property, scope, element, $0, UInt32(MemoryLayout<T>.size)) }
        try check(step, status)
    }

    private func check(_ step: String, _ status: OSStatus) throws {
        guard status == noErr else { throw AudioCaptureError(step: step, status: status) }
    }
}
