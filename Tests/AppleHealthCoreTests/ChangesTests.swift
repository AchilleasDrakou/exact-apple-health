import Foundation
import Testing

@testable import AppleHealthCore

private func noted(_ number: Int, _ length: Int) -> AHRow {
  var row = sample(number, october(12) + Double(number) * 1000, value: 1)
  row.metadata = [AHMetadata(key: "note", value: String(repeating: "n", count: length))]
  return row
}

@Suite struct ChangesTests {
  // Fails if an oversize page is cut in place, which moves the anchor past rows never sent.
  @Test func anOversizePageIsReadAgainFromTheSameAnchor() async throws {
    let store = FakeStore()
    store.change("steps", (0..<120).map { .added(noted($0, 8_000)) })
    let health = makeHealth(store)
    var seen: [String] = []
    var after: String?
    var limits: [[Int]] = []
    var more = true
    while more, limits.count < 10 {
      store.forget()
      let page = try await health.changes(
        AHChangesQuery(type: "steps", after: after, metadata: true))
      let calls = store.deltaCalls
      #expect(Set(calls.map(\.anchor)).count == 1)
      limits.append(calls.map(\.limit))
      seen += page.samples.map(\.id)
      after = page.next
      more = page.more
    }
    #expect(limits == [[100, 50], [100, 50], [100]])
    #expect(seen == (0..<120).map { uuid($0).uuidString })
  }

  @Test func oneRowOverTheBudgetIsStillReturned() async throws {
    let store = FakeStore()
    store.change("steps", [.added(noted(1, 600_000))])
    let page = try await makeHealth(store).changes(
      AHChangesQuery(type: "steps", metadata: true))
    #expect(page.samples.count == 1)
  }

  // Fails if the start is taken from the second call instead of the cursor.
  @Test func startIsRememberedInTheCursor() async throws {
    let store = FakeStore()
    store.change(
      "steps",
      [.added(sample(1, october(10))), .added(sample(2, october(12, 1)))])
    let health = makeHealth(store)
    let first = try await health.changes(AHChangesQuery(type: "steps", start: october(12)))
    #expect(first.samples.map(\.id) == [uuid(2).uuidString])
    store.change("steps", [.added(sample(3, october(9))), .added(sample(4, october(13)))])
    let second = try await health.changes(AHChangesQuery(type: "steps", after: first.next))
    #expect(second.samples.map(\.id) == [uuid(4).uuidString])
    #expect(store.deltaCalls.map(\.filter.start) == [instant(october(12)), instant(october(12))])
    #expect(store.deltaCalls.map(\.filter.match) == [.overlaps, .overlaps])
  }

  @Test func workoutChangesAreTheOnesThatStartLater() async throws {
    let store = FakeStore()
    let health = makeHealth(store)
    _ = try await health.changes(AHChangesQuery(type: "workouts", start: october(12)))
    #expect(store.deltaCalls.map(\.filter.match) == [.starts])
  }

  @Test func startAndAfterTogetherAreInvalid() async throws {
    let health = makeHealth(FakeStore())
    let first = try await health.changes(AHChangesQuery(type: "steps"))
    let word = await failureWord {
      try await health.changes(
        AHChangesQuery(type: "steps", after: first.next, start: october(12)))
    }
    #expect(word == .invalid)
  }

  // Fails if `more` counts samples only.
  @Test func moreCountsDeletionsToo() async throws {
    let store = FakeStore()
    store.change(
      "steps",
      [.added(sample(1, october(12))), .deleted(uuid(77)), .added(sample(2, october(12, 1)))])
    let health = makeHealth(store)
    let first = try await health.changes(AHChangesQuery(type: "steps", limit: 2))
    #expect(first.samples.count == 1)
    #expect(first.deleted == [uuid(77).uuidString])
    #expect(first.more)
    let second = try await health.changes(
      AHChangesQuery(type: "steps", after: first.next, limit: 2))
    #expect(second.samples.map(\.id) == [uuid(2).uuidString])
    #expect(second.deleted.isEmpty)
    #expect(!second.more)
    #expect(second.type == "steps")
    #expect(second.unit == "count")
  }

  @Test func limitsAreClamped() async throws {
    let store = FakeStore()
    let health = makeHealth(store)
    for limit in [nil, 0, 10_000] as [Double?] {
      _ = try await health.changes(AHChangesQuery(type: "steps", limit: limit))
    }
    #expect(store.deltaCalls.map(\.limit) == [100, 1, 500])
  }

  // Fails if mapping throws on a number this version does not know, which would stop sync for good.
  @Test func unknownValuesStillMapAndTheAnchorMovesOn() async throws {
    let store = FakeStore()
    var workout = workoutRow(1, october(12), activity: 81)
    workout.workout?.events = [
      AHWorkoutFacts.Event(type: 99, start: instant(october(12)), end: instant(october(12))),
      AHWorkoutFacts.Event(type: 1, start: instant(october(12)), end: instant(october(12))),
    ]
    store.change("workouts", [.added(workout)])
    store.change("sleep", [.added(sample(2, october(12), october(12, 1)))])
    let health = makeHealth(store)

    let workouts = try await health.changes(AHChangesQuery(type: "workouts"))
    let found = try #require(workouts.workouts.first)
    #expect(found.activity == "other")
    #expect(found.apple.activityType == "81")
    #expect(found.events.map(\.type) == ["pause"])
    #expect(workouts.samples.isEmpty)
    let later = try await health.changes(
      AHChangesQuery(type: "workouts", after: workouts.next))
    #expect(later.workouts.isEmpty)

    let sleep = try await health.changes(AHChangesQuery(type: "sleep"))
    #expect(sleep.samples.count == 1)
    #expect(sleep.samples.first?.category == nil)
  }

  @Test func aCursorThatCannotBeUsedIsStale() async throws {
    let store = FakeStore()
    let health = makeHealth(store)
    let first = try await health.changes(AHChangesQuery(type: "steps"))
    let otherType = await failureWord {
      try await health.changes(AHChangesQuery(type: "distance", after: first.next))
    }
    #expect(otherType == .cursorStale)
    for after in ["", "garbage", "YWJj"] {
      let word = await failureWord {
        try await health.changes(AHChangesQuery(type: "steps", after: after))
      }
      #expect(word == .cursorStale, "\(after)")
    }
    store.with { $0.refusesAnchor = true }
    let refused = await failureWord {
      try await health.changes(AHChangesQuery(type: "steps", after: first.next))
    }
    #expect(refused == .cursorStale)
  }
}
