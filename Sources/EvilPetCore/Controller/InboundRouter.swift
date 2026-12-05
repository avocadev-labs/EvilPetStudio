/// What the app should do with one incoming (non-echo) message.
public enum InboundAction: Equatable, Sendable {
    /// A hardware knob (or another controller on the same port) changed a parameter.
    case parameter(ParameterID, UInt8)
    /// Channel-mode CCs the device documents (all notes/sound off, reset controllers).
    case channelMode(UInt8)
    /// A CC on the right channel the EVIL PET does not implement.
    case unmappedCC(UInt8)
    case wrongChannel
    /// Notes, program changes, bends etc.: shown in the monitor only.
    case monitorOnly
}

/// Pure routing rules for incoming MIDI, separated from I/O so they are unit-testable.
public enum InboundRouter {
    /// Classifies a message.
    /// - Parameters:
    ///   - message: Incoming message that is not an echo.
    ///   - channel: Expected 0-based channel.
    ///   - anyChannel: Accept every channel (device MIDI CHANNEL = ANY).
    /// - Returns: The action to take.
    public static func route(_ message: MIDIMessage, channel: UInt8, anyChannel: Bool) -> InboundAction {
        guard case .controlChange(let messageChannel, let cc, let value) = message else { return .monitorOnly }
        guard anyChannel || messageChannel == channel else { return .wrongChannel }
        if [MIDIMessage.allSoundOffCC, MIDIMessage.resetAllControllersCC, MIDIMessage.allNotesOffCC].contains(cc) {
            return .channelMode(cc)
        }
        guard let definition = ParameterRegistry.definition(forCC: cc) else { return .unmappedCC(cc) }
        return .parameter(definition.id, value)
    }
}
