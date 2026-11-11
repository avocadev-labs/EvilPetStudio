import Foundation

/// EVIL PET Link: OSC over UDP on 127.0.0.1 between this app (which owns the PET's MIDI port and
/// all state) and Evil Pet Studio VST3 instances, which are remote front panels. Spec:
/// docs/EVIL_PET_LINK.md. The plug-in side is plugin/Source/Link/LinkProtocol.h; keep them in step.
public enum LinkProtocol {
    public static let appPort: UInt16 = 47600
    /// Each plug-in instance listens on the first free port of this range.
    public static let instancePorts: ClosedRange<Int> = 47601...47632
    /// A plug-in re-subscribes every second; without that it is dropped after the lease.
    public static let leaseSeconds: TimeInterval = 4
    public static let helloInterval: TimeInterval = 1

    public enum Address {
        public static let hello = "/evp/hello"
        public static let param = "/evp/param"
        public static let knob = "/evp/knob"
        public static let panel = "/evp/panel"
        public static let keyState = "/evp/keystate"
        public static let oled = "/evp/oled"
        public static let card = "/evp/card"
        public static let bye = "/evp/bye"
    }
}

/// The panel keys a plug-in can press.
public enum LinkKey: String, Sendable {
    case record, bypass, play, shift
}

/// One plug-in → app request, validated. Every request names the sender's listening port.
public struct LinkRequest: Equatable, Sendable {
    public enum Command: Equatable, Sendable {
        /// Subscribe or renew the lease.
        case discover
        /// Resend everything.
        case requestState
        case set(ParameterID, UInt8)
        case reset(ParameterID)
        case key(LinkKey, down: Bool)
        case function(FunctionKeyID, PressKind)
        case selectLFO(LFOSelection)
        case turnEncoder(Int)
        /// Select this Program Change (0-based) and load it.
        case program(Int)
        case loadProgram
        case cycleOLEDMode
        case undo
        /// RESYNC: forget PLAY / RECORD / BYPASS assumptions; sends nothing.
        case resyncKeys
        case showEditor
        case leave
    }

    public let port: UInt16
    public let command: Command

    /// Parses and validates a message; nil for anything unknown, malformed or out of range.
    public init?(_ message: OSCMessage) {
        let arguments = message.arguments
        guard let rawPort = arguments.first?.int, LinkProtocol.instancePorts.contains(rawPort),
              let command = Self.command(message.address, Array(arguments.dropFirst())) else { return nil }
        self.port = UInt16(rawPort)
        self.command = command
    }

    private static func command(_ address: String, _ args: [OSCArgument]) -> Command? {
        func text(_ index: Int) -> String? { args.count > index ? args[index].string : nil }
        func number(_ index: Int) -> Int? { args.count > index ? args[index].int : nil }
        switch (address, args.count) {
        case ("/evp/discover", 0): return .discover
        case ("/evp/state", 0): return .requestState
        case ("/evp/set", 2):
            guard let id = text(0).flatMap(ParameterID.init(rawValue:)), let value = number(1), (0...127).contains(value) else { return nil }
            return .set(id, UInt8(value))
        case ("/evp/reset", 1):
            return text(0).flatMap(ParameterID.init(rawValue:)).map(Command.reset)
        case ("/evp/key", 2):
            guard let key = text(0).flatMap(LinkKey.init(rawValue:)), let down = number(1) else { return nil }
            return .key(key, down: down != 0)
        case ("/evp/function", 2):
            guard let key = text(0).flatMap(FunctionKeyID.init(rawValue:)), let kind = text(1).flatMap(PressKind.init(linkName:)) else { return nil }
            return .function(key, kind)
        case ("/evp/lfo", 1):
            return number(0).flatMap(LFOSelection.init(rawValue:)).map(Command.selectLFO)
        case ("/evp/encoder", 1):
            return number(0).map { .turnEncoder(min(max($0, -127), 127)) }
        case ("/evp/program", 1):
            guard let program = number(0), (0...127).contains(program) else { return nil }
            return .program(program)
        case ("/evp/load", 0): return .loadProgram
        case ("/evp/oledmode", 0): return .cycleOLEDMode
        case ("/evp/undo", 0): return .undo
        case ("/evp/resync", 0): return .resyncKeys
        case ("/evp/open", 0): return .showEditor
        case ("/evp/leave", 0): return .leave
        default: return nil
        }
    }
}

extension PressKind {
    /// The link's name for a press: click, hold, shiftClick, shiftHold.
    init?(linkName: String) {
        switch linkName {
        case "click": self = .click
        case "hold": self = .hold
        case "shiftClick": self = .shiftClick
        case "shiftHold": self = .shiftHold
        default: return nil
        }
    }
}
