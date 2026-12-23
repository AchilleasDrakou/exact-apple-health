import AppleHealthCore
import Foundation
import HealthKit

// Days, buckets, zero against none, averages and typed-in samples. The seeds are plain HealthKit.

enum TimeChecks {
  private static func steps(_ count: Double, _ start: String, _ end: String) -> HKQuantitySample {
    Plain.quantity(.stepCount, count, .count(), at(start), at(end))
  }

  // MARK: Days

  static func days(_ c: Checks) async throws {
    let windows: [(String, String, String, String, Int)] = [
      ("Europe/Paris", "2025-03-30", "2025-03-30T00:00:00+01:00", "2025-03-31T00:00:00+02:00", 23),
      ("Europe/Paris", "2025-10-26", "2025-10-26T00:00:00+02:00", "2025-10-27T00:00:00+01:00", 25),
      ("Europe/Nicosia", "2025-03-30", "2025-03-30T00:00:00+02:00", "2025-03-31T00:00:00+03:00", 23),
      ("Europe/Nicosia", "2025-10-26", "2025-10-26T00:00:00+03:00", "2025-10-27T00:00:00+02:00", 25),
      ("America/Santiago", "2025-09-07", "2025-09-07T01:00:00-03:00", "2025-09-08T00:00:00-03:00", 23),
      ("America/Havana", "2025-11-02", "2025-11-02T00:00:00-04:00", "2025-11-03T00:00:00-05:00", 25),
      ("Asia/Kathmandu", "2025-01-15", "2025-01-15T00:00:00+05:45", "2025-01-16T00:00:00+05:45", 24),
    ]
    for (zone, date, start, end, length) in windows {
      await c.attempt("\(zone) \(date)") {
        let found = try await buckets("flightsClimbed", day(date, zone))
        c.same(
          "\(zone) \(date): \(length) hours, one bucket", found.map { "\($0.start) \($0.end)" },
          ["\(ms(start)) \(ms(end))"])
      }
    }

    try await Plain.store.save([
      steps(20, "2025-03-28T23:50:00+01:00", "2025-03-29T00:10:00+01:00"),
      steps(80, "2025-03-29T23:50:00+01:00", "2025-03-30T00:10:00+01:00"),
      steps(30, "2025-03-30T01:10:00+01:00", "2025-03-30T01:20:00+01:00"),
      // Twenty minutes over the moment when 02:00 becomes 03:00.
      steps(100, "2025-03-30T01:50:00+01:00", "2025-03-30T03:10:00+02:00"),
      steps(40, "2025-03-30T03:20:00+02:00", "2025-03-30T03:30:00+02:00"),
      steps(60, "2025-03-30T23:50:00+02:00", "2025-03-31T00:10:00+02:00"),
      // The same clock time twice.
      steps(11, "2025-10-26T02:30:00+02:00", "2025-10-26T02:40:00+02:00"),
      steps(22, "2025-10-26T02:30:00+01:00", "2025-10-26T02:40:00+01:00"),
    ])

    let spring = try await buckets("steps", day("2025-03-30"), "PT1H")
    c.near("23 hour day: 23 buckets of one hour", hours(spring), Array(repeating: 1.0, count: 23))
    c.near(
      "23 hour day: hourly steps, second intervals are absolute time", spring.map(\.value),
      sparse(23, [0: 40, 1: 80, 2: 90, 22: 30]))

    let autumn = try await buckets("steps", day("2025-10-26"), "PT1H")
    c.near("25 hour day: 25 buckets of one hour", hours(autumn), Array(repeating: 1.0, count: 25))
    c.near(
      "25 hour day: 02:30 happens twice", autumn.map(\.value), sparse(25, [2: 11, 3: 22]))

    let march = span("2025-03-28T00:00:00+01:00", "2025-04-01T00:00:00+02:00")
    let four = try await buckets("steps", march, "P1D")
    c.near("days over the spring change: lengths in hours", hours(four), [24, 24, 23, 24])
    c.near(
      "days over the spring change: a sample over midnight is halved, between equal and unequal days",
      four.map(\.value), [10, 50, 240, 30])
    let whole = try await buckets("steps", march)
    c.near("the same days in one bucket", whole.map(\.value), [330])

    let october = try await buckets(
      "steps", span("2025-10-25T00:00:00+02:00", "2025-10-28T00:00:00+01:00"), "P1D")
    c.near("days over the autumn change: lengths in hours", hours(october), [24, 25, 24])
    c.near("days over the autumn change: values", october.map(\.value), [nil, 33, nil])

    await c.fails("a date that does not exist", .invalid) {
      _ = try await buckets("steps", day("2025-02-30"))
    }
    await c.fails("a date the zone skipped", .invalid) {
      _ = try await buckets("steps", day("2011-12-30", "Pacific/Apia"))
    }
    await c.fails("an unknown zone", .invalid) {
      _ = try await buckets("steps", day("2025-02-03", "Mars/Olympus"))
    }
    await c.fails("date together with start", .invalid) {
      _ = try await buckets(
        "steps", AHRange(start: ms("2025-02-03T08:00:00Z"), date: "2025-02-03", zone: paris))
    }
  }

  // MARK: Months

  static func months(_ c: Checks) async throws {
    func flights(_ count: Double, _ start: String) -> HKQuantitySample {
      Plain.quantity(.flightsClimbed, count, .count(), at(start), at(start).addingTimeInterval(600))
    }
    try await Plain.store.save([
      flights(1, "2024-02-28T12:00:00+01:00"), flights(2, "2024-02-29T12:00:00+01:00"),
      flights(4, "2024-03-30T12:00:00+01:00"), flights(8, "2024-03-31T12:00:00+02:00"),
      flights(16, "2024-04-30T00:00:00+02:00"), flights(32, "2024-06-14T12:00:00+02:00"),
    ])
    let leap = try await buckets(
      "flightsClimbed", span("2024-01-31T00:00:00+01:00", "2024-06-15T00:00:00+02:00"), "P1M")
    c.same(
      "months from 31 January 2024: edges", leap.map(\.start) + leap.suffix(1).map(\.end),
      [
        ms("2024-01-31T00:00:00+01:00"), ms("2024-02-29T00:00:00+01:00"),
        ms("2024-03-31T00:00:00+01:00"), ms("2024-04-30T00:00:00+02:00"),
        ms("2024-05-31T00:00:00+02:00"), ms("2024-06-15T00:00:00+02:00"),
      ])
    c.near("months from 31 January 2024: flights", leap.map(\.value), [1, 6, 8, 16, 32])

    let plain = try await buckets(
      "flightsClimbed", span("2023-01-31T00:00:00+01:00", "2023-04-30T00:00:00+02:00"), "P1M")
    c.same(
      "months from 31 January 2023: edges", plain.map(\.start),
      [
        ms("2023-01-31T00:00:00+01:00"), ms("2023-02-28T00:00:00+01:00"),
        ms("2023-03-31T00:00:00+02:00"),
      ])
  }

  // MARK: Buckets

  static func edges(_ c: Checks) async throws {
    let sample = steps(200, "2024-06-10T10:50:00+02:00", "2024-06-10T11:10:00+02:00")
    let weight = Plain.quantity(
      .bodyMass, 81, .gramUnit(with: .kilo), at("2024-06-10T11:00:00+02:00"))
    try await Plain.store.save([sample, weight])

    let hour = try await buckets(
      "steps", span("2024-06-10T10:00:00+02:00", "2024-06-10T12:00:00+02:00"), "PT1H")
    c.near("a sample over a bucket edge is split by time", hour.map(\.value), [100, 100])
    let quarters = try await buckets(
      "steps", span("2024-06-10T10:50:00+02:00", "2024-06-10T11:20:00+02:00"), "PT15M")
    c.near("the same sample, 15 and 5 minutes", quarters.map(\.value), [150, 50])
    let half = try await buckets(
      "steps", span("2024-06-10T11:00:00+02:00", "2024-06-10T12:00:00+02:00"))
    c.near("a range that starts inside the sample counts its part", half.map(\.value), [100])
    let raw = try await samples(
      "steps", span("2024-06-10T11:00:00+02:00", "2024-06-10T12:00:00+02:00"))
    c.same(
      "the raw sample is whole", raw.map { "\($0.start) \($0.end) \(text($0.value))" },
      ["\(ms(sample.startDate)) \(ms(sample.endDate)) 200.0"])
    let touching = try await samples(
      "steps", span("2024-06-10T11:10:00+02:00", "2024-06-10T12:00:00+02:00"))
    c.same("a sample that ends where the range starts is left out", touching.count, 0)
    let edge = try await buckets(
      "weight", span("2024-06-10T10:00:00+02:00", "2024-06-10T12:00:00+02:00"), "PT1H")
    c.near("a weight on the edge is in the later bucket only", edge.map(\.value), [nil, 81])

    try await Plain.store.save(steps(9, "2024-06-11T10:00:00+02:00", "2024-06-11T10:00:10+02:00"))
    let start = ms("2024-06-11T10:00:00+02:00")
    let fraction = try await buckets(
      "steps", AHRange(start: start, end: start + 30_500, zone: paris))
    c.same(
      "a range that ends on half a second is one bucket",
      fraction.map { "\($0.start) \($0.end) \(text($0.value))" }, ["\(start) \(start + 30_500) 9.0"])

    let day400 = AHRange(start: start, end: start + 400 * 3_600_000, zone: paris)
    let most = try await buckets("steps", day400, "PT1H")
    c.same("400 buckets are allowed", most.count, 400)
    await c.fails("401 buckets", .tooLarge) {
      _ = try await buckets(
        "steps", AHRange(start: start, end: start + 401 * 3_600_000, zone: paris), "PT1H")
    }
  }

  // MARK: Zero and none

  static func zero(_ c: Checks) async throws {
    try await Plain.store.save(steps(0, "2024-06-12T10:00:00+02:00", "2024-06-12T10:10:00+02:00"))
    let zero = try await buckets("steps", day("2024-06-12"))
    c.near("a recorded zero is 0", zero.map(\.value), [0])
    let raw = try await samples("steps", day("2024-06-12"))
    c.near("the raw zero is 0", raw.map(\.value), [0])
    let none = try await buckets("steps", day("2024-06-13"))
    c.near("a day without data is none", none.map(\.value), [nil])
    let hourly = try await buckets("steps", day("2024-06-12"), "PT1H")
    c.near("zero and none side by side", hourly.map(\.value), sparse(24, [10: 0]))
    let weight = try await buckets("weight", day("2024-06-13"))
    c.near(
      "no weight: value, min, max and latest are none",
      weight.first.map { [$0.value, $0.min, $0.max, $0.latest] } ?? [], [nil, nil, nil, nil])
  }

  // MARK: Averages

  static func averages(_ c: Checks) async throws {
    let kilogram = HKUnit.gramUnit(with: .kilo)
    try await Plain.store.save([
      Plain.quantity(.bodyMass, 84, kilogram, at("2024-06-20T08:00:00+02:00")),
      Plain.quantity(.bodyMass, 80, kilogram, at("2024-06-20T12:00:00+02:00")),
      Plain.quantity(.bodyMass, 82.6, kilogram, at("2024-06-20T20:00:00+02:00")),
      Plain.quantity(.heartRate, 60, Quantity.perMinute, at("2024-06-21T08:00:00+02:00")),
      Plain.quantity(.heartRate, 120, Quantity.perMinute, at("2024-06-21T08:10:00+02:00")),
      Plain.quantity(.heartRate, 66, Quantity.perMinute, at("2024-06-21T20:00:00+02:00")),
    ])
    let weight = try await buckets("weight", day("2024-06-20"))
    c.near(
      "weight: average, min, max and latest",
      weight.first.map { [$0.value, $0.min, $0.max, $0.latest] } ?? [], [82.2, 80, 84, 82.6])
    let last = try await health.samples(
      AHSamplesQuery(type: "weight", range: day("2024-06-20"), order: "newest", limit: 1))
    c.near("weight: newest with limit 1", last.samples.map(\.value), [82.6])

    let heart = try await buckets("heartRate", day("2024-06-21"))
    let own = try await Plain.statistics(
      .heartRate, .discreteAverage, at("2024-06-21T00:00:00+02:00"), at("2024-06-22T00:00:00+02:00"))
    let average = own?.averageQuantity()?.doubleValue(for: Quantity.perMinute)
    c.near("heart rate: the average is HealthKit's own", heart.map(\.value), [average])
    c.saw("heart rate: HealthKit's average of 60, 120 and 66, whose plain mean is 82", text(average))

    func statistic(_ type: String?, _ identifier: String?, _ word: String) async throws -> AHStatistics {
      try await health.statistics(
        AHStatisticsQuery(
          type: type, range: day("2024-06-20"), appleQuantityType: identifier, appleStatistics: word))
    }
    let picks: [(String, Double)] = [
      ("discreteMin", 80), ("discreteMax", 84), ("mostRecent", 82.6),
    ]
    for (word, value) in picks {
      let answer = try await statistic(nil, "HKQuantityTypeIdentifierBodyMass", word)
      c.same("apple.quantityType is repeated, \(word)", answer.type, "HKQuantityTypeIdentifierBodyMass")
      c.near("apple.statistics \(word)", answer.buckets.map(\.value), [value])
    }
    await c.fails("a sum of weights", .invalid) { _ = try await statistic("weight", nil, "cumulativeSum") }
    await c.fails("a minimum of steps", .invalid) { _ = try await statistic("steps", nil, "discreteMin") }
  }

  // MARK: Typed in by hand

  static func manual(_ c: Checks) async throws {
    func steps(_ count: Double, _ hour: Int, _ metadata: [String: Any]?) -> HKQuantitySample {
      let start = at("2024-06-14T00:00:00Z").addingTimeInterval(Double(hour) * 3600)
      return Plain.quantity(
        .stepCount, count, .count(), start, start.addingTimeInterval(600), metadata)
    }
    try await Plain.store.save([
      steps(100, 9, nil), steps(40, 10, [HKMetadataKeyWasUserEntered: true]),
      steps(7, 11, [HKMetadataKeyWasUserEntered: false]),
    ])
    let range = day("2024-06-14", "UTC")
    let all = try await buckets("steps", range)
    c.near("everything counts by default", all.map(\.value), [147])
    let recorded = try await buckets("steps", range, includeManual: false)
    c.near(
      "without typed-in samples, those without the mark stay in the total", recorded.map(\.value),
      [107])
    let raw = try await samples("steps", range)
    c.same("the manual mark", raw.map(\.manual), [false, true, false])
    let left = try await samples("steps", range, includeManual: false)
    c.near("without typed-in samples, those without the mark stay", left.map(\.value), [100, 7])
  }
}
