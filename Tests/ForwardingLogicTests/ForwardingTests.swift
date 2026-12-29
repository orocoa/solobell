import XCTest
import ForwardingLogic

final class ForwardingTests: XCTestCase {
    private func running(_ sources: Set<Source> = [.alpha, .beta]) throws -> Forwarder {
        let flow = Forwarder()
        let offer = try XCTUnwrap(flow.offer(at: 0))
        XCTAssertTrue(flow.confirm(offer, at: 0))
        flow.select(sources)
        XCTAssertTrue(flow.start())
        return flow
    }

    func testOnlyCurrentOfferFromThisForwarderCanBeConfirmed() throws {
        let flow = Forwarder()
        let other = Forwarder()
        let old = try XCTUnwrap(flow.offer(at: 0))
        let current = try XCTUnwrap(flow.offer(at: 0))
        let foreign = try XCTUnwrap(other.offer(at: 0))

        XCTAssertFalse(flow.confirm(old, at: 0))
        XCTAssertFalse(flow.confirm(foreign, at: 0))
        XCTAssertTrue(flow.confirm(current, at: 9))
        XCTAssertFalse(flow.confirm(current, at: 9))
        XCTAssertNil(flow.offer(at: 9))
    }

    func testOfferExpiresAtTenTicksAndRevocationInvalidatesPendingOffer() throws {
        let flow = Forwarder()
        let expired = try XCTUnwrap(flow.offer(at: 0))
        XCTAssertFalse(flow.confirm(expired, at: 10))
        let pending = try XCTUnwrap(flow.offer(at: 10))
        flow.revoke()
        XCTAssertFalse(flow.confirm(pending, at: 10))
    }

    func testStartRequiresPairingAndSelectionAndRevokeClearsBoth() throws {
        let flow = Forwarder()
        flow.select([.alpha])
        XCTAssertFalse(flow.start())
        XCTAssertEqual(flow.observe(.banner(.alpha), at: 0), .inactive)

        let first = try XCTUnwrap(flow.offer(at: 0))
        XCTAssertTrue(flow.confirm(first, at: 0))
        XCTAssertTrue(flow.start())
        XCTAssertEqual(flow.observe(.banner(.alpha), at: 0), .queued)
        flow.revoke()
        XCTAssertNil(flow.next(at: 0))

        let second = try XCTUnwrap(flow.offer(at: 0))
        XCTAssertTrue(flow.confirm(second, at: 0))
        XCTAssertFalse(flow.start())
        flow.select([.alpha])
        XCTAssertTrue(flow.start())
        XCTAssertEqual(flow.observe(.banner(.alpha), at: 0), .queued)
    }

    func testBadgeOnlyTriggersOnIncreaseFromLatestCount() throws {
        let flow = try running()
        XCTAssertEqual(flow.observe(.badge(.alpha, count: .max), at: 0), .baseline)
        XCTAssertEqual(flow.observe(.badge(.alpha, count: .max), at: 0), .unchanged)
        XCTAssertEqual(flow.observe(.badge(.alpha, count: 0), at: 0), .unchanged)
        XCTAssertEqual(flow.observe(.badge(.beta, count: 1), at: 0), .baseline)
        XCTAssertEqual(flow.observe(.badge(.alpha, count: 1), at: 0), .queued)
        XCTAssertEqual(flow.next(at: 0)?.source, .alpha)
        XCTAssertNil(flow.next(at: 0))
    }

    func testDeduplicationSpansSignalTypesAndDequeueWithoutExtendingWindow() throws {
        let flow = try running()
        XCTAssertEqual(flow.observe(.badge(.alpha, count: 0), at: 0), .baseline)
        XCTAssertEqual(flow.observe(.banner(.alpha), at: 0), .queued)
        XCTAssertEqual(flow.next(at: 0)?.source, .alpha)
        XCTAssertEqual(flow.observe(.banner(.beta), at: 0), .queued)
        XCTAssertEqual(flow.observe(.badge(.alpha, count: 1), at: 2), .duplicate)
        XCTAssertEqual(flow.observe(.banner(.alpha), at: 3), .queued)
    }

    func testFullQueueAllowsRetryAfterFirstItemIsRemoved() throws {
        let flow = try running()
        XCTAssertEqual(flow.observe(.banner(.alpha), at: 0), .queued)
        XCTAssertEqual(flow.observe(.banner(.beta), at: 1), .queued)
        XCTAssertEqual(flow.observe(.banner(.alpha), at: 3), .queued)
        XCTAssertEqual(flow.observe(.banner(.beta), at: 4), .full)
        XCTAssertEqual(flow.next(at: 4)?.source, .alpha)
        XCTAssertEqual(flow.observe(.banner(.beta), at: 4), .queued)
        XCTAssertEqual(flow.next(at: 4)?.source, .beta)
        XCTAssertEqual(flow.next(at: 4)?.source, .alpha)
        XCTAssertEqual(flow.next(at: 4)?.source, .beta)
        XCTAssertNil(flow.next(at: 4))
    }

    func testExpiredItemsFreeCapacityAndAreSkippedAtTwelveTicks() throws {
        let flow = try running()
        XCTAssertEqual(flow.observe(.banner(.alpha), at: 0), .queued)
        XCTAssertEqual(flow.observe(.banner(.beta), at: 1), .queued)
        XCTAssertEqual(flow.observe(.banner(.alpha), at: 3), .queued)
        XCTAssertEqual(flow.observe(.banner(.beta), at: 12), .queued)
        XCTAssertEqual(flow.next(at: 12)?.source, .beta)
        XCTAssertEqual(flow.next(at: 15)?.source, .beta)
        XCTAssertNil(flow.next(at: 15))
    }

    func testDeselectingOneSourceRemovesOnlyItsQueueAndHistory() throws {
        let flow = try running()
        XCTAssertEqual(flow.observe(.badge(.alpha, count: 0), at: 0), .baseline)
        XCTAssertEqual(flow.observe(.banner(.alpha), at: 0), .queued)
        XCTAssertEqual(flow.observe(.banner(.beta), at: 0), .queued)
        flow.select([.beta])
        XCTAssertEqual(flow.observe(.banner(.alpha), at: 1), .filtered)
        XCTAssertEqual(flow.next(at: 1)?.source, .beta)
        XCTAssertNil(flow.next(at: 1))

        flow.select([.alpha, .beta])
        XCTAssertEqual(flow.observe(.badge(.alpha, count: 1), at: 1), .baseline)
        XCTAssertEqual(flow.observe(.banner(.alpha), at: 1), .queued)
        XCTAssertEqual(flow.observe(.banner(.beta), at: 1), .duplicate)
    }

    func testPauseClearsQueueAndHistoryAndEmptySelectionNeedsRestart() throws {
        let flow = try running([.alpha])
        XCTAssertEqual(flow.observe(.badge(.alpha, count: 0), at: 0), .baseline)
        XCTAssertEqual(flow.observe(.banner(.alpha), at: 0), .queued)
        flow.pause()
        XCTAssertEqual(flow.observe(.banner(.alpha), at: 1), .inactive)
        XCTAssertTrue(flow.start())
        XCTAssertNil(flow.next(at: 1))
        XCTAssertEqual(flow.observe(.badge(.alpha, count: 1), at: 1), .baseline)
        XCTAssertEqual(flow.observe(.banner(.alpha), at: 1), .queued)

        flow.select([])
        XCTAssertFalse(flow.start())
        flow.select([.alpha])
        XCTAssertEqual(flow.observe(.banner(.alpha), at: 1), .inactive)
        XCTAssertTrue(flow.start())
        XCTAssertNil(flow.next(at: 1))
    }

    func testTimeCannotMoveBackwardsAcrossOperations() throws {
        let flow = Forwarder()
        let offer = try XCTUnwrap(flow.offer(at: 3))
        XCTAssertNil(flow.offer(at: 2))
        XCTAssertFalse(flow.confirm(offer, at: 2))
        XCTAssertTrue(flow.confirm(offer, at: 4))
        flow.select([.alpha, .beta])
        XCTAssertTrue(flow.start())
        XCTAssertEqual(flow.observe(.banner(.alpha), at: 3), .invalidTime)
        XCTAssertEqual(flow.observe(.banner(.alpha), at: 5), .queued)
        XCTAssertNil(flow.next(at: 4))
        XCTAssertEqual(flow.next(at: 6)?.source, .alpha)
        XCTAssertEqual(flow.observe(.banner(.beta), at: 5), .invalidTime)
    }

    func testTimeWindowsAtUInt64Limit() throws {
        let flow = Forwarder()
        let offer = try XCTUnwrap(flow.offer(at: .max - 9))
        XCTAssertTrue(flow.confirm(offer, at: .max))

        let active = try running()
        XCTAssertEqual(active.observe(.banner(.alpha), at: .max - 12), .queued)
        XCTAssertEqual(active.observe(.banner(.beta), at: .max - 2), .queued)
        XCTAssertEqual(active.observe(.banner(.beta), at: .max), .duplicate)
        XCTAssertEqual(active.next(at: .max)?.source, .beta)
        XCTAssertNil(active.next(at: .max))
        XCTAssertEqual(active.observe(.banner(.alpha), at: 0), .invalidTime)
    }

    func testConfirmationDoesNotStartForwarding() throws {
        let flow = Forwarder()
        flow.select([.alpha])
        let offer = try XCTUnwrap(flow.offer(at: 0))
        XCTAssertTrue(flow.confirm(offer, at: 1))
        XCTAssertEqual(flow.observe(.banner(.alpha), at: 2), .inactive)
        XCTAssertTrue(flow.start())
        XCTAssertNil(flow.next(at: 3))
    }

    func testRevocationTakesEffectForAllReferences() throws {
        let producer = try running()
        let consumer = producer
        XCTAssertEqual(producer.observe(.banner(.alpha), at: 8), .queued)
        producer.revoke()
        XCTAssertNil(consumer.next(at: 8))
        XCTAssertFalse(consumer.start())
    }

    func testReminderOnlyCarriesTheSource() throws {
        let flow = try running()
        XCTAssertEqual(flow.observe(.badge(.alpha, count: 2), at: 0), .baseline)
        XCTAssertEqual(flow.observe(.badge(.alpha, count: 5), at: 1), .queued)
        let result = try XCTUnwrap(flow.next(at: 1))
        XCTAssertEqual(result.source, .alpha)
        XCTAssertEqual(Mirror(reflecting: result).children.compactMap { $0.label }, ["source"])
    }

    func testFullQueueUpdatesBadgeBaselineWithoutOpeningAnotherWindow() throws {
        let flow = try running()
        XCTAssertEqual(flow.observe(.badge(.beta, count: 2), at: 0), .baseline)
        for step: UInt64 in [0, 3, 6] {
            XCTAssertEqual(flow.observe(.banner(.alpha), at: step), .queued)
        }
        XCTAssertEqual(flow.observe(.badge(.beta, count: 3), at: 6), .full)
        XCTAssertEqual(flow.next(at: 6)?.source, .alpha)
        XCTAssertEqual(flow.observe(.badge(.beta, count: 3), at: 6), .unchanged)
        XCTAssertEqual(flow.observe(.badge(.beta, count: 4), at: 6), .queued)
    }
}
