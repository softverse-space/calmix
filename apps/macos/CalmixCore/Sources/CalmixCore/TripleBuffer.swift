import Synchronization

/// Lock-free triple buffer for one writer (main thread) and one reader (audio thread).
/// The writer fills its back slot and publishes it. The reader takes the newest slot at the start of a cycle.
/// Neither side waits, allocates or frees memory.
public final class TripleBufferIndex: @unchecked Sendable {
    private static let fresh = 4
    private let middle = Atomic<Int>(1)
    private var back = 0     // writer only
    private var front = 2    // reader only

    public init() {}

    /// Writer: the slot to fill now.
    public var writeSlot: Int { back }

    /// Writer: publish the filled slot. The writer gets a new back slot.
    public func publish() {
        let old = middle.exchange(back | Self.fresh, ordering: .acquiringAndReleasing)
        back = old & 3
    }

    /// Reader: the newest published slot. Call once per audio cycle.
    public func acquireReadSlot() -> Int {
        if middle.load(ordering: .acquiring) & Self.fresh != 0 {
            let old = middle.exchange(front, ordering: .acquiringAndReleasing)
            front = old & 3
        }
        return front
    }
}
