@testable import EvilPetCore
import Foundation
import Testing

/// EVIL PET Link: OSC coding, request validation and per-subscriber diffing.
struct LinkTests {
    private let port: Int32 = 47601

    @Test func oscRoundTripsEveryArgumentType() {
        let message = OSCMessage("/evp/knob", [.int(-3), .float(0.5), .string("ABC"), .blob(Data([1, 2, 3, 4, 5]))])
        let encoded = message.encoded
        #expect(encoded.count % 4 == 0)
        #expect(OSCMessage(data: encoded) == message)
    }

    @Test func oscStringsArePaddedToFourBytes() {
        // "/abc" + NUL needs 3 bytes of padding; ",": tag string of 1 + NUL + 2.
        #expect(OSCMessage("/abc").encoded == Data("/abc".utf8) + Data([0, 0, 0, 0]) + Data(",".utf8) + Data([0, 0, 0]))
    }

    @Test func oscRejectsTruncatedOrUnknownData() {
        let encoded = OSCMessage("/evp/set", [.int(1), .string("pitch")]).encoded
        #expect(OSCMessage(data: encoded.prefix(encoded.count - 4)) == nil)
        #expect(OSCMessage(data: Data("#bundle\0".utf8)) == nil)
        #expect(OSCMessage(data: OSCMessage("/x").encoded.dropLast(4) + Data(",d\0\0".utf8)) == nil)
    }

    @Test func unpaddedBlobFollowedByAnotherArgumentIsRejectedNotACrash() {
        // "/a" ",bs", blob of 1 byte with its padding cut off: the next read starts past the end.
        let datagram = Data("/a\0\0,bs\0".utf8) + Data([0, 0, 0, 1, 7])
        #expect(OSCMessage(data: datagram) == nil)
    }

    @Test func requestsAreValidated() {
        let set = LinkRequest(OSCMessage("/evp/set", [.int(port), .string("pitch"), .int(100)]))
        #expect(set == LinkRequest(OSCMessage("/evp/set", [.int(port), .string("pitch"), .int(100)])))
        #expect(set?.command == .set(.pitch, 100))
        #expect(set?.port == 47601)
        #expect(LinkRequest(OSCMessage("/evp/set", [.int(port), .string("pitch"), .int(128)])) == nil)
        #expect(LinkRequest(OSCMessage("/evp/set", [.int(port), .string("nope"), .int(1)])) == nil)
        #expect(LinkRequest(OSCMessage("/evp/discover", [.int(80)])) == nil, "port outside the instance range")
        #expect(LinkRequest(OSCMessage("/evp/discover")) == nil, "no port")
    }

    @Test func keysFunctionsAndLFOsParse() {
        let function = LinkRequest(OSCMessage("/evp/function", [.int(port), .string("clear"), .string("shiftHold")]))
        #expect(function?.command == .function(.clear, .shiftHold))
        #expect(LinkRequest(OSCMessage("/evp/key", [.int(port), .string("play"), .int(0)]))?.command == .key(.play, down: false))
        #expect(LinkRequest(OSCMessage("/evp/lfo", [.int(port), .int(3)]))?.command == .selectLFO(.lfo3))
        #expect(LinkRequest(OSCMessage("/evp/lfo", [.int(port), .int(4)])) == nil)
        #expect(LinkRequest(OSCMessage("/evp/program", [.int(port), .int(127)]))?.command == .program(127))
        #expect(LinkRequest(OSCMessage("/evp/encoder", [.int(port), .int(-500)]))?.command == .turnEncoder(-127))
    }

    @Test func aNewSubscriberGetsHelloFirstThenEverything() {
        var subscribers = LinkSubscribers()
        let now = Date()
        let isNew = subscribers.discover(47601, at: now)
        #expect(isNew)
        let snapshot = ["param:pitch": OSCMessage("/evp/param", [.string("pitch"), .int(64), .string("app")]),
                        "knob:0": OSCMessage("/evp/knob", [.int(0)])]
        let hello = OSCMessage("/evp/hello", [.string("1")])
        let first = subscribers.pending(for: 47601, snapshot: snapshot, hello: hello, at: now)
        #expect(first.count == 3)
        #expect(first.first == hello.encoded)
        let again = subscribers.pending(for: 47601, snapshot: snapshot, hello: hello, at: now.addingTimeInterval(0.1))
        #expect(again.isEmpty, "nothing changed and the hello is not due")
    }

    @Test func onlyChangedKeysAreResent() {
        var subscribers = LinkSubscribers()
        let now = Date()
        subscribers.discover(47601, at: now)
        let hello = OSCMessage("/evp/hello", [.string("1")])
        var snapshot = ["a": OSCMessage("/a", [.int(1)]), "b": OSCMessage("/b", [.int(1)])]
        _ = subscribers.pending(for: 47601, snapshot: snapshot, hello: hello, at: now)
        snapshot["b"] = OSCMessage("/b", [.int(2)])
        let update = subscribers.pending(for: 47601, snapshot: snapshot, hello: hello, at: now.addingTimeInterval(1.5))
        #expect(update == [hello.encoded, OSCMessage("/b", [.int(2)]).encoded])
        subscribers.resync(47601)
        let resent = subscribers.pending(for: 47601, snapshot: snapshot, hello: hello, at: now.addingTimeInterval(1.6))
        #expect(resent.count == 3)
    }

    @Test func leasesExpire() {
        var subscribers = LinkSubscribers()
        let now = Date()
        subscribers.discover(47601, at: now)
        subscribers.discover(47602, at: now.addingTimeInterval(3))
        let renewedIsNew = subscribers.discover(47601, at: now.addingTimeInterval(1))
        #expect(!renewedIsNew)
        let dropped = subscribers.expire(at: now.addingTimeInterval(5.5))
        #expect(dropped == [47601])
        #expect(subscribers.ports == [47602])
    }
}
