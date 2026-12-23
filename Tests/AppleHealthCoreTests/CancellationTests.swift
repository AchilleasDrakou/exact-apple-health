import Foundation
import Testing

@testable import AppleHealthCore

private typealias Call = @Sendable (AppleHealth) async throws -> Void

/// Each call with the store operation it is waiting on when it is let go.
private let calls: [(operation: String, run: Call)] = [
  (
    "asks",
    { _ = try await $0.samples(AHSamplesQuery(type: "steps")) }
  ),
  (
    "request",
    { _ = try await $0.request(read: ["steps"], write: []) }
  ),
  (
    "totals",
    { health in
      _ = try await health.statistics(
        AHStatisticsQuery(type: "steps", range: AHRange(date: "2026-10-12")))
    }
  ),
  (
    "rows",
    { _ = try await $0.samples(AHSamplesQuery(type: "steps")) }
  ),
  (
    "rows",
    { _ = try await $0.sleep(AHSleepQuery(range: AHRange(date: "2026-10-12"))) }
  ),
  (
    "delta",
    { _ = try await $0.changes(AHChangesQuery(type: "steps")) }
  ),
  (
    "routeParts",
    { _ = try await $0.route(id: uuid(1).uuidString, limit: nil, after: nil) }
  ),
  (
    "rings",
    { _ = try await $0.rings(from: "2026-10-12", to: "2026-10-12") }
  ),
  (
    "save",
    { health in
      _ = try await health.save([
        AHSampleInit(type: "steps", start: october(12), value: 1, unit: "count")
      ])
    }
  ),
  (
    "saveWorkout",
    { health in
      _ = try await health.saveWorkout(
        AHWorkoutInit(activity: "yoga", start: october(12), end: october(12, 1)))
    }
  ),
  (
    "delete",
    { _ = try await $0.delete(type: "steps", ids: [uuid(1).uuidString]) }
  ),
]

private final class Heard: @unchecked Sendable {
  private let lock = NSLock()
  private var list: [String] = []

  var words: [String] {
    lock.lock()
    defer { lock.unlock() }
    return list
  }

  func add(_ word: String) {
    lock.lock()
    defer { lock.unlock() }
    list.append(word)
  }
}

@Suite struct CancellationTests {
  // Fails if a `CancellationError` from the store reaches the caller unwrapped or as `failed`.
  @Test func aCallLetGoFailsWithCancelled() async {
    for call in calls {
      let store = FakeStore()
      store.with { $0.hangsOn = call.operation }
      let health = makeHealth(store)
      let task = Task { await failureWord { try await call.run(health) } }
      let reached = await eventually { store.log.contains(call.operation) }
      #expect(reached, "\(call.operation)")
      task.cancel()
      let word = await task.value
      #expect(word == .cancelled, "\(call.operation)")
    }
  }

  @Test func storeFailuresKeepTheirWordAndOthersAreFailed() async {
    let errors: [(any Error & Sendable, AHFailure.Word)] = [
      (AHFailure(.locked), .locked),
      (AHFailure(.restricted), .restricted),
      (CancellationError(), .cancelled),
      (URLError(.badURL), .failed),
    ]
    for (error, expected) in errors {
      for call in calls {
        let store = FakeStore()
        store.with { $0.error = error }
        let word = await failureWord { try await call.run(makeHealth(store)) }
        #expect(word == expected, "\(call.operation)")
      }
    }
  }

  // Fails if a read by HealthKit's identifier is never told of a change.
  @Test func watchingTakesHealthKitIdentifiers() async {
    let store = FakeStore()
    let health = makeHealth(store)
    let task = Task {
      for await _ in health.watch(["HKQuantityTypeIdentifierHeartRate"]) {}
    }
    let observing = await eventually { store.with { $0.observers.count } == 1 }
    #expect(observing)
    let types = store.with { $0.observers.map { $0.type } }
    #expect(types == ["heartRate"])
    task.cancel()
    await task.value
  }

  // Fails if the observers outlive the stream.
  @Test func watchingStopsWhenTheStreamIsLetGo() async {
    let store = FakeStore()
    let health = makeHealth(store)
    let heard = Heard()
    let task = Task {
      for await word in health.watch(["steps", "sleep", "nothing"]) { heard.add(word) }
    }
    let observing = await eventually { store.with { $0.observers.count } == 2 }
    #expect(observing)
    let observers = store.with { $0.observers }
    #expect(Set(observers.map { $0.type }) == ["steps", "sleep"])
    observers.first { $0.type == "sleep" }?.changed()
    let told = await eventually { !heard.words.isEmpty }
    #expect(told)
    #expect(heard.words == ["sleep"])
    task.cancel()
    await task.value
    let stopped = await eventually { store.with { $0.stopped } == 2 }
    #expect(stopped)
  }
}
