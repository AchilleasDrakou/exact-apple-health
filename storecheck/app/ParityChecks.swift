import AppleHealthCore
import CoreLocation
import Foundation
import HealthKit

// react-native-health 1.19.0 and AppleHealthCore on the same samples, which plain HealthKit wrote.
// Its answers and ours are both compared with literals, so that two wrong answers cannot agree.

enum ParityChecks {
  private static let theirs = Theirs()

  /// Its methods for one day use the device's zone, so ours is asked for the same.
  private static let device = TimeZone.current.identifier

  // MARK: The table

  /// A method that lists samples of one quantity, in the unit it answers in by itself.
  private struct Listing {
    let method: String
    let word: String
    /// The first seed in its unit.
    let value: Double
    /// The unit in which we answer the same number, times `share`.
    let unit: String
    /// 100 where it answers a share from 0 to 1. docs/API.md has shares from 0 to 100 everywhere.
    var share: Double = 1
  }

  private static let listings: [Listing] = [
    Listing(method: "getWeightSamples", word: "weight", value: 176.36980974790205, unit: "lb"),
    Listing(method: "getHeightSamples", word: "height", value: 70.07874015748031, unit: "in"),
    Listing(
      method: "getWaistCircumferenceSamples", word: "waistCircumference", value: 33.07086614173228,
      unit: "in"),
    Listing(method: "getPeakFlowSamples", word: "peakFlow", value: 480, unit: "L/min"),
    Listing(method: "getBmiSamples", word: "bmi", value: 25.2, unit: "count"),
    Listing(
      method: "getBodyFatPercentageSamples", word: "bodyFat", value: 0.185, unit: "percent", share: 100),
    Listing(method: "getLeanBodyMassSamples", word: "leanBodyMass", value: 143.3004704201704, unit: "lb"),
    Listing(method: "getBodyTemperatureSamples", word: "bodyTemperature", value: 36.6, unit: "degC"),
    Listing(
      method: "getBloodAlcoholContentSamples", word: "bloodAlcohol", value: 0.0005, unit: "percent",
      share: 100),
    Listing(method: "getHeartRateSamples", word: "heartRate", value: 62, unit: "count/min"),
    Listing(method: "getRestingHeartRate", word: "restingHeartRate", value: 48, unit: "count/min"),
    Listing(method: "getRestingHeartRateSamples", word: "restingHeartRate", value: 48, unit: "count/min"),
    Listing(
      method: "getWalkingHeartRateAverage", word: "walkingHeartRateAverage", value: 90, unit: "count/min"),
    Listing(
      method: "getHeartRateVariabilitySamples", word: "heartRateVariability", value: 0.055, unit: "s"),
    Listing(method: "getVo2MaxSamples", word: "vo2Max", value: 42.5, unit: "ml/(kg*min)"),
    Listing(method: "getRespiratoryRateSamples", word: "respiratoryRate", value: 15, unit: "count/min"),
    Listing(
      method: "getOxygenSaturationSamples", word: "oxygenSaturation", value: 0.97, unit: "percent",
      share: 100),
    Listing(
      method: "getBloodGlucoseSamples", word: "bloodGlucose", value: 4.995673746534, unit: "mmol/L"),
    Listing(method: "getInsulinDeliverySamples", word: "insulin", value: 4, unit: "IU"),
    Listing(
      method: "getEnvironmentalAudioExposure", word: "environmentalAudio", value: 65, unit: "dBASPL"),
    Listing(method: "getHeadphoneAudioExposure", word: "headphoneAudio", value: 72, unit: "dBASPL"),
    Listing(method: "getEnergyConsumedSamples", word: "dietaryEnergy", value: 500, unit: "kcal"),
    Listing(method: "getProteinSamples", word: "protein", value: 31.5, unit: "g"),
    Listing(method: "getFiberSamples", word: "fiber", value: 7.6, unit: "g"),
    Listing(method: "getTotalFatSamples", word: "fatTotal", value: 18.1, unit: "g"),
    Listing(method: "getCarbohydratesSamples", word: "carbohydrates", value: 45, unit: "g"),
    Listing(method: "getWaterSamples", word: "water", value: 0.25, unit: "L"),
  ]

  /// Quantities it answers as a total for a day or for buckets.
  private static let totalled = [
    "steps", "distance", "distanceCycling", "distanceSwimming", "flightsClimbed", "activeEnergy",
    "basalEnergy",
  ]

  private static func entry(_ word: String) throws -> Quantity {
    guard let row = Quantity.all.first(where: { $0.word == word }) else {
      throw Missing(what: "no \(word) in the table")
    }
    return row
  }

  // MARK: Rows as text

  private static func options(_ start: String, _ end: String) -> [String: Any] {
    ["startDate": Theirs.text(at(start)), "endDate": Theirs.text(at(end)), "ascending": true]
  }

  private static func line(_ row: [String: Any]) -> String {
    "\(row["id"] ?? "no id") \(text(Theirs.ms(row["startDate"]))) \(text(Theirs.ms(row["endDate"])))"
  }

  private static func line(_ sample: AHSample) -> String {
    "\(sample.id) \(sample.start) \(sample.end)"
  }

  private static func line(_ seed: HKSample) -> String {
    "\(seed.uuid.uuidString) \(ms(seed.startDate)) \(ms(seed.endDate))"
  }

  private static func numbers(_ rows: [[String: Any]]) -> [Double?] {
    rows.map { Theirs.number($0["value"]) }
  }

  // MARK: Lists of samples. Seeds what `days`, `periods` and `latest` read too.

  static func listed(_ c: Checks) async throws {
    let ten = at("2024-08-05T10:00:00Z")
    let eleven = at("2024-08-05T11:00:00Z")
    let noon = at("2024-08-05T12:00:00Z")
    let typed: [String: Any] = [HKMetadataKeyWasUserEntered: true]
    var words = totalled
    for listing in listings where !words.contains(listing.word) { words.append(listing.word) }
    var seeds: [String: [HKQuantitySample]] = [:]
    for word in words {
      let row = try entry(word)
      if Plain.mayWrite(row.id) {
        seeds[word] = [row.sample(at: ten), row.sample(at: eleven, times: 0.5)]
      }
    }
    try await Plain.store.save(Array(seeds.values.joined()))
    try await Plain.store.save([
      Plain.quantity(.stepCount, 100, .count(), noon, noon.addingTimeInterval(600), typed),
      Plain.quantity(.dietaryWater, 0.1, .liter(), noon, noon.addingTimeInterval(600), typed),
    ])
    try await theirs.start()

    let window = options("2024-08-05T09:00:00Z", "2024-08-05T11:30:00Z")
    let range = span("2024-08-05T09:00:00Z", "2024-08-05T11:30:00Z", "UTC")
    for listing in listings {
      let name = "\(listing.method) and \(listing.word)"
      await c.attempt(name) {
        let rows = try await theirs.rows(listing.method, window)
        let own = try await samples(listing.word, range, unit: listing.unit)
        guard let known = seeds[listing.word] else {
          c.same("\(name): neither has any", [rows.count, own.count], [0, 0])
          c.skip("\(name): known samples", "no app may write this type, needs a real iPhone")
          return
        }
        c.same("\(listing.method): theirs, ids and dates", rows.map { line($0) }, known.map { line($0) })
        c.same("\(listing.method): ours, ids and dates", own.map { line($0) }, known.map { line($0) })
        let values = [listing.value, listing.value * 0.5]
        c.near("\(listing.method): theirs, values", numbers(rows), values)
        let times = listing.share == 1 ? "the same" : "100 times theirs"
        c.near(
          "\(listing.method): ours in \(listing.unit), \(times)", own.map(\.value),
          values.map { $0 * listing.share })
      }
    }

    // A range that begins inside the first sample, which lasts ten minutes.
    if let known = seeds["insulin"] {
      let rows = try await theirs.rows(
        "getInsulinDeliverySamples", options("2024-08-05T10:05:00Z", "2024-08-05T11:30:00Z"))
      let own = try await samples(
        "insulin", span("2024-08-05T10:05:00Z", "2024-08-05T11:30:00Z", "UTC"))
      c.same("a sample that began before the range: theirs drops it", rows.map { line($0) }, [line(known[1])])
      c.same(
        "a sample that began before the range: ours has it", own.map { line($0) }, known.map { line($0) })
    }
  }

  // MARK: One day

  static func days(_ c: Checks) async throws {
    let table: [(method: String, word: String, unit: String, all: Double, recorded: Double)] = [
      ("getStepCount", "steps", "count", 1951, 1851),
      ("getDistanceWalkingRunning", "distance", "m", 2414.016, 2414.016),
      ("getDistanceCycling", "distanceCycling", "m", 15_000, 15_000),
      ("getDistanceSwimming", "distanceSwimming", "m", 75, 75),
      ("getFlightsClimbed", "flightsClimbed", "count", 10.5, 10.5),
      ("getWater", "water", "L", 0.475, 0.375),
    ]
    let noon = at("2024-08-05T10:00:00Z")
    let empty = at("2024-08-02T10:00:00Z")
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = TimeZone.current
    func date(_ moment: Date) -> String {
      let parts = calendar.dateComponents([.year, .month, .day], from: moment)
      return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
    }
    func total(_ method: String, _ moment: Date, manual: Bool) async throws -> Double? {
      let options: [String: Any] = [
        "date": Theirs.text(moment), "includeManuallyAdded": manual,
      ]
      let answer = try await theirs.value(method, options)
      return Theirs.number((answer as? [String: Any])?["value"])
    }
    var readsNoData = false
    for (method, word, unit, all, recorded) in table {
      await c.attempt(method) {
        for (manual, value) in [(true, all), (false, recorded)] {
          let name = "\(method), \(manual ? "with" : "without") typed-in samples"
          let their = try await total(method, noon, manual: manual)
          let own = try await buckets(word, day(date(noon), device), unit: unit, includeManual: manual)
          c.near("\(name): theirs", their, value)
          c.near("\(name): ours", own.map(\.value), [value])
        }
        // It knows an empty day by HealthKit's English error text. Without that text getWater ends the
        // app, so it is only called once another method has shown that the text is still the same.
        let own = try await buckets(word, day(date(empty), device), unit: unit)
        c.near("\(method), a day without data: ours is none", own.map(\.value), [nil])
        if method == "getWater", !readsNoData {
          c.skip("getWater, a day without data: theirs", "it would end the app with this error text")
          return
        }
        let their = try await total(method, empty, manual: true)
        readsNoData = readsNoData || their == 0
        c.near("\(method), a day without data: theirs is 0", their, 0)
      }
    }
  }

  // MARK: Buckets

  static func periods(_ c: Checks) async throws {
    let table: [(method: String, word: String, unit: String, values: [Int: Double])] = [
      ("getDailyStepCountSamples", "steps", "count", [1: 1234, 2: 617, 3: 100]),
      ("getDailyDistanceWalkingRunningSamples", "distance", "m", [1: 1609.344, 2: 804.672]),
      ("getDailyDistanceCyclingSamples", "distanceCycling", "m", [1: 10_000, 2: 5000]),
      ("getDailyDistanceSwimmingSamples", "distanceSwimming", "m", [1: 50, 2: 25]),
      ("getDailyFlightsClimbedSamples", "flightsClimbed", "count", [1: 7, 2: 3.5]),
      ("getActiveEnergyBurned", "activeEnergy", "kcal", [1: 100, 2: 50]),
      ("getBasalEnergyBurned", "basalEnergy", "kcal", [1: 100, 2: 50]),
      ("getAppleExerciseTime", "exerciseTime", "s", [:]),
      ("getAppleStandTime", "standTime", "s", [:]),
    ]
    let start = ms("2024-08-05T09:00:00Z")
    let window = options("2024-08-05T09:00:00Z", "2024-08-05T14:00:00Z")
    let range = span("2024-08-05T09:00:00Z", "2024-08-05T14:00:00Z", "UTC")
    for (method, word, unit, values) in table {
      await c.attempt(method) {
        let rows = try await theirs.rows(method, window)
        let own = try await buckets(word, range, "PT1H", unit: unit)
        let hours = values.keys.sorted()
        c.same(
          "\(method): theirs, only the hours with data", rows.map { text(Theirs.ms($0["startDate"])) },
          hours.map { "\(start + Double($0) * 3_600_000)" })
        c.near("\(method): theirs, values", numbers(rows), hours.map { values[$0] })
        c.near("\(method): ours, every hour, empty ones are none", own.map(\.value), sparse(5, values))
        if values.isEmpty {
          c.skip("\(method): known values", "no app may write this type, needs a real iPhone")
        }
      }
    }
    var without = window
    without["includeManuallyAdded"] = false
    let rows = try await theirs.rows("getDailyStepCountSamples", without)
    let own = try await buckets("steps", range, "PT1H", unit: "count", includeManual: false)
    c.near("steps by the hour without typed-in samples: theirs", numbers(rows), [1234, 617])
    c.near(
      "steps by the hour without typed-in samples: ours", own.map(\.value), sparse(5, [1: 1234, 2: 617]))
  }

  // MARK: The latest

  static func latest(_ c: Checks) async throws {
    let table: [(method: String, word: String, unit: String)] = [
      ("getLatestWeight", "weight", "lb"), ("getLatestHeight", "height", "in"),
      ("getLatestWaistCircumference", "waistCircumference", "in"),
      ("getLatestPeakFlow", "peakFlow", "L/min"), ("getLatestBmi", "bmi", "count"),
      // This one is 0 to 100, unlike its list.
      ("getLatestBodyFatPercentage", "bodyFat", "percent"),
      ("getLatestLeanBodyMass", "leanBodyMass", "lb"),
      ("getLatestBloodAlcoholContent", "bloodAlcohol", "fraction"),
    ]
    for (method, word, unit) in table {
      await c.attempt(method) {
        let row = try entry(word)
        // The newest in the whole store, by HealthKit itself.
        let all = try await Plain.quantities(row.id, .distantPast, .distantFuture)
        guard let known = all.last else {
          c.skip(method, "nothing to read, and theirs can end the app then")
          return
        }
        let answer = try await theirs.value(method, [String: Any]()) as? [String: Any] ?? [:]
        let own = try await health.samples(
          AHSamplesQuery(type: word, order: "newest", limit: 1, unit: unit)
        ).samples.first
        c.same(
          "\(method): theirs and ours are HealthKit's newest",
          [text(Theirs.ms(answer["startDate"])), "\(text(own?.start)) \(own?.id ?? "none")"],
          ["\(ms(known.startDate))", "\(ms(known.startDate)) \(known.uuid.uuidString)"])
        c.near("\(method): the same value", own?.value, Theirs.number(answer["value"]))
      }
    }
  }

  // MARK: Sleep, mindful minutes and blood pressure

  static func records(_ c: Checks) async throws {
    let start = at("2024-08-05T20:00:00Z")
    // By HealthKit's numbers: in bed, unspecified, awake, core, deep, REM.
    let stages: [(value: Int, theirs: String, ours: String)] = [
      (3, "CORE", "core"), (4, "DEEP", "deep"), (5, "REM", "rem"), (2, "AWAKE", "awake"),
      (1, "ASLEEP", "unspecified"), (0, "INBED", "inBed"),
    ]
    let night = stages.enumerated().map { index, stage in
      Plain.category(
        .sleepAnalysis, stage.value, start.addingTimeInterval(Double(index) * 3600),
        start.addingTimeInterval(Double(index + 1) * 3600))
    }
    try await Plain.store.save(night)
    let rows = try await theirs.rows(
      "getSleepSamples", options("2024-08-05T19:00:00Z", "2024-08-06T06:00:00Z"))
    let own = try await samples("sleep", span("2024-08-05T19:00:00Z", "2024-08-06T06:00:00Z", "UTC"))
    c.same(
      "getSleepSamples: theirs", rows.map { "\(line($0)) \($0["value"] ?? "none")" },
      zip(night, stages).map { "\(line($0)) \($1.theirs)" })
    c.same(
      "getSleepSamples: ours", own.map { "\(line($0)) \($0.category ?? "none")" },
      zip(night, stages).map { "\(line($0)) \($1.ours)" })
    let cut = try await theirs.rows(
      "getSleepSamples", options("2024-08-05T20:30:00Z", "2024-08-06T06:00:00Z"))
    let whole = try await samples("sleep", span("2024-08-05T20:30:00Z", "2024-08-06T06:00:00Z", "UTC"))
    c.same(
      "a night that began before the range: theirs drops its start", cut.map { line($0) },
      night.dropFirst().map { line($0) })
    c.same(
      "a night that began before the range: ours has all of it", whole.map { line($0) },
      night.map { line($0) })

    let sat = [("2024-08-05T10:00:00Z", 15.0), ("2024-08-05T11:00:00Z", 5.0)].map { start, minutes in
      Plain.category(.mindfulSession, 0, at(start), at(start).addingTimeInterval(minutes * 60))
    }
    try await Plain.store.save(sat)
    let sessions = try await theirs.rows(
      "getMindfulSession", options("2024-08-05T09:00:00Z", "2024-08-05T13:00:00Z"))
    let mindful = try await health.samples(
      AHSamplesQuery(
        type: "mindfulMinutes", range: span("2024-08-05T09:00:00Z", "2024-08-05T13:00:00Z", "UTC"),
        order: "newest"))
    c.same(
      "getMindfulSession: theirs, start and end, always newest first",
      sessions.map { "\(text(Theirs.ms($0["startDate"]))) \(text(Theirs.ms($0["endDate"])))" },
      sat.reversed().map { "\(ms($0.startDate)) \(ms($0.endDate))" })
    c.same("getMindfulSession: ours", mindful.samples.map { line($0) }, sat.reversed().map { line($0) })
    c.near("getMindfulSession: ours has the minutes", mindful.samples.map(\.value), [5, 15])

    guard Plain.asksPressure else { return c.skip("getBloodPressureSamples", Plain.noPressure) }
    let known = [
      Plain.pressure(121, 79, at("2024-08-05T10:00:00Z")),
      Plain.pressure(118, 76, at("2024-08-05T11:00:00Z")),
    ]
    try await Plain.store.save(known)
    let readings = try await theirs.rows(
      "getBloodPressureSamples", options("2024-08-05T09:00:00Z", "2024-08-05T13:00:00Z"))
    let pressure = try await samples(
      "bloodPressure", span("2024-08-05T09:00:00Z", "2024-08-05T13:00:00Z", "UTC"))
    let numbers: [Double?] = [121, 79, 118, 76]
    c.near(
      "getBloodPressureSamples: theirs",
      Array(
        readings.map { reading -> [Double?] in
          [
            Theirs.number(reading["bloodPressureSystolicValue"]),
            Theirs.number(reading["bloodPressureDiastolicValue"]),
          ]
        }.joined()), numbers)
    c.near(
      "getBloodPressureSamples: ours",
      Array(
        pressure.map { reading -> [Double?] in
          ["bloodPressureSystolic", "bloodPressureDiastolic"].map { word in
            reading.parts.first { $0.type == word }?.value
          }
        }.joined()), numbers)
    c.same("getBloodPressureSamples: ours has ids", pressure.map { line($0) }, known.map { line($0) })
  }

  // MARK: Workouts

  static func workouts(_ c: Checks) async throws {
    let first = at("2024-08-06T10:00:00Z")
    let path = (0..<3).map { index in
      Plain.point(48.85 + Double(index) * 0.001, 2.35, first.addingTimeInterval(Double(index + 1) * 60))
    }
    let run = try await Plain.run(
      start: first, end: first.addingTimeInterval(1800), kilocalories: 300, metres: 4828.032,
      events: [], metadata: [HKMetadataKeyIndoorWorkout: false], routes: [path]
    ).workout
    let second = at("2024-08-06T12:00:00Z")
    let typed = try await Plain.run(
      start: second, end: second.addingTimeInterval(600), kilocalories: 80, metres: 1609.344,
      events: [], metadata: [HKMetadataKeyWasUserEntered: true], routes: []
    ).workout
    let bare = HKWorkout(
      activityType: .yoga, start: at("2024-08-06T14:00:00Z"), end: at("2024-08-06T14:30:00Z"))
    try await Plain.store.save(bare)

    let window = options("2024-08-06T09:00:00Z", "2024-08-06T23:00:00Z")
    let end = ms("2024-08-06T23:00:00Z")
    let answer = try await theirs.value("getAnchoredWorkouts", window) as? [String: Any] ?? [:]
    let rows = (answer["data"] as? [[String: Any]] ?? []).sorted {
      (Theirs.ms($0["start"]) ?? 0) < (Theirs.ms($1["start"]) ?? 0)
    }
    let drained = try await drain("workouts", start: ms("2024-08-06T09:00:00Z"))
    let own = drained.workouts.filter { $0.start < end }.sorted { $0.start < $1.start }
    let both = rows.filter { $0["id"] as? String != bare.uuid.uuidString }
    c.same(
      "getAnchoredWorkouts: theirs, with `tracked`",
      both.map {
        "\($0["id"] ?? "none") \($0["activityName"] ?? "none") \(text(Theirs.ms($0["start"])))"
          + " \(text(Theirs.ms($0["end"]))) \(($0["tracked"] as? NSNumber)?.boolValue ?? false)"
      },
      [
        "\(run.uuid.uuidString) Running \(ms(first)) \(ms(first) + 1_800_000) true",
        "\(typed.uuid.uuidString) Running \(ms(second)) \(ms(second) + 600_000) false",
      ])
    c.same(
      "getAnchoredWorkouts: ours, with `manual`, and the one without metadata",
      own.map { "\($0.id) \($0.activity) \($0.start) \($0.end) \($0.manual)" },
      [
        "\(run.uuid.uuidString) running \(ms(first)) \(ms(first) + 1_800_000) false",
        "\(typed.uuid.uuidString) running \(ms(second)) \(ms(second) + 600_000) true",
        "\(bare.uuid.uuidString) yoga \(ms(bare.startDate)) \(ms(bare.endDate)) false",
      ])
    c.near(
      "getAnchoredWorkouts: theirs, seconds, kcal and miles",
      Array(
        both.map { row -> [Double?] in
          ["duration", "calories", "distance"].map { Theirs.number(row[$0]) }
        }.joined()), [1800, 300, 3, 600, 80, 1])
    c.near(
      "getAnchoredWorkouts: ours, seconds, kcal and metres",
      Array(own.prefix(2).map { run -> [Double?] in [run.duration, run.energy, run.distance] }.joined()),
      [1800, 300, 4828.032, 600, 80, 1609.344])
    c.saw(
      "getAnchoredWorkouts: theirs, a workout without metadata",
      both.count == rows.count ? "left out" : "listed")

    // The next call after a deletion.
    try await Plain.store.delete(typed)
    var next = window
    next["anchor"] = answer["anchor"]
    let later = try await theirs.value("getAnchoredWorkouts", next) as? [String: Any] ?? [:]
    c.same(
      "getAnchoredWorkouts after a deletion: theirs does not say it",
      [later.keys.sorted().joined(separator: " "), "\((later["data"] as? [Any])?.count ?? -1) rows"],
      ["anchor data", "0 rows"])
    let gone = try await drain("workouts", after: drained.next)
    c.same("getAnchoredWorkouts after a deletion: ours does", gone.deleted, [typed.uuid.uuidString])

    let route =
      try await theirs.value("getWorkoutRouteSamples", ["id": run.uuid.uuidString])
      as? [String: Any] ?? [:]
    let places = (route["data"] as? [String: Any])?["locations"] as? [[String: Any]] ?? []
    let points = try await health.route(id: run.uuid.uuidString, limit: nil, after: nil).points
    let known: [Double?] = Array(
      path.map { point -> [Double?] in
        [
          point.coordinate.latitude, point.coordinate.longitude, point.altitude, point.speed,
          ms(point.timestamp),
        ]
      }.joined())
    c.near(
      "getWorkoutRouteSamples: theirs",
      Array(
        places.map { place -> [Double?] in
          ["latitude", "longitude", "altitude", "speed"].map { Theirs.number(place[$0]) }
            + [Theirs.ms(place["timestamp"])]
        }.joined()), known, within: 1e-9)
    c.near(
      "getWorkoutRouteSamples: ours",
      Array(
        points.map { point -> [Double?] in
          [point.latitude, point.longitude, point.altitudeMeters, point.metersPerSecond, point.at]
        }.joined()), known, within: 1e-9)
    let unknown = UUID().uuidString
    c.saw(
      "getWorkoutRouteSamples of an unknown workout: theirs, within 3 seconds",
      said(await theirs.ask("getWorkoutRouteSamples", ["id": unknown], within: 3)))
    await c.fails("getWorkoutRouteSamples of an unknown workout: ours", .notFound) {
      _ = try await health.route(id: unknown, limit: nil, after: nil)
    }
  }

  private static func said(_ answer: Theirs.Answer) -> String {
    switch answer {
    case .value(let value): return "answered \(value)"
    case .failed(let message): return "failed: \(message)"
    case .raised(let text): return "raised \(text)"
    case .silent: return "never called back"
    }
  }

  // MARK: Permissions and profile

  static func status(_ c: Checks) async throws {
    let answer =
      try await theirs.value(
        "getAuthStatus", ["permissions": ["read": ["RestingHeartRate"], "write": ["StepCount"]]])
      as? [String: Any] ?? [:]
    let permissions = answer["permissions"] as? [String: Any] ?? [:]
    let write = Plain.store.authorizationStatus(for: HKQuantityType(.restingHeartRate)).rawValue
    c.same(
      "getAuthStatus: theirs gives the write status for a read",
      [permissions["read"] as? [Int] ?? [], permissions["write"] as? [Int] ?? []], [[write], [2]])
    let own = try await health.status(read: ["restingHeartRate"], write: ["steps"])
    c.same(
      "getAuthStatus: ours says unknown for a read",
      own.types.map(\.read.rawValue) + own.writes.map(\.write.rawValue), ["unknown", "granted"])

    let profile = try await health.profile()
    for (method, value) in [("getBiologicalSex", profile.sex), ("getBloodType", profile.bloodType)] {
      let their = try await theirs.value(method, [String: Any]()) as? [String: Any]
      c.same(
        "\(method): theirs says `unknown` where ours is none", their?["value"] as? String,
        value ?? "unknown")
    }
    let birth = try await theirs.value("getDateOfBirth", [String: Any]()) as? [String: Any]
    c.same(
      "getDateOfBirth: both set, or both not", birth?["value"] is String, profile.birthDate != nil)
  }

  // MARK: Theirs saves, ours reads

  static func theirSaves(_ c: Checks) async throws {
    let start = at("2024-08-07T10:00:00Z")
    let end = start.addingTimeInterval(600)
    let one: [String: Any] = ["startDate": Theirs.text(start)]
    let other: [String: Any] = ["date": Theirs.text(start)]
    let two: [String: Any] = ["startDate": Theirs.text(start), "endDate": Theirs.text(end)]
    let table: [(method: String, options: [String: Any], when: [String: Any], word: String, own: Double)] = [
      ("saveWeight", ["value": 80, "unit": "kg"], one, "weight", 80),
      ("saveHeight", ["value": 178, "unit": "cm"], other, "height", 1.78),
      ("saveWaistCircumference", ["value": 84, "unit": "cm"], other, "waistCircumference", 0.84),
      ("savePeakFlow", ["value": 480], other, "peakFlow", 480),
      ("saveBmi", ["value": 25.2], other, "bmi", 25.2),
      ("saveBodyFatPercentage", ["value": 18.5], other, "bodyFat", 18.5),
      ("saveBodyTemperature", ["value": 97.88], one, "bodyTemperature", 36.6),
      ("saveLeanBodyMass", ["value": 65, "unit": "kg"], one, "leanBodyMass", 65),
      ("saveHeartRateSample", ["value": 62], other, "heartRate", 62),
      ("saveBloodAlcoholContent", ["value": 0.0005], one, "bloodAlcohol", 0.05),
      ("saveBloodGlucoseSample", ["value": 5], one, "bloodGlucose", 90.07794000002705),
      ("saveCarbohydratesSample", ["value": 45], other, "carbohydrates", 45),
      (
        "saveInsulinDeliverySample", ["value": 4, "metadata": ["HKInsulinDeliveryReason": 1]], one,
        "insulin", 4
      ),
      ("saveWater", ["value": 0.25], other, "water", 250),
      ("saveSteps", ["value": 900], two, "steps", 900),
      ("saveWalkingRunningDistance", ["value": 1, "unit": "mile"], two, "distance", 1609.344),
      ("saveMindfulSession", ["value": 0], two, "mindfulMinutes", 10),
    ]
    let range = day("2024-08-07", "UTC")
    for (method, options, when, word, value) in table {
      await c.attempt(method) {
        let answer = try await theirs.value(method, options.merging(when) { first, _ in first })
        let found = try await samples(word, range)
        let last = when["endDate"] == nil ? start : end
        c.same(
          "\(method): ours reads its dates", found.map { "\($0.start) \($0.end)" },
          ["\(ms(start)) \(ms(last))"])
        c.near("\(method): ours reads \(value)", found.map(\.value), [value])
        // These three answer with the id, and can delete by it.
        guard let id = answer as? String else { return }
        c.same("\(method): its id is ours", found.map(\.id), [id])
        let delete = method.replacingOccurrences(of: "save", with: "delete")
        _ = try await theirs.value(delete, id)
        let left = try await samples(word, range)
        c.same("\(delete): ours finds none", left.count, 0)
      }
    }

    await c.attempt("saveFood") {
      let food: [String: Any] = [
        "foodName": "Oatmeal", "mealType": "Breakfast", "protein": 12.5, "energy": 300,
      ]
      _ = try await theirs.value("saveFood", food.merging(other) { first, _ in first })
      let found = try await samples("food", range, metadata: true)
      c.same("saveFood: ours reads the name", found.map { $0.name ?? "none" }, ["Oatmeal"])
      let parts = (found.first?.parts ?? []).sorted { $0.type < $1.type }
      c.same("saveFood: ours reads the parts", parts.map(\.type), ["dietaryEnergy", "protein"])
      c.near("saveFood: in kcal and grams", parts.map { $0.value }, [300, 12.5])
      c.same(
        "saveFood: the meal it keeps under its own key",
        (found.first?.metadata ?? []).filter { $0.key == "HKFoodMeal" }.map(\.value), ["Breakfast"])
    }

    await c.attempt("saveWorkout") {
      let workout: [String: Any] = [
        "type": "Running", "energyBurned": 836_800, "energyBurnedUnit": "joule", "distance": 2,
        "distanceUnit": "mile",
      ]
      let id = try await theirs.value("saveWorkout", workout.merging(two) { first, _ in first })
      let found = try await health.workouts(AHWorkoutsQuery(range: range)).workouts
      c.same(
        "saveWorkout: ours reads it", found.map { "\($0.id) \($0.activity) \($0.start) \($0.end)" },
        ["\(id) running \(ms(start)) \(ms(end))"])
      c.near(
        "saveWorkout: seconds, kcal and metres",
        found.first.map { [$0.duration, $0.energy, $0.distance] } ?? [], [600, 200, 3218.688])
    }

    let bad = one.merging(["value": 4]) { first, _ in first }
    c.saw(
      "saveInsulinDeliverySample without a reason: theirs",
      said(await theirs.ask("saveInsulinDeliverySample", bad)))
    await c.fails("saveInsulinDeliverySample without a reason: ours", .invalid) {
      _ = try await health.save([
        AHSampleInit(type: "insulin", start: ms(start), value: 4, unit: "IU")
      ])
    }
  }

  // MARK: Ours saves, theirs reads

  static func ourSaves(_ c: Checks) async throws {
    let start = at("2024-08-08T10:00:00Z")
    let end = start.addingTimeInterval(600)
    let window = options("2024-08-08T09:00:00Z", "2024-08-08T13:00:00Z")
    for listing in listings {
      let row = try entry(listing.word)
      guard row.saves else { continue }
      await c.attempt("\(listing.word), read by \(listing.method)") {
        let ids = try await health.save([
          AHSampleInit(
            type: listing.word, start: ms(start), value: row.own, unit: row.ownUnit,
            category: listing.word == "insulin" ? "basal" : nil)
        ])
        let rows = try await theirs.rows(listing.method, window)
        c.same(
          "\(listing.word) we saved, read by \(listing.method)", rows.map { line($0) },
          ids.map { "\($0) \(ms(start)) \(ms(start))" })
        c.near("\(listing.word): its value for ours", numbers(rows), [listing.value])
      }
    }

    let sums: [(word: String, unit: String, method: String, value: Double)] = [
      ("steps", "count", "getDailyStepCountSamples", 900),
      ("distance", "m", "getDailyDistanceWalkingRunningSamples", 1500),
      ("distanceCycling", "m", "getDailyDistanceCyclingSamples", 12_000),
      ("distanceSwimming", "m", "getDailyDistanceSwimmingSamples", 400),
      ("flightsClimbed", "count", "getDailyFlightsClimbedSamples", 6),
      ("activeEnergy", "kcal", "getActiveEnergyBurned", 120),
      ("basalEnergy", "kcal", "getBasalEnergyBurned", 70),
    ]
    for (word, unit, method, value) in sums {
      await c.attempt("\(word), read by \(method)") {
        _ = try await health.save([
          AHSampleInit(type: word, start: ms(start), end: ms(end), value: value, unit: unit)
        ])
        let rows = try await theirs.rows(method, window)
        c.near("\(word) we saved, read by \(method)", numbers(rows), [value])
      }
    }

    await c.attempt("sleep and mindful minutes we saved") {
      let ids = try await health.save([
        AHSampleInit(type: "sleep", start: ms(start), end: ms(end), category: "deep"),
        AHSampleInit(type: "mindfulMinutes", start: ms(start), end: ms(end)),
      ])
      let sleep = try await theirs.rows("getSleepSamples", window)
      c.same(
        "sleep we saved, read by getSleepSamples", sleep.map { "\(line($0)) \($0["value"] ?? "none")" },
        ["\(ids[0]) \(ms(start)) \(ms(end)) DEEP"])
      let mindful = try await theirs.rows("getMindfulSession", window)
      c.same(
        "mindful minutes we saved, read by getMindfulSession",
        mindful.map { "\(text(Theirs.ms($0["startDate"]))) \(text(Theirs.ms($0["endDate"])))" },
        ["\(ms(start)) \(ms(end))"])
    }

    await c.attempt("blood pressure we saved") {
      guard Plain.asksPressure else { return c.skip("blood pressure we saved, read by getBloodPressureSamples", Plain.noPressure) }
      _ = try await health.save([
        AHSampleInit(
          type: "bloodPressure", start: ms(start),
          parts: [
            AHPart(type: "bloodPressureSystolic", value: 119, unit: "mmHg"),
            AHPart(type: "bloodPressureDiastolic", value: 78, unit: "mmHg"),
          ])
      ])
      let pressure = try await theirs.rows("getBloodPressureSamples", window)
      c.near(
        "blood pressure we saved, read by getBloodPressureSamples",
        pressure.map { Theirs.number($0["bloodPressureSystolicValue"]) }
          + pressure.map { Theirs.number($0["bloodPressureDiastolicValue"]) }, [119, 78])
    }

    await c.attempt("a workout we saved") {
      let id = try await health.saveWorkout(
        AHWorkoutInit(
          activity: "running", start: ms(start), end: ms(end), energy: 90, distance: 1609.344,
          indoor: true))
      let answer = try await theirs.value("getAnchoredWorkouts", window) as? [String: Any]
      let rows = answer?["data"] as? [[String: Any]] ?? []
      c.same(
        "a workout we saved, read by getAnchoredWorkouts",
        rows.map { "\($0["id"] ?? "none") \($0["activityName"] ?? "none")" }, ["\(id ?? "none") Running"])
      c.near(
        "its seconds, kcal and miles",
        rows.first.map { row -> [Double?] in
          ["duration", "calories", "distance"].map { Theirs.number(row[$0]) }
        } ?? [], [600, 90, 1])
    }
  }

  // MARK: Crashes

  /// Asks theirs for the latest peak flow when there is none. By its source that ends the app on one
  /// of HealthKit's queues, so it runs only when asked for, after everything else is on disk.
  static func latestOfNothing(_ c: Checks) async throws {
    let answer = await theirs.ask("getLatestPeakFlow", [String: Any](), within: 10)
    c.saw("getLatestPeakFlow without any sample", said(answer))
  }
}
