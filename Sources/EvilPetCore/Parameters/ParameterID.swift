/// Stable identifier for every MIDI-controllable EVIL PET parameter.
///
/// Raw values are persisted (preferences, presets), so never rename an existing case.
public enum ParameterID: String, CaseIterable, Codable, Sendable, Hashable {
    // Grains
    case grainsVolume, saturator, mix, diffuse, spread, cloud
    case pitch, detune, grains, shape, position, size
    // Envelope
    case attack, decay, sustain, release
    // Filter
    case filterFrequency, filterResonance, filterType, envelopeFilterModulation
    // LFO
    case lfo1Speed, lfo2Speed, lfo3Speed, lfo1Type, lfo2Type, lfo3Type
    // Overtone
    case overtoneVolume, overtoneType
    // Reverb
    case reverbAmount, reverbTone, reverbTail, reverbShimmer, reverbType
    // Additional
    case expression, volume, sustainPedal, recordEnable, mpeTimbre, saturatorType
    // Added in a later firmware release (v1.56 notes), not in the manual chart
    case overdub
    // Declared "reserved" in the v1.29 release notes; behaviour unverified
    case playEnable, bypassEnable, radioTune
}
