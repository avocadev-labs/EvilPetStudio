import Combine
import Foundation

/// One row in the MIDI Diagnostics log.
public struct DiagnosticEntry: Identifiable, Sendable, Equatable {
    public enum Kind: String, Sendable { case sent = "SENT", failed = "FAILED", received = "RECEIVED", note = "NOTE" }

    public let id: Int
    public let time: Date
    public let kind: Kind
    public let endpoint: String
    public let channel: Int?
    public let detail: String
    public let bytes: String
    public let result: String
}

/// Drives the MIDI Diagnostics window: manual test sends, the channel scanner and a
/// listener on every input. Uses `MIDIDiagnostics`, never the app's engine.
@MainActor
public final class DiagnosticsSession: ObservableObject {
    public enum ChannelChoice: Hashable, Sendable {
        case single(Int)
        case all
    }

    @Published public private(set) var endpoints: [MIDIDiagnostics.EndpointRow] = []
    @Published public private(set) var log: [DiagnosticEntry] = []
    @Published public var destinationID: Int32?
    @Published public var channel: ChannelChoice = .single(1)
    @Published public var controller: UInt8 = 49
    @Published public var valuesText = "20 64 110"
    @Published public var api: MIDIDiagnostics.SendAPI = .eventList
    @Published public var interval: Double = 1.5
    @Published public private(set) var running: String?

    private let midi = MIDIDiagnostics()
    private var nextID = 0
    private var task: Task<Void, Never>?

    /// Test controllers offered in the window; CC69 deliberately absent (it starts recording).
    public static let testControllers: [(cc: UInt8, name: String)] = [(49, "CC49 Position"), (70, "CC70 Filter Frequency")]

    public init() {
        refresh()
        destinationID = endpoints.first { $0.direction == "OUT" && $0.info.isLikelyMIDIAdapter && !$0.info.isSoftwarePort }?.info.uniqueID
        midi.listen { [weak self] sourceID, messages in
            DispatchQueue.main.async { MainActor.assumeIsolated { self?.received(sourceID: sourceID, messages: messages) } }
        }
    }

    public func refresh() { endpoints = midi.endpoints() }

    public func clear() { log.removeAll() }

    /// Parses the values field ("20 64 110") into valid 7-bit values.
    public nonisolated static func parseValues(_ text: String) -> [UInt8] {
        text.split(whereSeparator: { $0 == " " || $0 == "," }).compactMap { UInt8($0) }.filter { $0 <= 127 }
    }

    /// Sends the configured CC values on the configured channel(s), `interval` apart.
    public func runTest() {
        let channels: [Int] = channel == .all ? Array(1...16) : { if case .single(let c) = channel { return [c] }; return [1] }()
        let steps = Self.parseValues(valuesText).map { value in channels.map { ($0, value) } }
        run(name: "Test", steps: steps)
    }

    /// Channel scanner: on each channel 1…16 in turn, sends CC49 = 20 then 110. Watch the
    /// device's [...] window; the channel being sent when it jumps is the device's channel.
    public func runChannelScan() {
        controller = 49
        let steps = (1...16).flatMap { channel in [[(channel, UInt8(20))], [(channel, UInt8(110))]] }
        run(name: "Channel scan", steps: steps)
    }

    public func stop() {
        task?.cancel()
        task = nil
        running = nil
        append(.note, endpoint: "—", channel: nil, detail: "stopped", bytes: "", result: "")
    }

    private func run(name: String, steps: [[(Int, UInt8)]]) {
        guard let destinationID else {
            append(.note, endpoint: "—", channel: nil, detail: "choose a destination first", bytes: "", result: "")
            return
        }
        task?.cancel()
        running = name
        let cc = controller
        let gap = interval
        task = Task { [weak self] in
            for (index, step) in steps.enumerated() {
                if Task.isCancelled { return }
                for (channel, value) in step { self?.send(cc: cc, value: value, channel: channel, to: destinationID) }
                if index < steps.count - 1 { try? await Task.sleep(nanoseconds: UInt64(gap * 1_000_000_000)) }
            }
            self?.running = nil
        }
    }

    private func send(cc: UInt8, value: UInt8, channel: Int, to destinationID: Int32) {
        let message = MIDIMessage.controlChange(channel: UInt8(channel - 1), controller: cc, value: value)
        let status = midi.send(message, to: destinationID, api: api)
        append(status == noErr ? .sent : .failed, endpoint: name(of: destinationID), channel: channel,
               detail: "CC\(cc) = \(value)  [\(api == .eventList ? "UMP" : "legacy")]",
               bytes: Self.hex(message.bytes), result: MIDIDiagnostics.describe(status))
    }

    private func received(sourceID: Int32, messages: [MIDIMessage]) {
        for message in messages {
            append(.received, endpoint: name(of: sourceID), channel: message.channel.map { Int($0) + 1 },
                   detail: message.summary, bytes: Self.hex(message.bytes), result: "")
        }
    }

    private func name(of id: Int32) -> String {
        endpoints.first { $0.info.uniqueID == id }?.info.name ?? "endpoint \(id)"
    }

    private func append(_ kind: DiagnosticEntry.Kind, endpoint: String, channel: Int?, detail: String, bytes: String, result: String) {
        log.append(DiagnosticEntry(id: nextID, time: Date(), kind: kind, endpoint: endpoint, channel: channel,
                                   detail: detail, bytes: bytes, result: result))
        nextID += 1
        if log.count > 2000 { log.removeFirst(log.count - 2000) }
    }

    nonisolated static func hex(_ bytes: [UInt8]) -> String { bytes.map { String(format: "%02X", $0) }.joined(separator: " ") }
}
