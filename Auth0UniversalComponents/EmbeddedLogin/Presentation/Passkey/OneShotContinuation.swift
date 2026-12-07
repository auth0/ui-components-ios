/// A continuation that is resumed once, whichever comes first: the answer, a cancel, or the owner going away. Later
/// resumes are ignored, so a late callback can't crash or answer twice.
@MainActor
final class OneShotContinuation<Value> {
    private var continuation: CheckedContinuation<Value, Never>?
    /// What it returns if it is dropped without an answer.
    private let fallback: Value

    init(_ continuation: CheckedContinuation<Value, Never>, fallback: Value) {
        self.continuation = continuation
        self.fallback = fallback
    }

    var isPending: Bool { continuation != nil }

    /// Returns whether this was the first resume.
    @discardableResult
    func resume(returning value: Value) -> Bool {
        guard let continuation else { return false }
        self.continuation = nil
        continuation.resume(returning: value)
        return true
    }

    deinit {
        continuation?.resume(returning: fallback)
    }
}
