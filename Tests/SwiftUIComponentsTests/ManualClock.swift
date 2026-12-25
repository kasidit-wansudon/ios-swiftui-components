import Foundation

/// A clock that moves only when a test says so.
final class ManualClock: Clock, @unchecked Sendable {
    struct Instant: InstantProtocol {
        var offset: Duration = .zero
        func advanced(by duration: Duration) -> Instant { Instant(offset: offset + duration) }
        func duration(to other: Instant) -> Duration { other.offset - offset }
        static func < (a: Instant, b: Instant) -> Bool { a.offset < b.offset }
    }

    private let lock = NSLock()
    private var time = Instant()
    private var sleepers: [UUID: (until: Instant, wake: CheckedContinuation<Void, any Error>)] = [:]

    var now: Instant { lock.withLock { time } }
    var minimumResolution: Duration { .zero }

    func sleep(until deadline: Instant, tolerance: Duration?) async throws {
        let id = UUID()
        try await withTaskCancellationHandler {
            try await withCheckedThrowingContinuation { wake in
                let result: Result<Void, any Error>? = lock.withLock {
                    if Task.isCancelled { return .failure(CancellationError()) }
                    if deadline <= time { return .success(()) }
                    sleepers[id] = (deadline, wake)
                    return nil
                }
                if let result { wake.resume(with: result) }
            }
        } onCancel: {
            lock.withLock { sleepers.removeValue(forKey: id) }?.wake.resume(throwing: CancellationError())
        }
    }

    @MainActor func advance(_ seconds: Double) async {
        await settle()
        let due = lock.withLock {
            time = time.advanced(by: .milliseconds(Int((seconds * 1000).rounded())))   // 3.9 + 0.1 has to be 4
            let due = sleepers.filter { $0.value.until <= time }
            due.keys.forEach { sleepers[$0] = nil }
            return due.values.sorted { $0.until < $1.until }
        }
        due.forEach { $0.wake.resume() }
        await settle()
    }
}

/// Lets everything run that can run without the time going on.
@MainActor func settle() async {
    for _ in 0..<200 { await Task.yield() }
}

/// An answer that arrives when the test wants it to.
@MainActor final class Reply<Value: Sendable> {
    private var waiting: [CheckedContinuation<Value, Never>] = []
    private(set) var asked = 0

    func get() async -> Value {
        asked += 1
        return await withCheckedContinuation { waiting.append($0) }
    }
    func answer(_ value: Value) async {
        let asking = waiting   // all of them: a question too many should fail a test, not let it wait forever
        waiting = []
        asking.forEach { $0.resume(returning: value) }
        await settle()
    }
}

/// Work whose result is looked at and not waited for: a check that never ends fails its test instead of stopping it.
@MainActor final class Outcome<Value: Sendable> {
    private(set) var value: Value?
    init(_ work: @escaping @MainActor () async -> Value) { Task { value = await work() } }

    static func of(_ work: @escaping @MainActor () async -> Value) async -> Value? {
        let outcome = Outcome(work)
        await settle()
        return outcome.value
    }
}
