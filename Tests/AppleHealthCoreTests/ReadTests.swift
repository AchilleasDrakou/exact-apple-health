import Foundation
import Testing

@testable import AppleHealthCore

private func point(_ number: Int, _ at: Double) -> AHPoint {
  AHPoint(at: instant(at), latitude: Double(number), longitude: 2)
}

/// Two routes of one workout. The first has two points at one moment.
private func routeStore() -> FakeStore {
  let store = FakeStore()
  let start = october(12, 10)
  store.with { state in
    state.routes[uuid(1)] = [
      AHRoutePart(id: uuid(51), start: instant(october(12, 11))),
      AHRoutePart(id: uuid(50), start: instant(start)),
    ]
    state.points[uuid(50)] = [
      point(1, start), point(2, start + 1000), point(3, start + 1000), point(4, start + 2000),
    ]
    state.points[uuid(51)] = [point(5, october(12, 11))]
  }
  return store
}

private func ring(_ date: String) -> AHRings {
  AHRings(
    date: date, activeEnergyKcal: 500, activeEnergyGoalKcal: 600, moveMinutes: nil,
    moveGoalMinutes: nil, exerciseMinutes: 30, exerciseGoalMinutes: 30, standHours: 10,
    standGoalHours: 12, moveMode: .activeEnergy, paused: nil)
}

@Suite struct ReadTests {
  // Fails if the cursor does not count the points already given at one moment.
  @Test func routePagesCoverEveryPointOnce() async throws {
    let health = makeHealth(routeStore())
    for limit in [1, 2, 3, 5] {
      var latitudes: [Double] = []
      var parts: [Int] = []
      var after: String?
      var pages = 0
      repeat {
        let page = try await health.route(
          id: uuid(1).uuidString, limit: Double(limit), after: after)
        #expect(page.points.count <= limit)
        latitudes += page.points.map(\.latitude)
        parts += page.points.map(\.part)
        after = page.next
        pages += 1
      } while after != nil && pages < 10
      #expect(latitudes == [1, 2, 3, 4, 5], "limit \(limit)")
      #expect(parts == [0, 0, 0, 0, 1], "limit \(limit)")
    }
  }

  @Test func aRouteCursorWhosePartIsGoneIsStale() async throws {
    let store = routeStore()
    let health = makeHealth(store)
    let first = try await health.route(id: uuid(1).uuidString, limit: 2, after: nil)
    let next = try #require(first.next)
    store.with { state in
      state.routes[uuid(1)]?.removeAll { $0.id == uuid(50) }
    }
    let word = await failureWord {
      try await health.route(id: uuid(1).uuidString, limit: 2, after: next)
    }
    #expect(word == .cursorStale)
  }

  @Test func unknownWorkoutsAndBadIdsAreTyped() async {
    let health = makeHealth(FakeStore())
    let missing = await failureWord {
      try await health.route(id: uuid(9).uuidString, limit: nil, after: nil)
    }
    #expect(missing == .notFound)
    let bad = await failureWord {
      try await health.route(id: "nine", limit: nil, after: nil)
    }
    #expect(bad == .invalid)
  }

  @Test func seriesPagesBySkipping() async throws {
    let store = FakeStore()
    let points = (0..<2_500).map {
      AHSeriesPoint(atSeconds: Double($0) / 512, volts: 0.001, gap: false)
    }
    store.with {
      $0.series[uuid(2)] = AHSeriesSlice(
        start: instant(october(12)), samplingHertz: 512, points: points)
    }
    let health = makeHealth(store)
    var seen: [Double] = []
    var sizes: [Int] = []
    var after: String?
    repeat {
      let page = try await health.series(
        type: "electrocardiogram", id: uuid(2).uuidString, limit: nil, after: after)
      #expect(page.id == uuid(2).uuidString)
      #expect(page.start == october(12))
      #expect(page.samplingHertz == 512)
      seen += page.points.map(\.atSeconds)
      sizes.append(page.points.count)
      after = page.next
    } while after != nil && sizes.count < 10
    #expect(sizes == [1000, 1000, 500])
    #expect(seen == points.map(\.atSeconds))
  }

  @Test func seriesChecksItsArguments() async {
    let health = makeHealth(FakeStore())
    let cases: [(String, String, AHFailure.Word)] = [
      ("heartRate", uuid(2).uuidString, .invalid),
      ("heartbeat", "two", .invalid),
      ("heartbeat", uuid(2).uuidString, .notFound),
    ]
    for (type, id, expected) in cases {
      let word = await failureWord {
        try await health.series(type: type, id: id, limit: nil, after: nil)
      }
      #expect(word == expected, "\(type) \(id)")
    }
  }

  @Test func ringsIncludeBothDaysUpTo366() async throws {
    let store = FakeStore()
    store.with { $0.rings = [ring("2024-02-28"), ring("2024-02-29"), ring("2024-03-01")] }
    let health = makeHealth(store)
    let two = try await health.rings(from: "2024-02-29", to: "2024-03-01")
    #expect(two.map(\.date) == ["2024-02-29", "2024-03-01"])
    let year = try await health.rings(from: "2024-01-01", to: "2024-12-31")
    #expect(year.count == 3)
    let longer = await failureWord {
      try await health.rings(from: "2024-01-01", to: "2025-01-01")
    }
    #expect(longer == .tooLarge)
    let bad = await failureWord { try await health.rings(from: "2024-02-30", to: "2024-03-01") }
    #expect(bad == .invalid)
  }
}
