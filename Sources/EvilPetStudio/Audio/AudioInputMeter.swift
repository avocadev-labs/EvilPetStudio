import AVFoundation
import Combine
import CoreAudio
import EvilPetCore
import QuartzCore

/// Drives the OLED L/R meters from a real Core Audio input. Capture runs only while the meters are
/// shown and at least one OLED is on screen; with no input the reading is `.inactive` (never faked).
/// Audio thread → `LevelBlockRing` → 30 Hz main-thread tick → `StereoMeter` ballistics → `reading`.
@MainActor
final class AudioInputMeter: ObservableObject {
    static let shared = AudioInputMeter()

    enum Status: Equatable {
        case hidden, idle, needsPermission, permissionDenied, noDevice, running, stalled
        case failed(String)

        var label: String {
            switch self {
            case .hidden: return "Meters hidden"
            case .idle: return "Not on screen"
            case .needsPermission: return "Waiting for microphone access"
            case .permissionDenied: return "Microphone access denied (System Settings › Privacy & Security › Microphone)"
            case .noDevice: return "No input device"
            case .running: return "Live"
            case .stalled: return "Input stopped delivering audio"
            case .failed(let message): return "Input error: \(message)"
            }
        }
    }

    /// Sentinel for "follow the system default input".
    static let systemDefault = ""
    private static let tickInterval: TimeInterval = 1.0 / 30
    /// No audio for this long while capturing = stalled → inactive meters.
    private static let stallTimeout: TimeInterval = 0.5

    @Published private(set) var reading = StereoReading.inactive
    @Published private(set) var status = Status.idle
    @Published private(set) var devices: [AudioInputDevice] = []
    /// Name and pair actually being metered, for labels and tooltips.
    @Published private(set) var sourceLabel: String?

    @Published var showMeters: Bool { didSet { persist(showMeters, Key.visible); reconcile() } }
    @Published var deviceUID: String { didSet { persist(deviceUID, Key.device); restart() } }
    @Published var firstChannel: Int { didSet { persist(firstChannel, Key.channel); restart() } }
    @Published var measurement: MeterMeasurement { didSet { persist(measurement.rawValue, Key.measurement) } }
    @Published var vuBallistics: Bool { didSet { persist(vuBallistics, Key.vu) } }

    private enum Key {
        static let visible = "audioMeter.visible", device = "audioMeter.deviceUID", channel = "audioMeter.firstChannel"
        static let measurement = "audioMeter.measurement", vu = "audioMeter.vuBallistics"
    }

    private var capture: AudioInputCapture?
    private var meter = StereoMeter()
    private var timer: Timer?
    private var lastTick: CFTimeInterval = 0
    private var lastAudio: CFTimeInterval = 0
    private var viewers = 0
    /// Set while `select` changes device and pair together, so they cause one restart.
    private var selecting = false
    private var deviceListener: AudioObjectPropertyListenerBlock?

    private init() {
        let defaults = UserDefaults.standard
        showMeters = defaults.object(forKey: Key.visible) as? Bool ?? true
        deviceUID = defaults.string(forKey: Key.device) ?? Self.systemDefault
        firstChannel = max(0, defaults.integer(forKey: Key.channel))
        measurement = MeterMeasurement(rawValue: defaults.string(forKey: Key.measurement) ?? "") ?? .peak
        vuBallistics = defaults.bool(forKey: Key.vu)
        devices = AudioInputDevices.all()
        deviceListener = AudioInputDevices.observe { [weak self] in
            MainActor.assumeIsolated { self?.devicesChanged() }
        }
    }

    var ballistics: MeterBallistics { MeterBallistics(measurement: measurement, vuBallistics: vuBallistics) }

    /// The device to meter: the saved one, else the system default (nil when neither exists).
    var resolvedDevice: AudioInputDevice? {
        let uid = deviceUID == Self.systemDefault ? AudioInputDevices.defaultInputUID() : deviceUID
        return devices.first { $0.uid == uid }
    }

    /// An OLED appeared; capture starts with the first viewer.
    func attach() { viewers += 1; reconcile() }
    /// An OLED disappeared; capture stops with the last viewer.
    func detach() { viewers = max(0, viewers - 1); reconcile() }

    /// Picks a device and stereo pair in one go (one restart).
    func select(uid: String, firstChannel channel: Int) {
        guard uid != deviceUID || channel != firstChannel else { return }
        selecting = true
        firstChannel = channel
        deviceUID = uid
        selecting = false
        restart()
    }

    private func devicesChanged() {
        devices = AudioInputDevices.all()
        // The metered device vanished or the default input moved: restart on the resolved one.
        if capture?.deviceID != resolvedDevice?.id { restart() } else { reconcile() }
    }

    private func restart() {
        guard !selecting else { return }
        stopCapture()
        reconcile()
    }

    /// Brings capture in line with visibility, permission and the selected device.
    private func reconcile() {
        guard showMeters else { return stop(.hidden) }
        guard viewers > 0 else { return stop(.idle) }
        switch AVCaptureDevice.authorizationStatus(for: .audio) {
        case .authorized: break
        case .notDetermined:
            stop(.needsPermission)
            AVCaptureDevice.requestAccess(for: .audio) { _ in
                Task { @MainActor in AudioInputMeter.shared.reconcile() }
            }
            return
        default: return stop(.permissionDenied)
        }
        guard let device = resolvedDevice else { return stop(.noDevice) }
        guard capture == nil else { return }
        let channel = firstChannel < device.inputChannels ? firstChannel : 0
        do {
            capture = try AudioInputCapture(deviceID: device.id, firstChannel: channel) { [weak self] in
                MainActor.assumeIsolated { self?.restart() }
            }
            meter = StereoMeter()
            lastTick = CACurrentMediaTime()
            lastAudio = lastTick
            sourceLabel = "\(device.name) · \(AudioInputDevice.pairLabel(channel, channels: device.inputChannels))"
            status = .running
            startTimer()
        } catch {
            stop(.failed(String(describing: error)))
        }
    }

    private func stop(_ newStatus: Status) {
        stopCapture()
        status = newStatus
    }

    private func stopCapture() {
        timer?.invalidate()
        timer = nil
        capture?.stop()
        capture = nil
        sourceLabel = nil
        if reading != .inactive { reading = .inactive }
    }

    private func startTimer() {
        let timer = Timer(timeInterval: Self.tickInterval, repeats: true) { [weak self] _ in
            MainActor.assumeIsolated { self?.tick() }
        }
        // .common keeps the meters moving while a menu is open or a knob is being dragged.
        RunLoop.main.add(timer, forMode: .common)
        self.timer = timer
    }

    private func tick() {
        guard let capture else { return }
        let now = CACurrentMediaTime()
        let elapsed = now - lastTick
        lastTick = now
        let block = capture.ring.drain()
        if block != nil { lastAudio = now }
        let next: StereoReading
        if now - lastAudio > Self.stallTimeout {
            if status != .stalled { status = .stalled }
            next = .inactive
        } else {
            if status != .running { status = .running }
            next = meter.step(block, elapsed: elapsed, ballistics: ballistics)
        }
        // Steady silence produces identical readings: skip the redraw.
        if next != reading { reading = next }
    }

    private func persist(_ value: Any, _ key: String) { UserDefaults.standard.set(value, forKey: key) }
}
