import Foundation
import HealthKit

// The second app: the same program under another bundle id, which HealthKit takes for another source.
// It writes the known sets below with plain HealthKit, and the first app reads them in OtherChecks.swift.

enum Other {
  static let bundleId = "dev.example.exactapplehealth.storecheck.other"
  static let name = "StoreCheck Other"

  /// Why the normal run skips what the two apps show together.
  static func covers(_ word: String) -> String { "covered with a second app by -other \(word)" }

  static var isThisApp: Bool { Bundle.main.bundleIdentifier == bundleId }

  /// `-other write | change | recent | clean`. Answers with what to show as the status.
  static func run(_ word: String) async -> String {
    do {
      switch word {
      case "write":
        try await Plain.clean()
        try await write()
        return "written"
      case "change":
        try await change()
        return "changed"
      case "recent":
        try await Plain.clean()
        try await Plain.store.save(recent() + cutNight())
        return "written up to today"
      case "clean":
        return await Run.clean()
      default:
        return "-other takes write, change, recent or clean in this app"
      }
    } catch {
      return "\(word) failed: \(text(error))"
    }
  }

  // MARK: write

  /// Each hour asks one question about two sources. `theirs` is what the second app records.
  struct Hour {
    let start: String
    let end: String
    let value: Double
  }

  static let ours = [
    Hour(start: "2025-07-01T08:00:00Z", end: "2025-07-01T08:10:00Z", value: 100),
    Hour(start: "2025-07-01T09:00:00Z", end: "2025-07-01T09:10:00Z", value: 200),
    Hour(start: "2025-07-01T10:00:00Z", end: "2025-07-01T10:20:00Z", value: 400),
    Hour(start: "2025-07-01T11:00:00Z", end: "2025-07-01T11:10:00Z", value: 70),
  ]
  static let theirs = [
    Hour(start: "2025-07-01T08:00:00Z", end: "2025-07-01T08:10:00Z", value: 160),
    Hour(start: "2025-07-01T09:05:00Z", end: "2025-07-01T09:15:00Z", value: 300),
    Hour(start: "2025-07-01T10:05:00Z", end: "2025-07-01T10:10:00Z", value: 50),
    Hour(start: "2025-07-01T12:00:00Z", end: "2025-07-01T12:10:00Z", value: 90),
  ]

  /// The same numbers as steps and as kilocalories.
  static func amounts(_ hours: [Hour]) -> [HKSample] {
    hours.flatMap { hour in
      [(HKQuantityTypeIdentifier.stepCount, HKUnit.count()), (.activeEnergyBurned, .kilocalorie())]
        .map { Plain.quantity($0, hour.value, $1, at(hour.start), at(hour.end)) }
    }
  }

  static func stage(
    _ stage: HKCategoryValueSleepAnalysis, _ start: String, _ end: String
  ) -> HKSample {
    Plain.category(.sleepAnalysis, stage.rawValue, at(start), at(end))
  }

  static func mindful(_ start: String, _ end: String) -> HKSample {
    Plain.category(.mindfulSession, 0, at(start), at(end))
  }

  private static func food(_ name: String, _ time: String, _ parts: [HKQuantitySample]) -> HKSample {
    HKCorrelation(
      type: HKCorrelationType(.food), start: at(time), end: at(time), objects: Set(parts),
      metadata: [HKMetadataKeyFoodType: name])
  }

  private static func gram(
    _ id: HKQuantityTypeIdentifier, _ value: Double, _ time: String
  ) -> HKQuantitySample {
    Plain.quantity(id, value, .gram(), at(time))
  }

  private static func write() async throws {
    try await Plain.store.save(
      amounts(theirs) + [
        Plain.quantity(.dietaryWater, 300, .literUnit(with: .milli), at("2025-07-01T08:10:00Z")),
        // The first night: stages for 410 minutes. The second: stages for 120 minutes only.
        stage(.inBed, "2025-07-02T22:50:00Z", "2025-07-03T07:10:00Z"),
        stage(.asleepCore, "2025-07-02T23:30:00Z", "2025-07-03T02:30:00Z"),
        stage(.asleepDeep, "2025-07-03T02:30:00Z", "2025-07-03T03:30:00Z"),
        stage(.awake, "2025-07-03T03:30:00Z", "2025-07-03T03:40:00Z"),
        stage(.asleepREM, "2025-07-03T03:40:00Z", "2025-07-03T04:40:00Z"),
        stage(.asleepCore, "2025-07-03T04:40:00Z", "2025-07-03T06:30:00Z"),
        stage(.asleepCore, "2025-07-04T01:00:00Z", "2025-07-04T03:00:00Z"),
        mindful("2025-07-05T08:10:00Z", "2025-07-05T08:30:00Z"),
        food(
          "Oatmeal", "2025-07-06T08:00:00Z",
          [
            gram(.dietaryProtein, 12.5, "2025-07-06T08:00:00Z"),
            gram(.dietarySugar, 9, "2025-07-06T08:00:00Z"),
            gram(.dietaryCaffeine, 0.095, "2025-07-06T08:00:00Z"),
          ]),
        food(
          "Espresso", "2025-07-06T10:00:00Z",
          [gram(.dietaryCaffeine, 0.06, "2025-07-06T10:00:00Z")]),
        Plain.quantity(.bodyMass, 80, .gramUnit(with: .kilo), at("2025-07-06T07:00:00Z")),
        // Saved the way apps did before workout builders, with totals and no samples.
        HKWorkout(
          activityType: .cycling, start: at("2025-07-07T10:00:00Z"),
          end: at("2025-07-07T10:30:00Z"), workoutEvents: nil,
          totalEnergyBurned: HKQuantity(unit: .kilocalorie(), doubleValue: 250),
          totalDistance: HKQuantity(unit: .meter(), doubleValue: 9000), metadata: nil),
      ])
    _ = try await Plain.run(
      start: at("2025-07-07T08:00:00Z"), end: at("2025-07-07T08:30:00Z"), kilocalories: 320,
      metres: 5000, events: [], metadata: [:], routes: [])
  }

  // MARK: change

  /// What `change` deletes and adds, one of each type. The start tells which.
  static let deleted = [
    "steps": "2025-07-01T12:00:00Z", "sleep": "2025-07-04T01:00:00Z",
    "food": "2025-07-06T10:00:00Z", "workouts": "2025-07-07T10:00:00Z",
  ]
  static let added = [
    "steps": "2025-07-01T13:00:00Z", "sleep": "2025-07-08T01:00:00Z",
    "food": "2025-07-08T12:00:00Z", "workouts": "2025-07-08T16:00:00Z",
  ]
  static let types: [String: HKSampleType] = [
    "steps": HKQuantityType(.stepCount), "sleep": HKCategoryType(.sleepAnalysis),
    "food": HKCorrelationType(.food), "workouts": HKObjectType.workoutType(),
  ]

  private static func change() async throws {
    let mine = HKQuery.predicateForObjects(from: HKSource.default())
    for (word, start) in deleted {
      guard let type = types[word] else { continue }
      let found = try await Plain.samples(type, matching: mine).filter { $0.startDate == at(start) }
      guard found.count == 1 else { throw Missing(what: "\(word) to delete, run -other write") }
      try await Plain.store.delete(found)
    }
    try await Plain.store.save([
      Plain.quantity(
        .stepCount, 45, .count(), at("2025-07-01T13:00:00Z"), at("2025-07-01T13:10:00Z")),
      stage(.asleepREM, "2025-07-08T01:00:00Z", "2025-07-08T02:00:00Z"),
      food("Soup", "2025-07-08T12:00:00Z", [gram(.dietaryProtein, 18, "2025-07-08T12:00:00Z")]),
    ])
    _ = try await Plain.run(
      start: at("2025-07-08T16:00:00Z"), end: at("2025-07-08T16:20:00Z"), kilocalories: 150,
      metres: 2500, events: [], metadata: [:], routes: [])
  }

  // MARK: recent

  static let days = 45

  /// The start of a day that many days before today, in UTC.
  static func midnight(daysAgo: Int) -> Date {
    let today = (Date().timeIntervalSince1970 / 86_400).rounded(.down) * 86_400
    return Date(timeIntervalSince1970: today - Double(daysAgo) * 86_400)
  }

  /// The days that `now`, 30 days back, can fall on. They have no night of their own, see `cutNight`.
  private static let around = 29...32

  /// Up to today's start in UTC: 60 steps in every hour, sleep from 0:00 to 4:00 and 4:00 to 8:00, a
  /// weight at noon and a workout from noon to 13:00.
  static func recent() -> [HKSample] {
    (1...days).flatMap { day -> [HKSample] in
      let start = midnight(daysAgo: day)
      func hour(_ hour: Int) -> Date { start.addingTimeInterval(Double(hour) * 3600) }
      let steps: [HKSample] = (0..<24).map {
        Plain.quantity(.stepCount, 60, .count(), hour($0), hour($0 + 1))
      }
      let night: [HKSample] = [
        Plain.category(.sleepAnalysis, 3, hour(0), hour(4)),
        Plain.category(.sleepAnalysis, 4, hour(4), hour(8)),
      ]
      return steps + (around.contains(day) ? [] : night) + [
        Plain.quantity(.bodyMass, 80, .gramUnit(with: .kilo), hour(12)),
        HKWorkout(activityType: .yoga, start: hour(12), end: hour(13)),
      ]
    }
  }

  /// Ten hours of sleep around this moment 30 days ago, in stages of 2, 4 and 4 hours. When permission is
  /// given within two hours, the limited window starts inside the second.
  private static func cutNight() -> [HKSample] {
    let middle = Date().addingTimeInterval(-30 * 86_400)
    func hour(_ hour: Double) -> Date { middle.addingTimeInterval(hour * 3600) }
    return [
      Plain.category(.sleepAnalysis, 3, hour(-4), hour(-2)),
      Plain.category(.sleepAnalysis, 4, hour(-2), hour(2)),
      Plain.category(.sleepAnalysis, 3, hour(2), hour(6)),
    ]
  }
}
