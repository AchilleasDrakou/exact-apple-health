import CoreLocation
import Foundation
import HealthKit

// Everything here talks to HealthKit directly. Nothing in this file may use AppleHealthCore, because it
// is what AppleHealthCore is measured against.

/// A moment written with its offset, such as `2025-02-03T08:00:00+01:00`.
func at(_ text: String) -> Date {
  let format = ISO8601DateFormatter()
  format.formatOptions = [.withInternetDateTime]
  guard let date = format.date(from: text) else { fatalError("not a date in the source: \(text)") }
  return date
}

func ms(_ date: Date) -> Double { (date.timeIntervalSince1970 * 1000).rounded() }

func ms(_ text: String) -> Double { ms(at(text)) }

enum Plain {
  static let store = HKHealthStore()

  // MARK: Making

  static func quantity(
    _ id: HKQuantityTypeIdentifier, _ value: Double, _ unit: HKUnit, _ start: Date,
    _ end: Date? = nil, _ metadata: [String: Any]? = nil
  ) -> HKQuantitySample {
    HKQuantitySample(
      type: HKQuantityType(id), quantity: HKQuantity(unit: unit, doubleValue: value),
      start: start, end: end ?? start, metadata: metadata)
  }

  static func category(
    _ id: HKCategoryTypeIdentifier, _ value: Int, _ start: Date, _ end: Date,
    _ metadata: [String: Any]? = nil
  ) -> HKCategorySample {
    HKCategorySample(
      type: HKCategoryType(id), value: value, start: start, end: end, metadata: metadata)
  }

  static func pressure(_ systolic: Double, _ diastolic: Double, _ start: Date) -> HKCorrelation {
    let mmHg = HKUnit.millimeterOfMercury()
    return HKCorrelation(
      type: HKCorrelationType(.bloodPressure), start: start, end: start,
      objects: [
        quantity(.bloodPressureSystolic, systolic, mmHg, start),
        quantity(.bloodPressureDiastolic, diastolic, mmHg, start),
      ])
  }

  // MARK: Workouts

  struct Seeded {
    var workout: HKWorkout
    var routes: [HKWorkoutRoute]
  }

  /// A run recorded with a builder, as a workout app does it.
  static func run(
    start: Date, end: Date, kilocalories: Double, metres: Double, events: [HKWorkoutEvent],
    metadata: [String: Any], routes: [[CLLocation]]
  ) async throws -> Seeded {
    let configuration = HKWorkoutConfiguration()
    configuration.activityType = .running
    configuration.locationType = .outdoor
    let builder = HKWorkoutBuilder(healthStore: store, configuration: configuration, device: nil)
    try await builder.beginCollection(at: start)
    // The header asks for samples that start after the workout does.
    let first = start.addingTimeInterval(1)
    try await builder.addSamples([
      quantity(.activeEnergyBurned, kilocalories, .kilocalorie(), first, end),
      quantity(.distanceWalkingRunning, metres, .meter(), first, end),
    ])
    if !events.isEmpty { try await builder.addWorkoutEvents(events) }
    try await builder.addMetadata(metadata)
    try await builder.endCollection(at: end)
    guard let workout = try await builder.finishWorkout() else {
      throw Missing(what: "HealthKit saved the workout and gave no object")
    }
    var saved: [HKWorkoutRoute] = []
    for points in routes {
      let route = HKWorkoutRouteBuilder(healthStore: store, device: nil)
      try await route.insertRouteData(points)
      saved.append(try await route.finishRoute(with: workout, metadata: nil))
    }
    return Seeded(workout: workout, routes: saved)
  }

  static func point(
    _ latitude: Double, _ longitude: Double, _ time: Date, altitude: Double = 35,
    horizontal: Double = 5, vertical: Double = 3, course: Double = 90, speed: Double = 2.5
  ) -> CLLocation {
    CLLocation(
      coordinate: CLLocationCoordinate2D(latitude: latitude, longitude: longitude),
      altitude: altitude, horizontalAccuracy: horizontal, verticalAccuracy: vertical,
      course: course, speed: speed, timestamp: time)
  }

  /// Beats at the given seconds. A negative number means beats were missed before that one.
  static func heartbeats(start: Date, _ seconds: [Double]) async throws -> HKHeartbeatSeriesSample {
    let builder = HKHeartbeatSeriesBuilder(healthStore: store, device: nil, start: start)
    for second in seconds {
      try await builder.addHeartbeat(at: abs(second), precededByGap: second < 0)
    }
    return try await builder.finishSeries()
  }

  // MARK: Reading back

  /// Samples of this type that start in the range, oldest first.
  static func samples(_ type: HKSampleType, _ start: Date, _ end: Date) async throws -> [HKSample] {
    let range = HKQuery.predicateForSamples(
      withStart: start, end: end, options: .strictStartDate)
    return try await samples(type, matching: range)
  }

  static func samples(
    _ type: HKSampleType, matching predicate: NSPredicate?, limit: Int = HKObjectQueryNoLimit
  ) async throws -> [HKSample] {
    try await withCheckedThrowingContinuation { continuation in
      let order = NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: true)
      store.execute(
        HKSampleQuery(
          sampleType: type, predicate: predicate, limit: limit, sortDescriptors: [order]
        ) { _, samples, error in
          if let samples {
            continuation.resume(returning: samples)
          } else {
            continuation.resume(throwing: error ?? Missing(what: "no samples and no error"))
          }
        })
    }
  }

  static func quantities(
    _ id: HKQuantityTypeIdentifier, _ start: Date, _ end: Date
  ) async throws -> [HKQuantitySample] {
    try await samples(HKQuantityType(id), start, end).compactMap { $0 as? HKQuantitySample }
  }

  /// HealthKit's own statistics over samples that start in the range. Nil when it has none.
  static func statistics(
    _ id: HKQuantityTypeIdentifier, _ options: HKStatisticsOptions, _ start: Date, _ end: Date
  ) async throws -> HKStatistics? {
    try await withCheckedThrowingContinuation { continuation in
      let range = HKQuery.predicateForSamples(withStart: start, end: end, options: .strictStartDate)
      store.execute(
        HKStatisticsQuery(
          quantityType: HKQuantityType(id), quantitySamplePredicate: range, options: options
        ) { _, statistics, error in
          if let error, (error as? HKError)?.code != .errorNoData {
            continuation.resume(throwing: error)
          } else {
            continuation.resume(returning: statistics)
          }
        })
    }
  }

  static func activitySummaries(from: DateComponents, to: DateComponents) async throws -> Int {
    try await withCheckedThrowingContinuation { continuation in
      let range = HKQuery.predicate(forActivitySummariesBetweenStart: from, end: to)
      store.execute(
        HKActivitySummaryQuery(predicate: range) { _, summaries, error in
          if let error {
            continuation.resume(throwing: error)
          } else {
            continuation.resume(returning: summaries?.count ?? 0)
          }
        })
    }
  }

  // MARK: Permission and cleaning up

  /// Apple's sheet leaves blood pressure out on iOS 26.5, so it stays undecided there.
  static var asksPressure: Bool {
    store.authorizationStatus(for: HKQuantityType(.bloodPressureSystolic)) != .notDetermined
  }
  static let noPressure = "Apple's sheet did not offer blood pressure, a fault of iOS 26.5 (FB22846729)"

  static func mayWrite(_ type: HKObjectType) -> Bool {
    store.authorizationStatus(for: type) == .sharingAuthorized
  }

  static func mayWrite(_ id: HKQuantityTypeIdentifier) -> Bool { mayWrite(HKQuantityType(id)) }

  /// Everything this check may write, whether or not HealthKit lets it.
  static var writable: Set<HKSampleType> {
    let quantities: [HKSampleType] = Quantity.all.map { HKQuantityType($0.id) }
    let others: [HKSampleType] = [
      HKQuantityType(.bloodPressureSystolic), HKQuantityType(.bloodPressureDiastolic),
      HKCategoryType(.sleepAnalysis), HKCategoryType(.mindfulSession),
      HKCategoryType(.appleStandHour), HKObjectType.workoutType(), HKSeriesType.workoutRoute(),
      HKSeriesType.heartbeat(),
    ]
    return Set(quantities + others)
  }

  static var readable: Set<HKObjectType> {
    let samples: [HKObjectType] = writable.map { $0 }
    let others: [HKObjectType] = [
      HKObjectType.electrocardiogramType(), HKObjectType.activitySummaryType(),
      HKCharacteristicType(.dateOfBirth), HKCharacteristicType(.biologicalSex),
      HKCharacteristicType(.bloodType),
    ]
    return Set(samples + others)
  }

  /// The types a sample can have, the correlations included. Those cannot be asked for.
  private static var stored: [HKSampleType] {
    let correlations: [HKSampleType] = [HKCorrelationType(.bloodPressure), HKCorrelationType(.food)]
    let rest = writable.filter { mayWrite($0) }.sorted { $0.identifier < $1.identifier }
    return correlations + rest
  }

  /// Deletes what this app saved and nothing else. HealthKit would refuse the rest anyway.
  static func clean() async throws {
    let ours = HKQuery.predicateForObjects(from: HKSource.default())
    for type in stored {
      do {
        _ = try await store.deleteObjects(of: type, predicate: ours)
      } catch let error as HKError where error.code == .errorNoData {
        continue
      }
    }
  }

  /// The types that still hold anything, from this app or another.
  static func leftOver() async throws -> [String] {
    var left: [String] = []
    for type in stored {
      let found = try await samples(type, matching: nil, limit: 1)
      if !found.isEmpty { left.append(type.identifier) }
    }
    return left
  }
}

struct Missing: LocalizedError {
  var what: String
  var errorDescription: String? { what }
}

// MARK: The quantity table

/// One known sample of one type: what is written with plain HealthKit, and what must be read.
struct Quantity: Sendable {
  let word: String
  let id: HKQuantityTypeIdentifier
  /// What is written.
  let value: Double
  let unit: HKUnit
  /// What the API must answer in its own unit.
  let own: Double
  let ownUnit: String
  /// The same in another unit, where docs/API.md lists one.
  let other: Double?
  let otherUnit: String?
  /// Adds up in a bucket, by docs/API.md.
  let sums: Bool
  /// Can be saved, by docs/API.md.
  let saves: Bool

  /// HealthKit refuses insulin without its reason.
  var metadata: [String: Any]? {
    word == "insulin"
      ? [HKMetadataKeyInsulinDeliveryReason: HKInsulinDeliveryReason.basal.rawValue] : nil
  }

  /// Amounts take time. The rest are measured at a moment, but sound over a while.
  var seconds: TimeInterval { sums || ownUnit == "dBASPL" ? 600 : 0 }

  func sample(at start: Date, times factor: Double = 1) -> HKQuantitySample {
    Plain.quantity(id, value * factor, unit, start, start.addingTimeInterval(seconds), metadata)
  }

  static let all: [Quantity] = amounts + measurements + nutrients

  private static func amount(
    _ word: String, _ id: HKQuantityTypeIdentifier, _ value: Double, _ unit: HKUnit,
    _ own: Double, _ ownUnit: String, _ other: Double? = nil, _ otherUnit: String? = nil,
    saves: Bool = true
  ) -> Quantity {
    Quantity(
      word: word, id: id, value: value, unit: unit, own: own, ownUnit: ownUnit, other: other,
      otherUnit: otherUnit, sums: true, saves: saves)
  }

  private static func measurement(
    _ word: String, _ id: HKQuantityTypeIdentifier, _ value: Double, _ unit: HKUnit,
    _ own: Double, _ ownUnit: String, _ other: Double? = nil, _ otherUnit: String? = nil,
    saves: Bool = true
  ) -> Quantity {
    Quantity(
      word: word, id: id, value: value, unit: unit, own: own, ownUnit: ownUnit, other: other,
      otherUnit: otherUnit, sums: false, saves: saves)
  }

  /// Written in milligrams, read in grams and in milligrams.
  private static func nutrient(
    _ word: String, _ id: HKQuantityTypeIdentifier, milligrams: Double, grams: Double
  ) -> Quantity {
    Quantity(
      word: word, id: id, value: milligrams, unit: HKUnit.gramUnit(with: .milli), own: grams,
      ownUnit: "g", other: milligrams, otherUnit: "mg", sums: true, saves: true)
  }

  static let perMinute = HKUnit.count().unitDivided(by: HKUnit.minute())
  private static let kilojoule = HKUnit.jouleUnit(with: .kilo)
  private static let kilogram = HKUnit.gramUnit(with: .kilo)
  private static let kilometre = HKUnit.meterUnit(with: .kilo)
  private static let centimetre = HKUnit.meterUnit(with: .centi)
  private static let millisecond = HKUnit.secondUnit(with: .milli)
  private static let metrePerSecond = HKUnit.meter().unitDivided(by: HKUnit.second())
  private static let litrePerMinute = HKUnit.liter().unitDivided(by: HKUnit.minute())
  static let milligramPerDecilitre = HKUnit.gramUnit(with: .milli)
    .unitDivided(by: HKUnit.literUnit(with: .deci))
  private static let oxygenUptake = HKUnit.literUnit(with: .milli)
    .unitDivided(by: kilogram.unitMultiplied(by: HKUnit.minute()))
  private static let decibel = HKUnit.decibelAWeightedSoundPressureLevel()

  private static let amounts: [Quantity] = [
    amount("steps", .stepCount, 1234, HKUnit.count(), 1234, "count"),
    amount("distance", .distanceWalkingRunning, 1609.344, HKUnit.meter(), 1609.344, "m", 1, "mi"),
    amount(
      "activeEnergy", .activeEnergyBurned, 100, HKUnit.kilocalorie(), 100, "kcal", 418.4, "kJ"),
    amount("basalEnergy", .basalEnergyBurned, 418.4, kilojoule, 100, "kcal", 418_400, "J"),
    amount("distanceCycling", .distanceCycling, 10, kilometre, 10_000, "m", 10, "km"),
    amount(
      "distanceSwimming", .distanceSwimming, 50, HKUnit.meter(), 50, "m", 164.04199475065616, "ft"),
    amount("flightsClimbed", .flightsClimbed, 7, HKUnit.count(), 7, "count"),
    amount(
      "exerciseTime", .appleExerciseTime, 9, HKUnit.minute(), 9, "min", 540, "s", saves: false),
    amount("standTime", .appleStandTime, 8, HKUnit.minute(), 8, "min", 480, "s", saves: false),
    amount("nikeFuel", .nikeFuel, 30, HKUnit.count(), 30, "count", saves: false),
    amount("insulin", .insulinDelivery, 4, HKUnit.internationalUnit(), 4, "IU"),
    amount(
      "dietaryEnergy", .dietaryEnergyConsumed, 500, HKUnit.kilocalorie(), 500, "kcal", 2092, "kJ"),
    amount(
      "water", .dietaryWater, 0.25, HKUnit.liter(), 250, "mL", 8.45350567546075, "fl_oz_us"),
  ]

  private static let measurements: [Quantity] = [
    measurement("runningSpeed", .runningSpeed, 2.5, metrePerSecond, 2.5, "m/s", 9, "km/hr"),
    measurement("runningPower", .runningPower, 250, HKUnit.watt(), 250, "W"),
    measurement(
      "runningStrideLength", .runningStrideLength, 1.25, HKUnit.meter(), 1.25, "m", 125, "cm"),
    measurement(
      "runningVerticalOscillation", .runningVerticalOscillation, 8.5, centimetre, 8.5, "cm", 0.085,
      "m"),
    measurement(
      "runningGroundContactTime", .runningGroundContactTime, 240, millisecond, 240, "ms", 0.24, "s"),
    measurement(
      "heartRate", .heartRate, 62, perMinute, 62, "count/min", 1.0333333333333334, "count/s"),
    measurement(
      "restingHeartRate", .restingHeartRate, 48, perMinute, 48, "count/min", 0.8, "count/s",
      saves: false),
    measurement(
      "walkingHeartRateAverage", .walkingHeartRateAverage, 90, perMinute, 90, "count/min", 1.5,
      "count/s", saves: false),
    measurement(
      "heartRateVariability", .heartRateVariabilitySDNN, 55, millisecond, 55, "ms", 0.055, "s",
      saves: false),
    measurement("vo2Max", .vo2Max, 42.5, oxygenUptake, 42.5, "ml/(kg*min)", saves: false),
    measurement(
      "bodyTemperature", .bodyTemperature, 36.6, HKUnit.degreeCelsius(), 36.6, "degC", 97.88, "degF"),
    measurement(
      "respiratoryRate", .respiratoryRate, 15, perMinute, 15, "count/min", 0.25, "count/s",
      saves: false),
    measurement(
      "oxygenSaturation", .oxygenSaturation, 0.97, HKUnit.percent(), 97, "percent", 0.97, "fraction",
      saves: false),
    measurement(
      "bloodGlucose", .bloodGlucose, 90, milligramPerDecilitre, 90, "mg/dL", 4.995673746534,
      "mmol/L"),
    measurement("peakFlow", .peakExpiratoryFlowRate, 480, litrePerMinute, 480, "L/min"),
    measurement(
      "bloodAlcohol", .bloodAlcoholContent, 0.0005, HKUnit.percent(), 0.05, "percent", 0.0005,
      "fraction"),
    measurement(
      "environmentalAudio", .environmentalAudioExposure, 65, decibel, 65, "dBASPL", saves: false),
    measurement(
      "headphoneAudio", .headphoneAudioExposure, 72, decibel, 72, "dBASPL", saves: false),
    measurement("weight", .bodyMass, 80, kilogram, 80, "kg", 176.36980974790205, "lb"),
    measurement("height", .height, 1.78, HKUnit.meter(), 1.78, "m", 178, "cm"),
    measurement("bmi", .bodyMassIndex, 25.2, HKUnit.count(), 25.2, "count"),
    measurement(
      "bodyFat", .bodyFatPercentage, 0.185, HKUnit.percent(), 18.5, "percent", 0.185, "fraction"),
    measurement("leanBodyMass", .leanBodyMass, 65, kilogram, 65, "kg", 65_000, "g"),
    measurement(
      "waistCircumference", .waistCircumference, 84, centimetre, 0.84, "m", 33.07086614173228, "in"),
  ]

  private static let nutrients: [Quantity] = [
    nutrient("biotin", .dietaryBiotin, milligrams: 0.03, grams: 0.00003),
    nutrient("caffeine", .dietaryCaffeine, milligrams: 95, grams: 0.095),
    nutrient("calcium", .dietaryCalcium, milligrams: 1000, grams: 1),
    nutrient("carbohydrates", .dietaryCarbohydrates, milligrams: 45_000, grams: 45),
    nutrient("chloride", .dietaryChloride, milligrams: 2300, grams: 2.3),
    nutrient("cholesterol", .dietaryCholesterol, milligrams: 186, grams: 0.186),
    nutrient("copper", .dietaryCopper, milligrams: 0.9, grams: 0.0009),
    nutrient("fatMonounsaturated", .dietaryFatMonounsaturated, milligrams: 9800, grams: 9.8),
    nutrient("fatPolyunsaturated", .dietaryFatPolyunsaturated, milligrams: 3100, grams: 3.1),
    nutrient("fatSaturated", .dietaryFatSaturated, milligrams: 5200, grams: 5.2),
    nutrient("fatTotal", .dietaryFatTotal, milligrams: 18_100, grams: 18.1),
    nutrient("fiber", .dietaryFiber, milligrams: 7600, grams: 7.6),
    nutrient("folate", .dietaryFolate, milligrams: 0.4, grams: 0.0004),
    nutrient("iodine", .dietaryIodine, milligrams: 0.15, grams: 0.00015),
    nutrient("iron", .dietaryIron, milligrams: 8, grams: 0.008),
    nutrient("magnesium", .dietaryMagnesium, milligrams: 400, grams: 0.4),
    nutrient("manganese", .dietaryManganese, milligrams: 2.3, grams: 0.0023),
    nutrient("molybdenum", .dietaryMolybdenum, milligrams: 0.045, grams: 0.000045),
    nutrient("niacin", .dietaryNiacin, milligrams: 16, grams: 0.016),
    nutrient("pantothenicAcid", .dietaryPantothenicAcid, milligrams: 5, grams: 0.005),
    nutrient("phosphorus", .dietaryPhosphorus, milligrams: 700, grams: 0.7),
    nutrient("potassium", .dietaryPotassium, milligrams: 3400, grams: 3.4),
    nutrient("protein", .dietaryProtein, milligrams: 31_500, grams: 31.5),
    nutrient("riboflavin", .dietaryRiboflavin, milligrams: 1.3, grams: 0.0013),
    nutrient("selenium", .dietarySelenium, milligrams: 0.055, grams: 0.000055),
    nutrient("sodium", .dietarySodium, milligrams: 1500, grams: 1.5),
    nutrient("sugar", .dietarySugar, milligrams: 24_000, grams: 24),
    nutrient("thiamin", .dietaryThiamin, milligrams: 1.2, grams: 0.0012),
    nutrient("vitaminA", .dietaryVitaminA, milligrams: 0.9, grams: 0.0009),
    nutrient("vitaminB6", .dietaryVitaminB6, milligrams: 1.7, grams: 0.0017),
    nutrient("vitaminB12", .dietaryVitaminB12, milligrams: 0.0024, grams: 0.0000024),
    nutrient("vitaminC", .dietaryVitaminC, milligrams: 90, grams: 0.09),
    nutrient("vitaminD", .dietaryVitaminD, milligrams: 0.015, grams: 0.000015),
    nutrient("vitaminE", .dietaryVitaminE, milligrams: 15, grams: 0.015),
    nutrient("vitaminK", .dietaryVitaminK, milligrams: 0.12, grams: 0.00012),
    nutrient("zinc", .dietaryZinc, milligrams: 11, grams: 0.011),
  ]
}
