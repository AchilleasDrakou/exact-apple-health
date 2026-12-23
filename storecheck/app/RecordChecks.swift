import AppleHealthCore
import Foundation
import HealthKit

// Sleep, mindful minutes, stand hours, blood pressure and food, read and written.

enum RecordChecks {
  // MARK: Sleep

  private static func stage(
    _ stage: HKCategoryValueSleepAnalysis, _ start: String, _ end: String
  ) -> HKCategorySample {
    Plain.category(
      .sleepAnalysis, stage.rawValue, at(start), at(end), [HKMetadataKeyTimeZone: paris])
  }

  private static func session(_ date: String) async throws -> [AHSleepSession] {
    try await health.sleep(AHSleepQuery(range: day(date))).sessions
  }

  private static func minutes(_ session: AHSleepSession?) -> [Double?] {
    guard let session else { return [] }
    return [
      session.asleepMinutes, session.awakeMinutes, session.coreMinutes, session.deepMinutes,
      session.remMinutes, session.unspecifiedMinutes, session.inBedMinutes,
    ]
  }

  static func sleep(_ c: Checks) async throws {
    // A night with stages from 11 to 12 March, a nap on the 12th, a night in bed only, a night with
    // a break, and the night the clocks go back.
    let night = [
      stage(.inBed, "2025-03-11T22:55:00+01:00", "2025-03-12T07:05:00+01:00"),
      stage(.asleepCore, "2025-03-11T23:10:00+01:00", "2025-03-12T01:00:00+01:00"),
      stage(.asleepDeep, "2025-03-12T01:00:00+01:00", "2025-03-12T01:40:00+01:00"),
      stage(.awake, "2025-03-12T01:40:00+01:00", "2025-03-12T01:50:00+01:00"),
      stage(.asleepREM, "2025-03-12T01:50:00+01:00", "2025-03-12T02:30:00+01:00"),
      stage(.asleepCore, "2025-03-12T02:30:00+01:00", "2025-03-12T06:50:00+01:00"),
    ]
    try await Plain.store.save(
      night + [
        stage(.asleepUnspecified, "2025-03-12T13:00:00+01:00", "2025-03-12T13:40:00+01:00"),
        stage(.inBed, "2025-03-14T23:00:00+01:00", "2025-03-15T07:00:00+01:00"),
        stage(.asleepUnspecified, "2025-03-17T23:00:00+01:00", "2025-03-18T02:00:00+01:00"),
        stage(.asleepUnspecified, "2025-03-18T03:10:00+01:00", "2025-03-18T06:00:00+01:00"),
        stage(.asleepUnspecified, "2025-10-25T23:00:00+02:00", "2025-10-26T07:00:00+01:00"),
        stage(.awake, "2025-10-26T04:00:00+01:00", "2025-10-26T04:30:00+01:00"),
      ])

    let twelfth = try await session("2025-03-12")
    c.same(
      "a night and a nap: dates, start and end",
      twelfth.map { "\($0.date) \($0.start) \($0.end) \($0.zone ?? "none")" },
      [
        "2025-03-12 \(ms("2025-03-11T23:10:00+01:00")) \(ms("2025-03-12T06:50:00+01:00")) \(paris)",
        "2025-03-12 \(ms("2025-03-12T13:00:00+01:00")) \(ms("2025-03-12T13:40:00+01:00")) \(paris)",
      ])
    c.near(
      "the night: asleep, awake, core, deep, REM, unspecified and in bed", minutes(twelfth.first),
      [450, 10, 370, 40, 40, 0, 490])
    c.same(
      "the night: stages in order",
      twelfth.first?.stages.map { "\($0.stage) \($0.start) \($0.end)" } ?? [],
      zip(["core", "deep", "awake", "rem", "core"], night.dropFirst()).map {
        "\($0) \(ms($1.startDate)) \(ms($1.endDate))"
      })
    c.near(
      "the nap: asleep, awake, core, deep, REM, unspecified and in bed", minutes(twelfth.last),
      [40, nil, nil, nil, nil, 40, nil])
    let eleventh = try await session("2025-03-11")
    c.same("the night is not on the day it began", eleventh.count, 0)
    let bed = try await session("2025-03-15")
    c.near(
      "time in bed only is not sleep", minutes(bed.first), [nil, nil, nil, nil, nil, nil, 480])
    let halves = try await session("2025-03-18")
    c.near("a break of 70 minutes makes two sessions", halves.map(\.asleepMinutes), [180, 170])
    let joined = try await health.sleep(AHSleepQuery(range: day("2025-03-18"), gapMinutes: 90))
    c.near("the same with gapMinutes 90 is one", joined.sessions.map(\.asleepMinutes), [350])
    let back = try await session("2025-10-26")
    c.near(
      "the clocks go back: 9 hours, awake for 30 minutes on top of sleep", minutes(back.first),
      [510, 30, nil, nil, nil, 510, nil])
    let other = try await health.sleep(
      AHSleepQuery(range: day("2025-03-12"), sourceBundleId: "dev.example.other"))
    c.same("a source that recorded nothing has no sessions", other.sessions.count, 0)
    let own = try await health.sleep(
      AHSleepQuery(range: day("2025-03-12"), sourceBundleId: HKSource.default().bundleIdentifier))
    c.near("the source by its bundle id", own.sessions.map(\.asleepMinutes), [450, 40])

    let raw = try await samples("sleep", day("2025-03-11"))
    let bothDays = try await samples("sleep", day("2025-03-12"))
    c.same(
      "raw: what crosses midnight is in both days, whole",
      raw.map { "\($0.category ?? "none") \($0.start) \($0.end) \(text($0.value))" },
      night.prefix(2).map {
        "\($0.value == 0 ? "inBed" : "core") \(ms($0.startDate)) \(ms($0.endDate)) none"
      })
    c.same(
      "raw: every stage of the day", bothDays.map { $0.category ?? "none" },
      ["inBed", "core", "deep", "awake", "rem", "core", "unspecified"])
    await c.fails("sleep over 32 days", .tooLarge) {
      _ = try await health.sleep(
        AHSleepQuery(range: span("2025-03-01T00:00:00+01:00", "2025-04-02T00:00:00+02:00")))
    }
    c.skip("two sources in one night", "one app is one source, needs a real iPhone with a watch")

    // The other way round.
    let start = at("2025-03-20T23:00:00+01:00")
    let words = ["inBed", "unspecified", "awake", "core", "deep", "rem"]
    let ids = try await health.save(
      words.enumerated().map { index, word in
        let begin = ms(start) + Double(index) * 3_600_000
        return AHSampleInit(type: "sleep", start: begin, end: begin + 1_800_000, category: word)
      })
    let found = try await Plain.samples(
      HKCategoryType(.sleepAnalysis), start, start.addingTimeInterval(6 * 3600))
    c.same(
      "saved stages, by HealthKit's numbers",
      found.map { "\($0.uuid.uuidString) \(($0 as? HKCategorySample)?.value ?? -1)" },
      ids.enumerated().map { "\($1) \($0)" })
    await c.fails("saving sleep without a stage", .invalid) {
      _ = try await health.save([
        AHSampleInit(type: "sleep", start: ms(start), end: ms(start) + 60_000)
      ])
    }
  }

  // MARK: Mindful minutes and stand hours

  static func mindful(_ c: Checks) async throws {
    func session(_ start: String, _ end: String) -> HKCategorySample {
      Plain.category(.mindfulSession, 0, at(start), at(end))
    }
    try await Plain.store.save([
      session("2025-05-10T08:10:00+02:00", "2025-05-10T08:20:00+02:00"),
      session("2025-05-10T08:15:00+02:00", "2025-05-10T08:25:00+02:00"),
      session("2025-05-10T08:55:00+02:00", "2025-05-10T09:05:00+02:00"),
    ])
    let hour = span("2025-05-10T08:00:00+02:00", "2025-05-10T09:00:00+02:00")
    let one = try await buckets("mindfulMinutes", hour)
    c.near("overlapping sessions count once, cut at the edge", one.map(\.value), [20])
    let seconds = try await buckets("mindfulMinutes", hour, unit: "s")
    c.near("the same in seconds", seconds.map(\.value), [1200])
    let whole = try await buckets("mindfulMinutes", day("2025-05-10"))
    c.near("the day", whole.map(\.value), [25])
    let none = try await buckets("mindfulMinutes", day("2025-05-11"))
    c.near("a day without sessions is none", none.map(\.value), [nil])
    let raw = try await samples("mindfulMinutes", day("2025-05-10"))
    c.near("raw lengths in minutes", raw.map(\.value), [10, 10, 10])

    let start = at("2025-05-12T08:00:00+02:00")
    let ids = try await health.save([
      AHSampleInit(type: "mindfulMinutes", start: ms(start), end: ms(start) + 420_000)
    ])
    let found = try await Plain.samples(
      HKCategoryType(.mindfulSession), start, start.addingTimeInterval(3600))
    c.same(
      "a saved session",
      found.map {
        "\($0.uuid.uuidString) \($0.endDate.timeIntervalSince($0.startDate))"
          + " \(($0 as? HKCategorySample)?.value ?? -1)"
      }, ids.map { "\($0) 420.0 0" })
    await c.fails("a session without an end", .invalid) {
      _ = try await health.save([AHSampleInit(type: "mindfulMinutes", start: ms(start))])
    }

    let hours = try await buckets("standHours", day("2025-05-10"))
    if Plain.mayWrite(HKCategoryType(.appleStandHour)) {
      try await Plain.store.save([
        Plain.category(
          .appleStandHour, 0, at("2025-05-13T09:00:00+02:00"), at("2025-05-13T10:00:00+02:00")),
        Plain.category(
          .appleStandHour, 1, at("2025-05-13T10:00:00+02:00"), at("2025-05-13T11:00:00+02:00")),
      ])
      let stood = try await buckets("standHours", day("2025-05-13"), "PT1H")
      c.near(
        "stand hours: stood, idle and nothing", stood.map(\.value), sparse(24, [9: 1, 10: 0]))
    } else {
      c.skip("stand hours: stood and idle", "no app may write this type, needs a real iPhone")
    }
    c.near("stand hours: no records are none", hours.map(\.value), [nil])
  }

  // MARK: Blood pressure

  private static func parts(_ sample: AHSample?) -> [String] {
    (sample?.parts ?? []).map { "\($0.type) \($0.value) \($0.unit)" }.sorted()
  }

  private static func counts(
    _ ids: [HKQuantityTypeIdentifier], _ start: Date
  ) async throws -> [Int] {
    var counts: [Int] = []
    for id in ids {
      counts.append(try await Plain.quantities(id, start, start.addingTimeInterval(3600)).count)
    }
    return counts
  }

  static func pressure(_ c: Checks, tag: String) async throws {
    guard Plain.asksPressure else { return c.skip("saving and reading blood pressure", Plain.noPressure) }
    let seed = Plain.pressure(120, 80, at("2025-05-11T08:00:00+02:00"))
    try await Plain.store.save(seed)
    let read = try await samples("bloodPressure", day("2025-05-11"))
    c.same(
      "a known reading", read.map { "\($0.id) \($0.start) \(text($0.value))" },
      ["\(seed.uuid.uuidString) \(ms(seed.startDate)) none"])
    c.same(
      "both parts", parts(read.first),
      ["bloodPressureDiastolic 80.0 mmHg", "bloodPressureSystolic 120.0 mmHg"])
    for (word, mmHg, kPa) in [
      ("bloodPressureSystolic", 120.0, 15.998686), ("bloodPressureDiastolic", 80.0, 10.665791),
    ] {
      let own = try await samples(word, day("2025-05-11"))
      let metric = try await samples(word, day("2025-05-11"), unit: "kPa")
      let average = try await buckets(word, day("2025-05-11"))
      c.near("\(word): alone, and its average", own.map(\.value) + average.map(\.value), [mmHg, mmHg])
      c.near("\(word) in kPa", metric.map(\.value), [kPa], within: 1e-5)
    }

    let start = at("2025-05-12T08:00:00+02:00")
    let types: [HKQuantityTypeIdentifier] = [.bloodPressureSystolic, .bloodPressureDiastolic]
    func save(_ systolic: Double, version: Double) async throws -> [String] {
      try await health.save([
        AHSampleInit(
          type: "bloodPressure", start: ms(start),
          parts: [
            AHPart(type: "bloodPressureSystolic", value: systolic, unit: "mmHg"),
            AHPart(type: "bloodPressureDiastolic", value: 10, unit: "kPa"),
          ], syncId: "pressure-\(tag)", syncVersion: version)
      ])
    }
    func saved() async throws -> [String] {
      let mmHg = HKUnit.millimeterOfMercury()
      return try await Plain.samples(
        HKCorrelationType(.bloodPressure), start, start.addingTimeInterval(3600)
      ).compactMap { $0 as? HKCorrelation }.map { reading in
        let numbers = types.map { type in
          let part = reading.objects(for: HKQuantityType(type)).first as? HKQuantitySample
          return part.map { "\(Int($0.quantity.doubleValue(for: mmHg).rounded()))" } ?? "none"
        }
        return "\(reading.uuid.uuidString) \(numbers.joined(separator: "/"))"
      }
    }
    let first = try await save(131, version: 1)
    var found = try await saved()
    c.same("an app may save blood pressure", found, first.map { "\($0) 131/75" })
    let second = try await save(133, version: 2)
    found = try await saved()
    c.same("a higher syncVersion replaces the reading", found, second.map { "\($0) 133/75" })
    let kept = try await counts(types, start)
    c.same("and its parts", kept, [1, 1])
    let deleted = try await health.delete(type: "bloodPressure", ids: second)
    let left = try await counts(types, start)
    c.same("deleting it deletes its parts, and counts one", [deleted] + left, [1, 0, 0])

    // What HealthKit does when only the reading is deleted, without our help.
    let alone = Plain.pressure(111, 71, at("2025-05-12T12:00:00+02:00"))
    try await Plain.store.save(alone)
    try await Plain.store.delete(alone)
    let orphans = try await counts(types, alone.startDate)
    c.saw(
      "parts that HealthKit leaves behind when only the reading is deleted",
      "systolic \(orphans[0]), diastolic \(orphans[1])")
    await c.fails("blood pressure with one part", .invalid) {
      _ = try await health.save([
        AHSampleInit(
          type: "bloodPressure", start: ms(start),
          parts: [AHPart(type: "bloodPressureSystolic", value: 120, unit: "mmHg")])
      ])
    }
  }

  // MARK: Food

  static func food(_ c: Checks) async throws {
    let noon = at("2025-05-13T12:00:00+02:00")
    let seed = HKCorrelation(
      type: HKCorrelationType(.food), start: noon, end: noon,
      objects: [
        Plain.quantity(.dietaryProtein, 12.5, .gram(), noon),
        Plain.quantity(.dietaryCaffeine, 95, .gramUnit(with: .milli), noon),
        Plain.quantity(.dietaryEnergyConsumed, 300, .kilocalorie(), noon),
      ], metadata: [HKMetadataKeyFoodType: "Oatmeal"])
    try await Plain.store.save(seed)
    let read = try await samples("food", day("2025-05-13"))
    c.same(
      "a known food", read.map { "\($0.id) \($0.name ?? "none") \($0.start)" },
      ["\(seed.uuid.uuidString) Oatmeal \(ms(noon))"])
    let own = (read.first?.parts ?? []).sorted { $0.type < $1.type }
    c.same(
      "its parts", own.map { "\($0.type) \($0.unit)" },
      ["caffeine g", "dietaryEnergy kcal", "protein g"])
    c.near("the numbers of its parts", own.map { $0.value }, [0.095, 300, 12.5])
    let protein = try await buckets("protein", day("2025-05-13"))
    c.near("its protein counts in the day", protein.map(\.value), [12.5])

    let start = at("2025-05-14T12:00:00+02:00")
    let ids = try await health.save([
      AHSampleInit(
        type: "food", start: ms(start), name: "Lentil soup",
        parts: [
          AHPart(type: "protein", value: 18_000, unit: "mg"),
          AHPart(type: "dietaryEnergy", value: 1046, unit: "kJ"),
        ])
    ])
    let end = start.addingTimeInterval(3600)
    let saved = try await Plain.samples(HKCorrelationType(.food), start, end)
    c.same(
      "a saved food",
      saved.map {
        "\($0.uuid.uuidString) \($0.metadata?[HKMetadataKeyFoodType] as? String ?? "none")"
      }, ids.map { "\($0) Lentil soup" })
    let grams = try await Plain.quantities(.dietaryProtein, start, end)
    let energy = try await Plain.quantities(.dietaryEnergyConsumed, start, end)
    c.near(
      "its saved parts",
      grams.map { $0.quantity.doubleValue(for: .gram()) }
        + energy.map { $0.quantity.doubleValue(for: .kilocalorie()) }, [18, 250])
    let deleted = try await health.delete(type: "food", ids: ids)
    let left = try await counts([.dietaryProtein, .dietaryEnergyConsumed], start)
    c.same("deleting it deletes its parts, and counts one", [deleted] + left, [1, 0, 0])
    await c.fails("food without a name", .invalid) {
      _ = try await health.save([
        AHSampleInit(
          type: "food", start: ms(start), parts: [AHPart(type: "protein", value: 1, unit: "g")])
      ])
    }
    c.skip(
      "food when only some nutrients were asked for",
      "an app always sees what it wrote itself, needs data from a second app")
  }
}
