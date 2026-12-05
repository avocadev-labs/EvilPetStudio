import Foundation

/// A read-only view of an EVIL PET `.evl` preset: JSON written by the PET (manual p. 19, LOAD /
/// SAVE PRESET). Its top-level `file` key names the buffer WAV, a bare file name next to the preset
/// (every `file` value in the user's 641 backed-up presets is a bare name). Parsing never writes
/// anything back; unknown keys are kept only as a count.
public struct EVLPreset: Equatable, Sendable {
    /// The WAV file name from the `file` key, if any.
    public var file: String?
    /// Input recorded from: line / mic / radio.
    public var source: String?
    /// Short labelled settings shown in the inspector (mode strings), in a stable order.
    public var modes: [Field<String>]
    /// The 27 knob parameters, 0…1, keyed by firmware name, sorted by key.
    public var params: [Field<Double>]
    /// Selected LFO (0-based) when stored.
    public var selectedLFO: Int?
    /// Per LFO (1…3): how many parameters it modulates (non-zero depth).
    public var lfoAssignments: [Int]
    /// Expression-pedal morph points.
    public var pedalPoints: Int
    /// Number of top-level keys (a rough size of the settings stored).
    public var keyCount: Int

    /// One named value.
    public struct Field<Value: Equatable & Sendable>: Equatable, Sendable {
        public var key: String
        public var value: Value
    }

    public enum ParseError: Error, Equatable {
        case notJSONObject
    }

    /// Mode keys shown, in this order, when present.
    public static let modeKeys = ["source", "play_mode", "record_mode", "autostart", "saturator_type", "vcf_type",
                                  "reverb_type", "reverb_position", "pitch_quantize", "grain_knob_mode", "midi_mode"]

    /// - Parameter data: the `.evl` file's bytes.
    /// - Returns: the summary, or an error when it is not a JSON object.
    public static func parse(_ data: Data) throws -> EVLPreset {
        guard let root = try JSONSerialization.jsonObject(with: data) as? [String: Any] else { throw ParseError.notJSONObject }
        let params = (root["params"] as? [String: Any] ?? [:])
            .compactMap { key, value in (value as? NSNumber).map { Field(key: key, value: $0.doubleValue) } }
            .sorted { $0.key < $1.key }
        let lfos = root["lfos"] as? [String: Any] ?? [:]
        let assignments = (1...3).map { index -> Int in
            let lfo = lfos["lfo\(index)"] as? [String: Any] ?? [:]
            return lfo.values.filter { ($0 as? NSNumber).map { $0.doubleValue != 0 } ?? false }.count
        }
        let modes = modeKeys.compactMap { key in (root[key] as? String).map { Field(key: key, value: $0) } }
        let file = (root["file"] as? String).flatMap { $0.isEmpty ? nil : $0 }
        return EVLPreset(file: file, source: root["source"] as? String, modes: modes, params: params,
                         selectedLFO: (lfos["selected_lfo"] as? NSNumber)?.intValue, lfoAssignments: assignments,
                         pedalPoints: ((root["pedal"] as? [String: Any])?["points"] as? [Any])?.count ?? 0,
                         keyCount: root.count)
    }
}
