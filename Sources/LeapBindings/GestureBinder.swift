import Foundation
import LeapGestures

/// The result of dispatching one gesture event against a binding.
public struct BindingOutcome: Sendable {
    public let binding: GestureBinding
    public let error: Error?
    public var ran: Bool { error == nil }
}

/// Routes gesture events to actions. Reusable by any consumer (the CLI and the
/// menu-bar app both drive this).
public struct GestureBinder: Sendable {
    public var bindings: [GestureBinding]
    public var runner: ActionRunner

    public init(bindings: [GestureBinding], runner: ActionRunner = ActionRunner()) {
        self.bindings = bindings
        self.runner = runner
    }

    /// Run every binding that matches `event`; returns one outcome per match.
    @discardableResult
    public func handle(_ event: GestureEvent) -> [BindingOutcome] {
        bindings.filter { $0.matches(event) }.map { binding in
            do {
                try runner.run(binding.action)
                return BindingOutcome(binding: binding, error: nil)
            } catch {
                return BindingOutcome(binding: binding, error: error)
            }
        }
    }
}
