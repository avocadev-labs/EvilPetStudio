// Hardware bring-up probe, independent of the app.
//   swift Tools/midi_probe.swift listen <seconds>                    print everything from all online sources
//   swift Tools/midi_probe.swift send <destID> <channel 1-16> <cc> <value> [<value>...]   (1 s between values)
import CoreMIDI
import Foundation

func string(_ object: MIDIObjectRef, _ property: CFString) -> String {
    var value: Unmanaged<CFString>?
    MIDIObjectGetStringProperty(object, property, &value)
    return (value?.takeRetainedValue() as String?) ?? "-"
}

func uniqueID(_ object: MIDIObjectRef) -> Int32 {
    var value: Int32 = 0
    MIDIObjectGetIntegerProperty(object, kMIDIPropertyUniqueID, &value)
    return value
}

var client = MIDIClientRef()
MIDIClientCreateWithBlock("EVIL PET probe" as CFString, &client, nil)
let args = CommandLine.arguments.dropFirst()

switch args.first {
case "listen":
    let seconds = Double(args.dropFirst().first ?? "10") ?? 10
    let sources = (0..<MIDIGetNumberOfSources()).map(MIDIGetSource)
    let names = sources.map { "\(string($0, kMIDIPropertyDisplayName)) [\(uniqueID($0))]" }
    var port = MIDIPortRef()
    MIDIInputPortCreateWithProtocol(client, "probe" as CFString, ._1_0, &port) { list, refCon in
        let index = Int(bitPattern: refCon) - 1
        for packet in list.unsafeSequence() {
            let count = Int(packet.pointee.wordCount)
            let base = UnsafeRawPointer(packet).advanced(by: MemoryLayout<MIDIEventPacket>.offset(of: \.words)!)
                .assumingMemoryBound(to: UInt32.self)
            for word in UnsafeBufferPointer(start: base, count: count) where word >> 28 == 2 || word >> 28 == 1 {
                let status = (word >> 16) & 0xFF
                if status == 0xF8 || status == 0xFE { continue }
                let text = String(format: "%02X %02X %02X", status, (word >> 8) & 0x7F, word & 0x7F)
                let detail = status & 0xF0 == 0xB0 ? "  CC ch\(status & 0x0F + 1) #\((word >> 8) & 0x7F) = \(word & 0x7F)" : ""
                print("\(names[index]): \(text)\(detail)")
                fflush(stdout)
            }
        }
    }
    for (index, source) in sources.enumerated() {
        MIDIPortConnectSource(port, source, UnsafeMutableRawPointer(bitPattern: index + 1))
    }
    print("listening \(seconds)s on: \(names.joined(separator: ", "))")
    fflush(stdout)
    RunLoop.main.run(until: Date().addingTimeInterval(seconds))
    print("done")

case "send":
    let numbers = args.dropFirst().compactMap { Int($0) }
    guard numbers.count >= 4 else { print("usage: send <destID> <channel> <cc> <value>..."); exit(2) }
    var object = MIDIObjectRef()
    var type = MIDIObjectType.other
    guard MIDIObjectFindByUniqueID(Int32(numbers[0]), &object, &type) == noErr else { print("destination not found"); exit(1) }
    var port = MIDIPortRef()
    MIDIOutputPortCreate(client, "probe out" as CFString, &port)
    let status = UInt32(0xB0 | (numbers[1] - 1) & 0x0F)
    for value in numbers[3...] {
        var word = 0x2000_0000 | status << 16 | UInt32(numbers[2] & 0x7F) << 8 | UInt32(value & 0x7F)
        var list = MIDIEventList()
        let packet = MIDIEventListInit(&list, ._1_0)
        MIDIEventListAdd(&list, MemoryLayout<MIDIEventList>.size, packet, 0, 1, &word)
        let result = MIDISendEventList(port, MIDIEndpointRef(object), &list)
        print("sent CC ch\(numbers[1]) #\(numbers[2]) = \(value) to \(string(object, kMIDIPropertyDisplayName)) status=\(result)")
        fflush(stdout)
        Thread.sleep(forTimeInterval: 1)
    }

default:
    print("usage: listen <seconds> | send <destID> <channel> <cc> <value>...")
}
