import Foundation
import Testing

@testable import AppleHealthCore

private let base = 1_700_000_000_000.0
private let everything = AHRange(start: base - 1, end: base + 40_000_000_000)

private func workoutQuery(
  limit: Double? = nil, after: String? = nil, order: String? = nil
) -> AHWorkoutsQuery {
  AHWorkoutsQuery(range: everything, order: order, limit: limit, after: after)
}

private func stepQuery(
  limit: Double? = nil, after: String? = nil, order: String? = nil
) -> AHSamplesQuery {
  AHSamplesQuery(type: "steps", order: order, limit: limit, after: after)
}

/// a 10:00, b 10:05, c 10:05, d 10:09.
private func fourRows() -> [AHRow] {
  [(1, 0), (2, 5), (3, 5), (4, 9)].map { number, minute in
    sample(number, october(12, 10, minute), value: Double(number))
  }
}

@Suite struct PagingTests {
  // Fails if a page reads every workout and slices in memory.
  @Test func workoutPageAsksOnlyForItsLimit() async throws {
    let store = FakeStore()
    store.add("workouts", (0..<10_000).map { workoutRow($0, base + Double($0) * 3_600_000) })
    let health = makeHealth(store)
    var after: String?
    for number in 1...100 {
      store.forget()
      let page = try await health.workouts(workoutQuery(limit: 50, after: after))
      if number == 1 || number == 100 {
        let calls = store.rowsCalls
        #expect(!calls.isEmpty)
        for call in calls {
          let bounded = call.filter.at != nil || (call.limit.map { $0 <= 51 } ?? false)
          #expect(bounded, "page \(number) asked without a bound")
        }
        #expect(calls.reduce(0) { $0 + $1.returned } < 60, "page \(number)")
      }
      let first = (number - 1) * 50
      #expect(page.workouts.map(\.id) == (first..<first + 50).map { uuid($0).uuidString })
      after = page.next
    }
  }

  // Fails if the cursor holds only a start time, or rows that share a start are cut by the limit.
  @Test func workoutPagesCoverEveryRowOnce() async throws {
    let store = FakeStore()
    // Added out of id order, so that only the package's own ordering can page through the ties.
    let numbers = (0..<23).map { ($0 * 7) % 23 }
    store.add("workouts", numbers.map { workoutRow($0, base + Double($0 / 4) * 60_000) })
    let health = makeHealth(store)
    for order in ["oldest", "newest"] {
      let ascending = (0..<23).map { uuid($0).uuidString }
      let expected: [String] = order == "oldest" ? ascending : ascending.reversed()
      for limit in [1, 2, 3, 4, 5, 7, 23] {
        var seen: [String] = []
        var after: String?
        var pages = 0
        repeat {
          let page = try await health.workouts(
            workoutQuery(limit: Double(limit), after: after, order: order))
          seen += page.workouts.map(\.id)
          after = page.next
          pages += 1
        } while after != nil && pages < 40
        #expect(seen == expected, "\(order), limit \(limit)")
      }
    }
  }

  // Fails if a null cursor is refused as stale instead of meaning the first page.
  @Test func afterNullIsFirstPage() async throws {
    let store = FakeStore()
    store.add("steps", fourRows())
    store.add("workouts", [workoutRow(1, base), workoutRow(2, base + 1000)])
    let health = makeHealth(store)
    let none: String? = nil
    let samples = try await health.samples(stepQuery(limit: 2, after: none))
    #expect(samples.samples.map(\.id) == [uuid(1).uuidString, uuid(2).uuidString])
    let workouts = try await health.workouts(workoutQuery(limit: 1, after: none))
    #expect(workouts.workouts.map(\.id) == [uuid(1).uuidString])
  }

  // Fails if any paged call needs `after` to be passed, or treats its default as a damaged cursor.
  @Test func afterAbsentIsFirstPage() async throws {
    let store = FakeStore()
    store.add("steps", fourRows())
    store.add("workouts", [workoutRow(1, base)])
    store.change("steps", [.added(fourRows()[0])])
    store.with { state in
      state.routes[uuid(1)] = [AHRoutePart(id: uuid(50), start: instant(base))]
      state.points[uuid(50)] = [AHPoint(at: instant(base), latitude: 1, longitude: 2)]
      state.series[uuid(2)] = AHSeriesSlice(
        start: instant(base), points: [AHSeriesPoint(atSeconds: 0, volts: nil, gap: false)])
    }
    let health = makeHealth(store)
    let samples = try await health.samples(AHSamplesQuery(type: "steps"))
    #expect(samples.samples.count == 4)
    let workouts = try await health.workouts(AHWorkoutsQuery(range: everything))
    #expect(workouts.workouts.count == 1)
    let changes = try await health.changes(AHChangesQuery(type: "steps"))
    #expect(changes.samples.count == 1)
    let route = try await health.route(id: uuid(1).uuidString, limit: nil, after: nil)
    #expect(route.points.count == 1)
    let series = try await health.series(
      type: "heartbeat", id: uuid(2).uuidString, limit: nil, after: nil)
    #expect(series.points.count == 1)
  }

  // Fails if the next page is found by looking the cursor's row up again.
  @Test func afterDeletedRowStillPages() async throws {
    let store = FakeStore()
    store.add("steps", fourRows())
    let health = makeHealth(store)
    let first = try await health.samples(stepQuery(limit: 2))
    #expect(first.samples.map(\.id) == [uuid(1).uuidString, uuid(2).uuidString])
    let next = try #require(first.next)
    store.remove("steps", uuid(2))
    let second = try await health.samples(stepQuery(limit: 2, after: next))
    #expect(second.samples.map(\.id) == [uuid(3).uuidString, uuid(4).uuidString])
    #expect(second.next == nil)
  }

  // Fails if a cursor is decoded without checking what it was made for, or a decoding error escapes.
  @Test func afterStaleIsTyped() async throws {
    let store = FakeStore()
    store.add("steps", fourRows())
    store.add("distance", fourRows())
    store.add("workouts", [workoutRow(1, base), workoutRow(2, base + 1000)])
    store.change("steps", fourRows().map { .added($0) })
    let health = makeHealth(store)
    let samplePage = try await health.samples(stepQuery(limit: 1))
    let samplesNext = try #require(samplePage.next)
    let workoutPage = try await health.workouts(workoutQuery(limit: 1))
    let workoutsNext = try #require(workoutPage.next)
    let changesNext = try await health.changes(AHChangesQuery(type: "steps", limit: 1)).next

    var cases: [(String, AHSamplesQuery)] = [
      ("empty", stepQuery(after: "")),
      ("garbage", stepQuery(after: "!!not a cursor!!")),
      ("base64 of other text", stepQuery(after: "YWJj")),
      ("cut short", stepQuery(after: String(samplesNext.dropLast(5)))),
      ("other order", stepQuery(after: samplesNext, order: "newest")),
      ("from workouts", stepQuery(after: workoutsNext)),
      ("from changes", stepQuery(after: changesNext)),
    ]
    cases.append(("other type", AHSamplesQuery(type: "distance", after: samplesNext)))
    for (name, query) in cases {
      let word = await failureWord { try await health.samples(query) }
      #expect(word == .cursorStale, "\(name)")
    }
    for after in [samplesNext, changesNext, ""] {
      let word = await failureWord { try await health.workouts(workoutQuery(after: after)) }
      #expect(word == .cursorStale)
    }
    for after in [samplesNext, workoutsNext, ""] {
      let word = await failureWord {
        try await health.changes(AHChangesQuery(type: "steps", after: after))
      }
      #expect(word == .cursorStale)
    }
  }

  @Test func limitsAreClampedAndDefaulted() async throws {
    let store = FakeStore()
    store.add("steps", (0..<1_200).map { sample($0, base + Double($0) * 1000, value: 1) })
    store.add("workouts", (0..<600).map { workoutRow($0, base + Double($0) * 1000) })
    let health = makeHealth(store)
    let asked: [(Double?, Int)] = [
      (nil, 100), (0, 1), (-5, 1), (2.9, 2), (1000, 1000), (1_000_000_000, 1000),
    ]
    for (limit, count) in asked {
      let page = try await health.samples(stepQuery(limit: limit))
      #expect(page.samples.count == count, "limit \(String(describing: limit))")
    }
    let defaulted = try await health.workouts(workoutQuery())
    #expect(defaulted.workouts.count == 50)
    let most = try await health.workouts(workoutQuery(limit: 10_000))
    #expect(most.workouts.count == 500)
    for limit in [Double.nan, .infinity] {
      let word = await failureWord { try await health.samples(stepQuery(limit: limit)) }
      #expect(word == .invalid)
    }
  }

  @Test func rangeEdgesKeepWholeSamplesAndDropTouchingOnes() async throws {
    let store = FakeStore()
    store.add(
      "steps",
      [
        sample(1, october(12, 9), october(12, 10)),
        sample(2, october(12, 9), october(12, 10, 1)),
        sample(3, october(12, 10)),
        sample(4, october(12, 10, 59), october(12, 11, 30)),
        sample(5, october(12, 11), october(12, 11, 5)),
      ])
    let health = makeHealth(store)
    let page = try await health.samples(
      AHSamplesQuery(type: "steps", range: AHRange(start: october(12, 10), end: october(12, 11))))
    #expect(page.samples.map(\.id) == [2, 3, 4].map { uuid($0).uuidString })
    #expect(page.samples.first?.start == october(12, 9))
    #expect(page.samples.last?.end == october(12, 11, 30))
  }

  @Test func aSampleAcrossMidnightIsInBothDays() async throws {
    let store = FakeStore()
    store.add("steps", [sample(1, october(11, 23, 50), october(12, 0, 10), value: 30)])
    let health = makeHealth(store)
    for day in ["2026-10-11", "2026-10-12"] {
      let page = try await health.samples(
        AHSamplesQuery(type: "steps", range: AHRange(date: day)))
      #expect(page.samples.map(\.id) == [uuid(1).uuidString], "\(day)")
    }
  }

  @Test func aWorkoutBelongsToTheDayItStarts() async throws {
    let store = FakeStore()
    var late = workoutRow(1, october(11, 23, 55))
    late.end = instant(october(12, 0, 30))
    store.add("workouts", [late, workoutRow(2, october(12, 8))])
    let health = makeHealth(store)
    let page = try await health.workouts(
      AHWorkoutsQuery(range: AHRange(date: "2026-10-12")))
    #expect(page.workouts.map(\.id) == [uuid(2).uuidString])
  }

  @Test func tenThousandSamplesReadInBoundedPages() async throws {
    let store = FakeStore()
    store.add("heartRate", (0..<10_000).map { sample($0, base + Double($0) * 1000, value: 60) })
    let health = makeHealth(store)
    var seen: [String] = []
    var after: String?
    var pages = 0
    repeat {
      let page = try await health.samples(
        AHSamplesQuery(type: "heartRate", limit: 1000, after: after))
      #expect(page.samples.count <= 1000)
      seen += page.samples.map(\.id)
      after = page.next
      pages += 1
    } while after != nil && pages < 100
    #expect(seen == (0..<10_000).map { uuid($0).uuidString })
    for call in store.rowsCalls {
      #expect(call.filter.at != nil || (call.limit.map { $0 <= 1001 } ?? false))
    }
  }

  @Test func aPageEndsEarlyToStayUnderHalfAMegabyte() async throws {
    let store = FakeStore()
    let note = AHMetadata(key: "note", value: String(repeating: "n", count: 2_000))
    let rows = (0..<1_000).map { number in
      var row = sample(number, base + Double(number) * 1000, value: 1)
      row.metadata = [note]
      return row
    }
    store.add("steps", rows)
    let health = makeHealth(store)
    var seen: [String] = []
    var after: String?
    var pages = 0
    repeat {
      let page = try await health.samples(
        AHSamplesQuery(type: "steps", limit: 1000, after: after, metadata: true))
      let bytes = try JSONEncoder().encode(page).count
      #expect(bytes < 540_000)
      #expect(!page.samples.isEmpty)
      seen += page.samples.map(\.id)
      after = page.next
      pages += 1
    } while after != nil && pages < 100
    #expect(pages > 3)
    #expect(seen == rows.map { $0.id.uuidString })
    let bare = try await health.samples(stepQuery(limit: 1000))
    #expect(bare.samples.count == 1000)
    #expect(bare.samples.allSatisfy { $0.metadata.isEmpty })
    #expect(bare.next == nil)
  }

  @Test func overTenThousandRowsAtOneMomentAreTooLarge() async {
    let store = FakeStore()
    store.add("steps", (0..<10_001).map { sample($0, base, value: 1) })
    let health = makeHealth(store)
    let word = await failureWord { try await health.samples(stepQuery(limit: 100)) }
    #expect(word == .tooLarge)
  }
}
