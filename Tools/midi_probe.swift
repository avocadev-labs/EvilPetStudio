// Hardware bring-up probe, independent of the app's code.
//   swift Tools/midi_probe.swift list
//   swift Tools/midi_probe.swift listen <seconds>
//   swift Tools/midi_probe.swift send <destID> <channel 1-16|all> <cc> <value> [<value>...] [--legacy] [--gap <s>]
// `send` uses MIDISendEventList (UMP, like the app) or, with --legacy, the older MIDISend
// packet-list API, so a driver problem with one path can be told apart from the other.
import CoreMIDI
import Foundation

func string(_ object: MIDIObjectRef, _ property: CFString) -> String {
    var value: Unmanaged<CFString>?
    MIDIObjectGetStringProperty(object, property, &value)
    return (value?.takeRetainedValue() as String?) ?? "-"
}

func integer(_ object: MIDIObjectRef, _ property: CFString) -> Int32 {
    var value: Int32 = 0
    MIDIObjectGetIntegerProperty(object, property, &value)
    return value
}

func timestamp() -> String {
    let formatter = DateFormatter()
    formatter.dateFormat = "HH:mm:ss.SSS"
    return formatter.string(from: Date())
}

var client = MIDIClientRef()
MIDIClientCreateWithBlock("EVIL PET probe" as CFString, &client, nil)
var args = Array(CommandLine.arguments.dropFirst())
let legacy = args.contains("--legacy")
var gap = 1.0
if let index = args.firstIndex(of: "--gap"), index + 1 < args.count {
    gap = Double(args[index + 1]) ?? 1
    args.removeSubrange(index...index + 1)
}
args.removeAll { $0 == "--legacy" }

switch args.first {
case "list":
    for index in 0..<MIDIGetNumberOfDestinations() {
        let endpoint = MIDIGetDestination(index)
        print("DST \(string(endpoint, kMIDIPropertyDisplayName)) id=\(integer(endpoint, kMIDIPropertyUniqueID)) offline=\(integer(endpoint, kMIDIPropertyOffline))")
    }
    for index in 0..<MIDIGetNumberOfSources() {
        let endpoint = MIDIGetSource(index)
        print("SRC \(string(endpoint, kMIDIPropertyDisplayName)) id=\(integer(endpoint, kMIDIPropertyUniqueID)) offline=\(integer(endpoint, kMIDIPropertyOffline))")
    }

case "listen":
    let seconds = Double(args.dropFirst().first ?? "10") ?? 10
    let sources = (0..<MIDIGetNumberOfSources()).map(MIDIGetSource)
    let names = sources.map { "\(string($0, kMIDIPropertyDisplayName)) [\(integer($0, kMIDIPropertyUniqueID))]" }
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
                print("\(timestamp()) \(names[index]): \(text)\(detail)")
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
    guard args.count >= 5, let destID = Int32(args[1]), let cc = UInt8(args[3]) else {
        print("usage: send <destID> <channel|all> <cc> <value>... [--legacy] [--gap s]")
        exit(2)
    }
    let channels: [UInt8] = args[2] == "all" ? Array(0...15) : [UInt8((Int(args[2]) ?? 1) - 1)]
    let values = args[4...].compactMap { UInt8($0) }
    var object = MIDIObjectRef()
    var type = MIDIObjectType.other
    guard MIDIObjectFindByUniqueID(destID, &object, &type) == noErr, type == .destination else {
        print("destination \(destID) not found")
        exit(1)
    }
    let destination = MIDIEndpointRef(object)
    var port = MIDIPortRef()
    MIDIOutputPortCreate(client, "probe out" as CFString, &port)
    let name = string(destination, kMIDIPropertyDisplayName)
    for value in values {
        for channel in channels {
            let bytes: [UInt8] = [0xB0 | channel, cc & 0x7F, value & 0x7F]
            let status: OSStatus
            if legacy {
                var list = MIDIPacketList()
                let packet = MIDIPacketListInit(&list)
                _ = MIDIPacketListAdd(&list, MemoryLayout<MIDIPacketList>.size, packet, 0, bytes.count, bytes)
                status = MIDISend(port, destination, &list)
            } else {
                var word = 0x2000_0000 | UInt32(bytes[0]) << 16 | UInt32(bytes[1]) << 8 | UInt32(bytes[2])
                var list = MIDIEventList()
                let packet = MIDIEventListInit(&list, ._1_0)
                _ = MIDIEventListAdd(&list, MemoryLayout<MIDIEventList>.size, packet, 0, 1, &word)
                status = MIDISendEventList(port, destination, &list)
            }
            let hex = bytes.map { String(format: "%02X", $0) }.joined(separator: " ")
            print("\(timestamp()) \(legacy ? "MIDISend" : "MIDISendEventList") → \(name) [\(destID)]  \(hex)  (ch\(channel + 1) CC\(cc)=\(value))  OSStatus=\(status)")
        }
        fflush(stdout)
        Thread.sleep(forTimeInterval: gap)
    }

default:
    print("usage: list | listen <seconds> | send <destID> <channel|all> <cc> <value>... [--legacy] [--gap s]")
}
