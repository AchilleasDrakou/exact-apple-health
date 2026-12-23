import Foundation
import Testing

@testable import AppleHealthCore

private func day(_ date: String, _ zone: String?) async throws -> AHStatistics {
  try await makeHealth(FakeStore()).statistics(
    AHStatisticsQuery(type: "steps", range: AHRange(date: date, zone: zone)))
}

private func refused(_ range: AHRange) async -> AHFailure.Word? {
  await failureWord {
    try await makeHealth(FakeStore()).statistics(
      AHStatisticsQuery(type: "steps", range: range))
  }
}

@Suite struct DayTests {
  @Test func daysStartAndEndWhereTheZoneSays() async throws {
    let table: [(String, String, Double, Double, Double)] = [
      (paris, "2026-03-29", 1_774_738_800_000, 1_774_821_600_000, 23),
      (paris, "2026-10-25", 1_792_879_200_000, 1_792_969_200_000, 25),
      ("Europe/Nicosia", "2026-03-29", 1_774_735_200_000, 1_774_818_000_000, 23),
      ("Europe/Nicosia", "2026-10-25", 1_792_875_600_000, 1_792_965_600_000, 25),
      // Midnight is skipped, so the day starts at 01:00.
      ("America/Santiago", "2026-09-06", 1_788_667_200_000, 1_788_750_000_000, 23),
      // Midnight happens twice, so the day starts at the first one. A past year, since Cuba's rules
      // for later ones depend on the version of the zone data.
      ("America/Havana", "2025-11-02", 1_762_056_000_000, 1_762_146_000_000, 25),
    ]
    for (zone, date, start, end, hours) in table {
      let answer = try await day(date, zone)
      let bucket = try #require(answer.buckets.first)
      #expect(answer.buckets.count == 1)
      #expect(bucket.start == start, "\(zone) \(date)")
      #expect(bucket.end == end, "\(zone) \(date)")
      #expect(end - start == hours * 3_600_000)
      #expect(answer.zone == zone)
    }
  }

  @Test func datesThatDoNotExistAreInvalid() async {
    let apia = await refused(AHRange(date: "2011-12-30", zone: "Pacific/Apia"))
    #expect(apia == .invalid)
    let dates = [
      "2026-02-29", "2026-02-30", "2026-13-01", "2026-00-10", "2026-10-00", "2026-1-05",
      "2026/10/12", "12-10-2026", "2026-10-12T00:00", "", "٢٠٢٦-١٠-١٢", "1899-12-31",
      "2201-01-01",
    ]
    for date in dates {
      let word = await refused(AHRange(date: date))
      #expect(word == .invalid, "\(date)")
    }
  }

  @Test func zonesMustBeFullNames() async throws {
    for zone in ["EST", "CET", "", "Mars/Olympus", "+02:00", "Paris"] {
      let word = await refused(AHRange(date: "2026-10-12", zone: zone))
      #expect(word == .invalid, "\(zone)")
    }
    for zone in ["UTC", "GMT", "Europe/Nicosia", "Asia/Nicosia"] {
      let answer = try await day("2026-10-12", zone)
      #expect(answer.zone == zone)
    }
  }

  @Test func theZonePassedDecidesTheDayNotTheDevice() async throws {
    let abroad = try await day("2026-10-12", "Pacific/Auckland")
    #expect(abroad.buckets.first?.start == local("Pacific/Auckland", 2026, 10, 12))
    #expect(abroad.buckets.first?.end == local("Pacific/Auckland", 2026, 10, 13))
    let home = try await day("2026-10-12", nil)
    #expect(home.zone == paris)
    #expect(home.buckets.first?.start == 1_791_756_000_000)
  }

  @Test func mixedAndBrokenRangesAreInvalid() async {
    let early = october(12)
    let late = october(13)
    let ranges = [
      AHRange(start: early, date: "2026-10-12"),
      AHRange(end: late, date: "2026-10-12"),
      AHRange(),
      AHRange(start: early),
      AHRange(end: late),
      AHRange(start: late, end: early),
      AHRange(start: early, end: early),
      AHRange(start: .nan, end: late),
      AHRange(start: early, end: .infinity),
      AHRange(start: local("UTC", 1899, 6, 1), end: late),
      AHRange(start: early, end: local("UTC", 2202, 1, 1)),
    ]
    for range in ranges {
      let word = await refused(range)
      #expect(word == .invalid, "\(range)")
    }
  }

  @Test func samplesMayLeaveASideOpen() async throws {
    let store = FakeStore()
    store.add("steps", [sample(1, october(10)), sample(2, october(14))])
    let health = makeHealth(store)
    let from = try await health.samples(
      AHSamplesQuery(type: "steps", range: AHRange(start: october(12))))
    #expect(from.samples.map(\.id) == [uuid(2).uuidString])
    #expect(from.start == october(12))
    #expect(from.end == nil)
    let until = try await health.samples(
      AHSamplesQuery(type: "steps", range: AHRange(end: october(12))))
    #expect(until.samples.map(\.id) == [uuid(1).uuidString])
    #expect(until.start == nil)
  }
}
