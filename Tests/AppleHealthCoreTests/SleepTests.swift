import Foundation
import Testing

@testable import AppleHealthCore

/// One sleep sample. Its source is named after the last part of the bundle id.
private func sleepRow(
  _ number: Int, _ stage: String, _ start: Double, _ end: Double, _ source: String = "watch",
  device: String? = nil, zone: String? = nil
) -> AHRow {
  var row = sample(number, start, end, category: stage)
  row.source = source
  row.sourceBundleId = "com.example." + source
  row.device = device
  row.zone = zone
  return row
}

private func night(
  _ rows: [AHRow], date: String = "2026-10-12", zone: String = paris, gap: Double? = nil,
  source: String? = nil
) async throws -> [AHSleepSession] {
  let store = FakeStore()
  store.add("sleep", rows)
  return try await makeHealth(store).sleep(
    AHSleepQuery(
      range: AHRange(date: date, zone: zone), gapMinutes: gap, sourceBundleId: source)
  ).sessions
}

/// Watch stages and, from the phone, time in bed and sleep without stages.
private func exampleA() -> [AHRow] {
  [
    sleepRow(1, "core", october(11, 23, 10), october(12, 1)),
    sleepRow(2, "deep", october(12, 1), october(12, 1, 40)),
    sleepRow(3, "awake", october(12, 1, 40), october(12, 1, 50)),
    sleepRow(4, "rem", october(12, 1, 50), october(12, 2, 30)),
    sleepRow(5, "core", october(12, 2, 30), october(12, 6, 50)),
    sleepRow(6, "inBed", october(11, 22, 55), october(12, 7, 5), "phone"),
    sleepRow(7, "unspecified", october(11, 23), october(12, 7), "phone"),
  ]
}

/// Asleep 23:00 to 02:00 and 03:10 to 06:00.
private func exampleG(awake: Bool) -> [AHRow] {
  var rows = [
    sleepRow(1, "unspecified", october(11, 23), october(12, 2)),
    sleepRow(2, "unspecified", october(12, 3, 10), october(12, 6)),
  ]
  if awake { rows.append(sleepRow(3, "awake", october(12, 2), october(12, 3, 10))) }
  return rows
}

private func stageMinutes(_ session: AHSleepSession) -> Double {
  session.stages.reduce(0) { $0 + ($1.end - $1.start) / 60_000 }
}

@Suite struct SleepTests {
  @Test func exampleANormalNight() async throws {
    let sessions = try await night(exampleA())
    #expect(sessions.count == 1)
    let session = try #require(sessions.first)
    #expect(session.date == "2026-10-12")
    #expect(session.start == october(11, 23, 10))
    #expect(session.end == october(12, 6, 50))
    #expect(session.asleepMinutes == 450)
    #expect(session.awakeMinutes == 10)
    #expect(session.coreMinutes == 370)
    #expect(session.deepMinutes == 40)
    #expect(session.remMinutes == 40)
    #expect(session.inBedMinutes == 490)
    #expect(session.source == "watch")
    #expect(session.apple.sourceBundleId == "com.example.watch")
    #expect(session.stages.map(\.stage) == ["core", "deep", "awake", "rem", "core"])
    #expect(
      session.stages.map(\.start) == [
        october(11, 23, 10), october(12, 1), october(12, 1, 40), october(12, 1, 50),
        october(12, 2, 30),
      ])
    #expect(stageMinutes(session) == 460)

    let before = try await night(exampleA(), date: "2026-10-11")
    #expect(before.isEmpty)
  }

  @Test func exampleBWatchOffEarly() async throws {
    let sessions = try await night([
      sleepRow(1, "core", october(11, 23), october(12, 1)),
      sleepRow(2, "unspecified", october(11, 23), october(12, 7), "phone"),
    ])
    let session = try #require(sessions.first)
    #expect(sessions.count == 1)
    #expect(session.source == "phone")
    #expect(session.asleepMinutes == 480)
    #expect(session.unspecifiedMinutes == 480)
    #expect(session.coreMinutes == nil)
    #expect(session.deepMinutes == nil)
    #expect(session.remMinutes == nil)
    #expect(session.awakeMinutes == nil)
    #expect(session.inBedMinutes == nil)
  }

  @Test func exampleCOverlapInOneSource() async throws {
    let sessions = try await night([
      sleepRow(1, "unspecified", october(11, 23), october(12, 7)),
      sleepRow(2, "awake", october(12, 3), october(12, 3, 30)),
    ])
    let session = try #require(sessions.first)
    #expect(sessions.count == 1)
    #expect(session.asleepMinutes == 450)
    #expect(session.awakeMinutes == 30)
    #expect(session.coreMinutes == nil)
    #expect(session.stages.map(\.stage) == ["unspecified", "awake", "unspecified"])
    #expect(stageMinutes(session) == 480)
  }

  @Test func exampleDNapIsItsOwnSession() async throws {
    let sessions = try await night([
      sleepRow(1, "unspecified", october(11, 23), october(12, 7)),
      sleepRow(2, "unspecified", october(12, 13), october(12, 13, 40)),
    ])
    #expect(sessions.map(\.date) == ["2026-10-12", "2026-10-12"])
    #expect(sessions.map(\.asleepMinutes) == [480, 40])
    #expect(sessions.map(\.start) == [october(11, 23), october(12, 13)])
  }

  @Test(arguments: [paris, "Europe/Nicosia"])
  func exampleEClocksChange(zone: String) async throws {
    let nights = [("2026-10-25", 10, 24, 540.0), ("2026-03-29", 3, 28, 420.0)]
    for (date, month, evening, minutes) in nights {
      let row = sleepRow(
        1, "unspecified", local(zone, 2026, month, evening, 23),
        local(zone, 2026, month, evening + 1, 7))
      let sessions = try await night([row], date: date, zone: zone)
      #expect(sessions.map(\.asleepMinutes) == [minutes], "\(zone) \(date)")
      #expect(sessions.map(\.date) == [date])
    }
  }

  @Test func exampleFOnlyABedtime() async throws {
    let sessions = try await night([
      sleepRow(1, "inBed", october(11, 23), october(12, 7), "phone")
    ])
    let session = try #require(sessions.first)
    #expect(sessions.count == 1)
    #expect(session.inBedMinutes == 480)
    #expect(session.asleepMinutes == nil)
    #expect(session.awakeMinutes == nil)
    #expect(session.coreMinutes == nil)
    #expect(session.stages.isEmpty)
    #expect(session.start == october(11, 23))
    #expect(session.end == october(12, 7))
    #expect(session.source == "phone")
    #expect(session.apple.sourceBundleId == "com.example.phone")
  }

  @Test func exampleGBreak() async throws {
    let apart = try await night(exampleG(awake: false))
    #expect(apart.map(\.asleepMinutes) == [180, 170])
    #expect(apart.map(\.awakeMinutes) == [nil, nil])
    let joined = try await night(exampleG(awake: true))
    let session = try #require(joined.first)
    #expect(joined.count == 1)
    #expect(session.asleepMinutes == 350)
    #expect(session.awakeMinutes == 70)
    #expect(stageMinutes(session) == 420)
  }

  @Test func gapMinutesChangesWhereASessionEnds() async throws {
    let wide = try await night(exampleG(awake: false), gap: 90)
    #expect(wide.map(\.asleepMinutes) == [350])
    let touching = exampleG(awake: false) + [
      sleepRow(3, "unspecified", october(12, 2), october(12, 3))
    ]
    let none = try await night(touching, gap: 0)
    #expect(none.map(\.asleepMinutes) == [240, 170])
    let clamped = try await night(exampleG(awake: false), gap: 100_000)
    #expect(clamped.count == 1)
    let negative = try await night(touching, gap: -5)
    #expect(negative.count == 2)
    let word = await failureWord { try await night(exampleA(), gap: .nan) }
    #expect(word == .invalid)
  }

  @Test func oneSourceCanBeChosen() async throws {
    let phone = try await night(exampleA(), source: "com.example.phone")
    #expect(phone.map(\.asleepMinutes) == [480])
    #expect(phone.map(\.inBedMinutes) == [490])
    let watch = try await night(exampleA(), source: "com.example.watch")
    #expect(watch.map(\.inBedMinutes) == [nil])
    let unknown = try await night(exampleA(), source: "com.example.ring")
    #expect(unknown.isEmpty)
    let word = await failureWord { try await night(exampleA(), source: "") }
    #expect(word == .invalid)
  }

  @Test func rawSleepSamplesKeepBothSourcesWhole() async throws {
    let store = FakeStore()
    store.add("sleep", exampleA())
    let page = try await makeHealth(store).samples(
      AHSamplesQuery(type: "sleep", range: AHRange(date: "2026-10-12")))
    #expect(page.samples.count == 7)
    #expect(Set(page.samples.compactMap(\.source)) == ["watch", "phone"])
    let phone = try #require(page.samples.first { $0.category == "inBed" })
    #expect(phone.start == october(11, 22, 55))
    #expect(phone.end == october(12, 7, 5))
    #expect(phone.value == nil)
  }

  @Test func threeQuartersOfTheLongestIsEnough() async throws {
    for (end, source) in [(october(12, 5), "watch"), (october(12, 4, 59), "phone")] {
      let sessions = try await night([
        sleepRow(1, "core", october(11, 23), end),
        sleepRow(2, "unspecified", october(11, 23), october(12, 7), "phone"),
      ])
      #expect(sessions.map(\.source) == [source])
    }
  }

  @Test func overlappingSamplesCountEachMinuteOnce() async throws {
    let sessions = try await night([
      sleepRow(1, "core", october(11, 23), october(12, 2)),
      sleepRow(2, "core", october(12, 1), october(12, 4)),
    ])
    #expect(sessions.map(\.asleepMinutes) == [300])
    #expect(sessions.map(\.coreMinutes) == [300])
    #expect(sessions.first?.stages.count == 1)
    #expect(sessions.first?.awakeMinutes == 0)
  }

  @Test func theStrongestStageWins() async throws {
    let stages = ["unspecified", "core", "rem", "deep", "awake"]
    let rows = stages.enumerated().map { index, stage in
      sleepRow(index, stage, october(12, index), october(12, 6))
    }
    let sessions = try await night(rows + [sleepRow(9, "core", october(12, 6), october(12, 7))])
    let session = try #require(sessions.first)
    #expect(session.stages.map(\.stage) == stages + ["core"])
  }

  @Test func twoDevicesWithOneBundleIdAreOneSource() async throws {
    let sessions = try await night([
      sleepRow(1, "unspecified", october(11, 23), october(12, 7), device: "Watch7,1"),
      sleepRow(2, "unspecified", october(11, 23), october(12, 7), device: "iPhone17,1"),
    ])
    #expect(sessions.map(\.asleepMinutes) == [480])
  }

  @Test func sourceOrderDoesNotChangeTheResult() async throws {
    let tied = [
      sleepRow(1, "unspecified", october(11, 23), october(12, 7), "beta"),
      sleepRow(2, "unspecified", october(11, 23), october(12, 7), "alpha"),
    ]
    for rows in [exampleA(), tied] {
      let forward = try await night(rows)
      let backward = try await night(rows.reversed())
      #expect(forward == backward)
    }
  }

  @Test func timeInBedCountsOnTheSessionItOverlapsMost() async throws {
    let sessions = try await night([
      sleepRow(1, "unspecified", october(11, 23), october(12, 7)),
      sleepRow(2, "unspecified", october(12, 13), october(12, 13, 40)),
      sleepRow(3, "inBed", october(11, 22), october(12, 13, 30), "phone"),
    ])
    #expect(sessions.map(\.inBedMinutes) == [930, nil])
  }

  @Test func aSessionTakesTheLastZoneRecorded() async throws {
    let sessions = try await night([
      sleepRow(1, "core", october(11, 23), october(12, 1), zone: "Europe/London"),
      sleepRow(2, "deep", october(12, 1), october(12, 2), zone: "Europe/Paris"),
      sleepRow(3, "core", october(12, 2), october(12, 3)),
    ])
    #expect(sessions.map(\.zone) == ["Europe/Paris"])
  }

  @Test func sleepReadsAroundTheRange() async throws {
    let store = FakeStore()
    let answer = try await makeHealth(store).sleep(
      AHSleepQuery(range: AHRange(date: "2026-10-12")))
    #expect(answer.sessions.isEmpty)
    #expect(answer.zone == paris)
    let filter = try #require(store.rowsCalls.first?.filter)
    #expect(filter.start == instant(october(12) - 36 * 3_600_000))
    #expect(filter.end == instant(october(13) + 24 * 3_600_000))
  }

  @Test func atMost31Days() async throws {
    let health = makeHealth(FakeStore())
    let start = local(paris, 2026, 6, 1)
    let month = AHRange(start: start, end: local(paris, 2026, 7, 2))
    let allowed = try await health.sleep(AHSleepQuery(range: month))
    #expect(allowed.sessions.isEmpty)
    let longer = AHRange(start: start, end: local(paris, 2026, 7, 3))
    let word = await failureWord { try await health.sleep(AHSleepQuery(range: longer)) }
    #expect(word == .tooLarge)
  }

  @Test func overTwentyThousandSamplesAreTooLarge() async {
    let rows = (0..<20_001).map { number in
      let start = october(11, 23) + Double(number) * 1000
      return sleepRow(number, "core", start, start + 1000)
    }
    let word = await failureWord { try await night(rows) }
    #expect(word == .tooLarge)
  }
}
