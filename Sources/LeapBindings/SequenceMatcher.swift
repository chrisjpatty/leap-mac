import Foundation
import LeapGestures

/// Recognizes ordered gesture chains. Feed it gesture events (with a monotonic
/// `now`, in seconds) via `process`, and call `flush` regularly (e.g. once per
/// tracking frame) so time-based decisions resolve even when no gesture occurs.
///
/// Rules:
/// - Each step must follow the previous within the step timeout, else progress resets.
/// - A foreign gesture breaks an in-progress chain (but can restart one whose first
///   step it matches).
/// - When several chains complete on one event, the longest wins.
/// - Prefix handling: if a completed chain (e.g. `swipe-left`) is also the prefix of
///   another chain still in progress (e.g. `swipe-left → pinch`), firing is deferred
///   until either the longer chain completes or the timeout elapses — so both can coexist.
public final class SequenceMatcher {
    public var sequences: [GestureSequence]
    public var defaultStepTimeout: Double

    private struct Progress { var index: Int; var lastTime: TimeInterval }
    private var progress: [UUID: Progress] = [:]
    private var pending: (sequence: GestureSequence, deadline: TimeInterval)?

    public init(sequences: [GestureSequence] = [], defaultStepTimeout: Double = 1.5) {
        self.sequences = sequences
        self.defaultStepTimeout = defaultStepTimeout
    }

    public func reset() {
        progress.removeAll()
        pending = nil
    }

    private func timeout(_ s: GestureSequence) -> Double { s.stepTimeout ?? defaultStepTimeout }

    private func expireStale(now: TimeInterval) {
        for (id, p) in progress {
            guard let s = sequences.first(where: { $0.id == id }) else { progress[id] = nil; continue }
            if now - p.lastTime > timeout(s) { progress[id] = nil }
        }
    }

    /// Process one gesture event. Returns the sequence(s) that fired now (usually
    /// zero or one).
    public func process(_ event: GestureEvent, now: TimeInterval) -> [GestureSequence] {
        expireStale(now: now)

        var completed: [GestureSequence] = []
        for seq in sequences where seq.enabled && !seq.steps.isEmpty {
            var p = progress[seq.id] ?? Progress(index: 0, lastTime: now)

            if p.index < seq.steps.count, seq.steps[p.index].matches(event) {
                p.index += 1
                p.lastTime = now
            } else if seq.steps[0].matches(event) {
                p.index = 1
                p.lastTime = now
            } else {
                if p.index > 0 { progress[seq.id] = nil } // foreign gesture breaks the chain
                continue
            }

            if p.index >= seq.steps.count {
                completed.append(seq)
                progress[seq.id] = nil
            } else {
                progress[seq.id] = p
            }
        }

        // Precedence: the longest chain wins (a multi-gesture sequence beats a
        // single gesture that is its prefix); among equal-length matches, the one
        // earliest in the user's list wins (`completed` is in list order, and
        // max(by:) keeps the first of equal maxima). So order specific rules above
        // general ones — e.g. "2-finger swipe-up" above "any swipe-up".
        guard let winner = completed.max(by: { $0.steps.count < $1.steps.count }) else { return [] }

        // Defer if a longer chain that this one prefixes is still progressing.
        let extendable = sequences.contains { other in
            other.id != winner.id && other.enabled &&
            other.steps.count > winner.steps.count &&
            (progress[other.id]?.index ?? 0) > 0 &&
            Array(other.steps.prefix(winner.steps.count)) == winner.steps
        }
        if extendable {
            pending = (winner, now + timeout(winner))
            return []
        }

        reset()
        return [winner]
    }

    /// Advance time. Fires a deferred (prefix) match once its window elapses.
    public func flush(now: TimeInterval) -> [GestureSequence] {
        expireStale(now: now)
        if let pending, now >= pending.deadline {
            let seq = pending.sequence
            reset()
            return [seq]
        }
        return []
    }
}
