import Synchronization

/// Single-producer / single-consumer ring of `LevelBlock`s: the audio thread pushes, the UI drains.
/// Wait-free on both sides (two atomic indices, preallocated storage), so the audio thread never
/// blocks, allocates or waits for the UI. When the UI stops draining, new blocks are dropped and
/// counted rather than overwriting what the reader may be copying.
public final class LevelBlockRing: @unchecked Sendable {
    public let capacity: Int
    private let slots: UnsafeMutablePointer<LevelBlock>
    /// Next slot the producer writes; only the producer stores it.
    private let writeIndex = Atomic<Int>(0)
    /// Next slot the consumer reads; only the consumer stores it.
    private let readIndex = Atomic<Int>(0)
    private let droppedCount = Atomic<Int>(0)

    /// - Parameter capacity: blocks held between drains (64 ≈ 0.7 s of 512-frame blocks at 48 kHz).
    public init(capacity: Int = 64) {
        precondition(capacity > 0)
        self.capacity = capacity
        slots = .allocate(capacity: capacity)
        slots.initialize(repeating: LevelBlock(), count: capacity)
    }

    deinit {
        slots.deinitialize(count: capacity)
        slots.deallocate()
    }

    /// Producer side (audio thread). - Returns: false when the ring was full and the block dropped.
    @discardableResult
    public func push(_ block: LevelBlock) -> Bool {
        let write = writeIndex.load(ordering: .relaxed)
        guard write - readIndex.load(ordering: .acquiring) < capacity else {
            droppedCount.add(1, ordering: .relaxed)
            return false
        }
        slots[write % capacity] = block
        writeIndex.store(write + 1, ordering: .releasing)
        return true
    }

    /// Consumer side (UI thread). - Returns: every pending block merged into one, or nil if none.
    public func drain() -> LevelBlock? {
        let read = readIndex.load(ordering: .relaxed)
        let write = writeIndex.load(ordering: .acquiring)
        guard write > read else { return nil }
        var merged = slots[read % capacity]
        for index in (read + 1)..<write { merged.merge(slots[index % capacity]) }
        readIndex.store(write, ordering: .releasing)
        return merged
    }

    /// Blocks dropped because the consumer fell behind (diagnostics only).
    public var dropped: Int { droppedCount.load(ordering: .relaxed) }
}
