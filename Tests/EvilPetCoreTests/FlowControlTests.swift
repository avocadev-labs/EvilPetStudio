@testable import EvilPetCore
import Testing

struct EchoSuppressorTests {
    private let key = CCKey(channel: 0, controller: 49)

    @Test func matchingEchoInsideWindowIsSuppressedOnce() {
        var echo = EchoSuppressor(window: 0.3)
        echo.didSend(key, value: 64, at: 1.0)
        let result1 = echo.isEcho(key, value: 64, at: 1.1)
        #expect(result1)
        let result2 = echo.isEcho(key, value: 64, at: 1.15)
        #expect(!result2, "a second identical value is a real knob move")
    }

    @Test func differentValueChannelOrLateArrivalIsNotAnEcho() {
        var echo = EchoSuppressor(window: 0.3)
        echo.didSend(key, value: 64, at: 1.0)
        let result3 = echo.isEcho(key, value: 65, at: 1.1)
        #expect(!result3)
        let result4 = echo.isEcho(CCKey(channel: 1, controller: 49), value: 64, at: 1.1)
        #expect(!result4)
        let result5 = echo.isEcho(key, value: 64, at: 1.5)
        #expect(!result5)
    }

    @Test func burstOfSentValuesEchoesInOrder() {
        var echo = EchoSuppressor(window: 0.3)
        for (index, value) in [10, 11, 12].enumerated() {
            echo.didSend(key, value: UInt8(value), at: 1.0 + Double(index) * 0.01)
        }
        let result6 = echo.isEcho(key, value: 10, at: 1.05)
        #expect(result6)
        let result7 = echo.isEcho(key, value: 12, at: 1.06)
        #expect(result7, "skipping a lost echo still matches later ones")
        let result8 = echo.isEcho(key, value: 11, at: 1.07)
        #expect(!result8, "earlier unmatched entries are discarded")
    }
}

struct CCThrottleTests {
    private let key = CCKey(channel: 0, controller: 50)

    @Test func firstValueGoesOutImmediately() {
        var throttle = CCThrottle(minInterval: 0.01)
        let result9 = throttle.submit(key, value: 1, at: 0)
        #expect(result9 == 1)
    }

    @Test func valuesInsideIntervalCoalesceToLatest() {
        var throttle = CCThrottle(minInterval: 0.01)
        _ = throttle.submit(key, value: 1, at: 0)
        let result10 = throttle.submit(key, value: 2, at: 0.002)
        #expect(result10 == nil)
        let result11 = throttle.submit(key, value: 3, at: 0.004)
        #expect(result11 == nil)
        let early = throttle.due(at: 0.005)
        #expect(early.isEmpty)
        let released = throttle.due(at: 0.011)
        #expect(released.count == 1 && released[0].value == 3)
        #expect(throttle.coalescedCount == 1)
        #expect(!throttle.hasPending)
    }

    @Test func repeatedValueIsSuppressedUntilInvalidated() {
        var throttle = CCThrottle(minInterval: 0)
        _ = throttle.submit(key, value: 9, at: 0)
        let result12 = throttle.submit(key, value: 9, at: 1)
        #expect(result12 == nil)
        throttle.invalidate(key)
        let result13 = throttle.submit(key, value: 9, at: 2)
        #expect(result13 == 9)
    }

    @Test func returningToLastSentValueCancelsPending() {
        var throttle = CCThrottle(minInterval: 0.01)
        _ = throttle.submit(key, value: 5, at: 0)
        _ = throttle.submit(key, value: 6, at: 0.001)
        _ = throttle.submit(key, value: 5, at: 0.002)
        let released = throttle.due(at: 0.02)
        #expect(released.isEmpty)
    }

    @Test func zeroIntervalDisablesThrottling() {
        var throttle = CCThrottle(minInterval: 0)
        let result14 = throttle.submit(key, value: 1, at: 0)
        #expect(result14 == 1)
        let result15 = throttle.submit(key, value: 2, at: 0)
        #expect(result15 == 2)
    }
}
