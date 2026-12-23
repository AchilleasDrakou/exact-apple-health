import Foundation
import Testing

@testable import AppleHealthCore

private func statistics(
  _ store: FakeStore, _ type: String, _ start: Double, _ end: Double, _ interval: String? = nil
) async throws -> AHStatistics {
  try await makeHealth(store).statistics(
    AHStatisticsQuery(type: type, range: AHRange(start: start, end: end), interval: interval))
}

private func hours(_ statistics: AHStatistics) -> [Double] {
  statistics.buckets.map { ($0.end - $0.start) / 3_600_000 }
}

/// The edges the store was asked for, rebuilt from its runs, in milliseconds.
private func queriedEdges(_ store: FakeStore) -> [Double] {
  let runs = store.totalsCalls.map(\.run).sorted { $0.anchor < $1.anchor }
  var edges: [Double] = []
  for run in runs {
    let anchor = run.anchor.timeIntervalSince1970 * 1000
    for index in 0..<run.count {
      edges.append((anchor + Double(index * run.length) * 1000).rounded())
    }
  }
  if let last = runs.last {
    edges.append((last.end.timeIntervalSince1970 * 1000).rounded())
  }
  return edges
}

private func edges(_ statistics: AHStatistics) -> [Double] {
  statistics.buckets.map(\.start) + statistics.buckets.suffix(1).map(\.end)
}

@Suite struct BucketTests {
  // Fails if a day is taken as 86,400 seconds instead of asked from the calendar.
  @Test func dayBucketsOn23HourDay() async throws {
    let store = FakeStore()
    let answer = try await statistics(
      store, "steps", local(paris, 2026, 3, 28), local(paris, 2026, 3, 31), "P1D")
    #expect(hours(answer) == [24, 23, 24])
    #expect(answer.buckets.first?.start == 1_774_652_400_000)
    #expect(answer.buckets.last?.end == 1_774_908_000_000)
    #expect(store.totalsCalls.map(\.run.length) == [86_400, 82_800, 86_400])
  }

  // Fails if a day is taken as 86,400 seconds instead of asked from the calendar.
  @Test func dayBucketsOn25HourDay() async throws {
    let store = FakeStore()
    let answer = try await statistics(
      store, "steps", local(paris, 2026, 10, 24), local(paris, 2026, 10, 27), "P1D")
    #expect(hours(answer) == [24, 25, 24])
    #expect(store.totalsCalls.map(\.run.length) == [86_400, 90_000, 86_400])
  }

  // Fails if hour buckets are counted as 24 per day.
  @Test func hourBucketsOn23And25HourDays() async throws {
    for (date, count) in [("2026-03-29", 23), ("2026-10-25", 25)] {
      let answer = try await makeHealth(FakeStore()).statistics(
        AHStatisticsQuery(type: "steps", range: AHRange(date: date), interval: "PT1H"))
      #expect(answer.buckets.count == count, "\(date)")
      #expect(hours(answer).allSatisfy { $0 == 1 }, "\(date)")
    }
  }

  // Fails if each month is added to the edge before it, which drifts to the 28th.
  @Test func monthBucketsFrom31January() async throws {
    let common = try await statistics(
      FakeStore(), "steps", local(paris, 2026, 1, 31), local(paris, 2026, 5, 31), "P1M")
    #expect(
      edges(common) == [
        local(paris, 2026, 1, 31), local(paris, 2026, 2, 28), local(paris, 2026, 3, 31),
        local(paris, 2026, 4, 30), local(paris, 2026, 5, 31),
      ])
    let leap = try await statistics(
      FakeStore(), "steps", local(paris, 2028, 1, 31), local(paris, 2028, 3, 31), "P1M")
    #expect(
      edges(leap) == [
        local(paris, 2028, 1, 31), local(paris, 2028, 2, 29), local(paris, 2028, 3, 31),
      ])
  }

  // Fails if the query is built from month or day components while the answer's edges are computed
  // separately.
  @Test func bucketEdgesAreTheQueryEdges() async throws {
    let cases: [(Double, Double, String?)] = [
      (local(paris, 2026, 1, 1), local(paris, 2027, 1, 1), "P1D"),
      (local(paris, 2026, 1, 31), local(paris, 2027, 1, 31), "P1M"),
      (local(paris, 2026, 3, 1), local(paris, 2026, 4, 12, 13), "P1W"),
      (local(paris, 2026, 10, 24, 22), local(paris, 2026, 10, 25, 6) + 1_500, "PT1H"),
      (local(paris, 2026, 10, 12, 8), local(paris, 2026, 10, 12, 9, 20), "PT30M"),
      (local(paris, 2026, 10, 12, 8), local(paris, 2026, 10, 12, 9), "PT15M"),
    ]
    for (start, end, interval) in cases {
      let store = FakeStore()
      let answer = try await statistics(store, "steps", start, end, interval)
      #expect(edges(answer) == queriedEdges(store), "\(interval ?? "none") from \(start)")
    }
  }

  @Test func aRangeEndingOnAFractionIsOneBucketAndOneQuery() async throws {
    let store = FakeStore()
    let start = october(12, 10)
    let answer = try await statistics(store, "steps", start, start + 90_500)
    #expect(answer.buckets.map(\.end) == [start + 90_500])
    #expect(store.totalsCalls.count == 1)
    let run = try #require(store.totalsCalls.first?.run)
    #expect(run.count == 1)
    #expect(run.length == 91)
    #expect(run.end == instant(start + 90_500))
  }

  @Test func fourHundredBucketsAreAllowedAndOneMoreIsNot() async throws {
    let start = october(1)
    let quarter = 900_000.0
    let full = try await statistics(FakeStore(), "steps", start, start + 400 * quarter, "PT15M")
    #expect(full.buckets.count == 400)
    for end in [start + 400 * quarter + 1000, start + 401 * quarter] {
      let store = FakeStore()
      let word = await failureWord {
        try await statistics(store, "steps", start, end, "PT15M")
      }
      #expect(word == .tooLarge)
      #expect(store.totalsCalls.isEmpty)
    }
  }

  @Test func theLastBucketStopsAtEnd() async throws {
    let answer = try await statistics(
      FakeStore(), "steps", october(12, 8), october(12, 10, 30), "PT1H")
    #expect(
      edges(answer) == [october(12, 8), october(12, 9), october(12, 10), october(12, 10, 30)])
  }

  @Test func anEmptyBucketIsNoneAndARecordedZeroIsZero() async throws {
    let store = FakeStore()
    store.add("steps", [sample(1, october(12, 8, 10), value: 0)])
    let answer = try await statistics(store, "steps", october(12, 8), october(12, 10), "PT1H")
    #expect(answer.buckets.map(\.value) == [0, nil])
    #expect(answer.unit == "count")
    #expect(answer.type == "steps")
  }

  @Test func sumsFillValueAndAveragesFillTheRest() async throws {
    let store = FakeStore()
    let rows = [
      sample(1, october(12, 8, 10), value: 60), sample(2, october(12, 8, 20), value: 90),
    ]
    store.add("steps", rows)
    store.add("heartRate", rows)
    let sum = try await statistics(store, "steps", october(12, 8), october(12, 9))
    let total = try #require(sum.buckets.first)
    #expect(total.value == 150)
    #expect(total.min == nil && total.max == nil && total.latest == nil)
    let average = try await statistics(store, "heartRate", october(12, 8), october(12, 9))
    let mean = try #require(average.buckets.first)
    #expect(mean.value == 75)
    #expect(mean.min == 60)
    #expect(mean.max == 90)
    #expect(mean.latest == 90)
  }

  @Test func dateWithoutIntervalIsExactlyOneBucket() async throws {
    let answer = try await makeHealth(FakeStore()).statistics(
      AHStatisticsQuery(type: "protein", range: AHRange(date: "2026-10-12")))
    #expect(answer.buckets.count == 1)
    #expect(answer.buckets.first?.value == nil)
    #expect(answer.buckets.first?.start == october(12))
    #expect(answer.buckets.first?.end == october(13))
    #expect(answer.zone == paris)
  }

  // Fails if a bucket the window cuts counts what came before it, or an empty query is still sent.
  @Test func nothingBeforeSinceIsCounted() async throws {
    let store = FakeStore()
    store.add(
      "steps",
      [sample(1, october(12, 9, 10), value: 5), sample(2, october(12, 9, 40), value: 7)])
    store.with { $0.windows["steps"] = instant(october(12, 9, 30)) }
    let answer = try await statistics(store, "steps", october(12, 8), october(12, 10), "PT1H")
    #expect(answer.since == october(12, 9, 30))
    #expect(answer.buckets.map(\.value) == [nil, 7])
    #expect(answer.buckets.map(\.start) == [october(12, 8), october(12, 9)])
    #expect(!answer.complete)

    store.forget()
    store.with { $0.windows["steps"] = instant(october(13)) }
    let after = try await statistics(store, "steps", october(12, 8), october(12, 10), "PT1H")
    #expect(after.buckets.map(\.value) == [nil, nil])
    #expect(store.totalsCalls.allSatisfy { $0.run.start < $0.run.end })
  }

  @Test func intervalMustBeOneOfTheListed() async {
    for interval in ["", "PT1M", "P2D", "P1Y", "hour"] {
      let word = await failureWord {
        try await statistics(FakeStore(), "steps", october(12), october(13), interval)
      }
      #expect(word == .invalid, "\(interval)")
    }
  }

  @Test func includeManualReachesTheQuery() async throws {
    let store = FakeStore()
    var typed = sample(1, october(12, 8), value: 70)
    typed.manual = true
    store.add("weight", [typed, sample(2, october(12, 9), value: 80)])
    let health = makeHealth(store)
    let range = AHRange(date: "2026-10-12")
    let all = try await health.statistics(AHStatisticsQuery(type: "weight", range: range))
    #expect(all.buckets.first?.value == 75)
    let measured = try await health.statistics(
      AHStatisticsQuery(type: "weight", range: range, includeManual: false))
    #expect(measured.buckets.first?.value == 80)
  }

  @Test func mindfulSessionsAreJoinedBeforeTheyCount() async throws {
    let store = FakeStore()
    store.add(
      "mindfulMinutes",
      [
        sample(1, october(12, 8, 10), october(12, 8, 20)),
        sample(2, october(12, 8, 15), october(12, 8, 25)),
        sample(3, october(12, 8, 55), october(12, 9, 5)),
      ])
    let one = try await statistics(store, "mindfulMinutes", october(12, 8), october(12, 9))
    #expect(one.buckets.map(\.value) == [20])
    #expect(one.unit == "min")
    let split = try await statistics(
      store, "mindfulMinutes", october(12, 8), october(12, 11), "PT1H")
    #expect(split.buckets.map(\.value) == [20, 5, nil])
  }

  @Test func standHoursCountEachHourOnce() async throws {
    let store = FakeStore()
    store.add(
      "standHours",
      [
        sample(1, october(12, 10), october(12, 11), category: "stood"),
        sample(2, october(12, 10), october(12, 11), category: "stood"),
        sample(3, october(12, 11), october(12, 12), category: "idle"),
      ])
    let answer = try await statistics(
      store, "standHours", october(12, 10), october(12, 13), "PT1H")
    #expect(answer.buckets.map(\.value) == [1, 0, nil])
    #expect(answer.unit == "count")
  }
}
