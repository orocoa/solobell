/// Two fictional sources. There is no field for an account, title or message.
public enum Source: Hashable, Sendable {
    case alpha
    case beta
}

/// Inputs exist only in memory. A badge value is local evidence, never output.
public enum Signal: Sendable {
    case banner(Source)
    case badge(Source, count: UInt)
}

/// The complete output of the example. The consumer decides how to display it.
public struct Reminder: Equatable, Sendable {
    public let source: Source
}

public enum Decision: Equatable, Sendable {
    case inactive, filtered, baseline, unchanged, duplicate, full, queued, invalidTime
}

/// Object identity models one outstanding request inside this process.
/// Real device authentication is outside the scope of this example.
public final class Offer: Sendable {
    fileprivate init() {}
}

/// Call from a single serial context. References share revocation and queue state.
/// All timed calls use one nondecreasing logical clock, starting anywhere.
public final class Forwarder {
    private enum Policy {
        static let offerLifetime: UInt64 = 10
        static let reminderLifetime: UInt64 = 12
        static let quietWindow: UInt64 = 3
        static let capacity = 3
    }

    private enum Link {
        case idle
        case waiting(Offer, since: UInt64)
        case paired
        case running
    }

    private struct Pending {
        let source: Source
        let created: UInt64
    }

    private var link = Link.idle
    private var allowed: Set<Source> = []
    private var badges: [Source: UInt] = [:]
    private var accepted: [Source: UInt64] = [:]
    private var pending: [Pending] = []
    private var clock: UInt64 = 0

    public init() {}

    /// Subtract only after checking monotonicity, so even the final tick is valid.
    private func advance(to tick: UInt64) -> Bool {
        guard tick >= clock else { return false }
        clock = tick
        if case let .waiting(_, since) = link, tick - since >= Policy.offerLifetime {
            link = .idle
        }
        pending.removeAll { tick - $0.created >= Policy.reminderLifetime }
        return true
    }

    /// A new offer replaces an unconfirmed offer. A live link must first be revoked.
    public func offer(at tick: UInt64) -> Offer? {
        guard advance(to: tick) else { return nil }
        switch link {
        case .paired, .running:
            return nil
        case .idle, .waiting:
            let request = Offer()
            link = .waiting(request, since: tick)
            return request
        }
    }

    /// Confirmation alone never starts forwarding.
    public func confirm(_ request: Offer, at tick: UInt64) -> Bool {
        guard advance(to: tick), case let .waiting(current, _) = link,
              request === current else { return false }
        link = .paired
        return true
    }

    /// Removing a source also removes its queued work and local observation history.
    public func select(_ sources: Set<Source>) {
        allowed = sources
        badges = badges.filter { sources.contains($0.key) }
        accepted = accepted.filter { sources.contains($0.key) }
        pending.removeAll { !sources.contains($0.source) }
        if sources.isEmpty { pause() }
    }

    @discardableResult
    public func start() -> Bool {
        guard !allowed.isEmpty else { return false }
        switch link {
        case .paired, .running:
            link = .running
            return true
        case .idle, .waiting:
            return false
        }
    }

    /// Stop controls are immediate. They never depend on a clock value.
    public func pause() {
        if case .running = link { link = .paired }
        pending.removeAll()
        badges.removeAll()
        accepted.removeAll()
    }

    public func revoke() {
        pause()
        allowed.removeAll()
        link = .idle
    }

    /// A banner and a rising badge use the same per-source suppression window.
    /// Only successful enqueueing starts that window.
    public func observe(_ signal: Signal, at tick: UInt64) -> Decision {
        guard advance(to: tick) else { return .invalidTime }
        guard case .running = link else { return .inactive }

        let source: Source
        switch signal {
        case .banner(let app), .badge(let app, _):
            source = app
        }
        guard allowed.contains(source) else { return .filtered }
        if case let .badge(_, count) = signal {
            let previous = badges.updateValue(count, forKey: source)
            guard let previous else { return .baseline }
            guard count > previous else { return .unchanged }
        }

        if let last = accepted[source], tick - last < Policy.quietWindow { return .duplicate }
        guard pending.count < Policy.capacity else { return .full }
        pending.append(Pending(source: source, created: tick))
        accepted[source] = tick
        return .queued
    }

    /// Take one fresh reminder. This does not imply delivery to any device.
    public func next(at tick: UInt64) -> Reminder? {
        guard advance(to: tick), case .running = link, !pending.isEmpty else { return nil }
        return Reminder(source: pending.removeFirst().source)
    }
}
