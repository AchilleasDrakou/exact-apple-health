import Foundation
import HealthKit

struct AHType: Sendable, Hashable {
  enum Kind: Sendable, Hashable {
    /// Holds HealthKit's identifier, such as `HKQuantityTypeIdentifierStepCount`.
    case quantity(String)
    case mindful, stand, sleep, bloodPressure, food, electrocardiogram, heartbeat
    case workouts, routes, rings, birthDate, sex, bloodType
  }

  enum Use: Sendable, CaseIterable {
    case askRead, askWrite, statistics, samples, changes, save, delete
  }

  let word: String
  let kind: Kind
  /// Nil when a sample of this type has no number.
  let unit: AHUnit?
  let sums: Bool
  let saves: Bool

  var identifier: String? {
    if case .quantity(let identifier) = kind { return identifier }
    return nil
  }

  func allows(_ use: Use) -> Bool {
    switch use {
    case .askRead: return kind != .food && !Self.pressureParts.contains(self)
    case .askWrite: return saves && kind != .food
    case .statistics: return identifier != nil || kind == .mindful || kind == .stand
    case .samples:
      switch kind {
      case .workouts, .routes, .rings, .birthDate, .sex, .bloodType: return false
      default: return true
      }
    case .changes: return kind == .workouts || allows(.samples)
    case .save: return saves && kind != .workouts
    case .delete: return saves
    }
  }

  /// The words a sample's `category` can hold, with HealthKit's numbers.
  var categories: AHWords? {
    switch kind {
    case .sleep: return .sleep
    case .stand: return .stand
    case .electrocardiogram: return .electrocardiogram
    case .quantity:
      switch word {
      case "bloodGlucose": return .mealTime
      case "insulin": return .insulinReason
      default: return nil
      }
    default: return nil
    }
  }

  static func find(_ word: String, for use: Use) throws -> AHType {
    guard let type = byWord[word] else { throw AHFailure(.invalid, "unknown type") }
    if type.allows(use) { return type }
    let reason: String
    switch use {
    case .askRead, .askWrite:
      if type.kind == .food {
        reason = "ask for the nutrients of food instead"
      } else if pressureParts.contains(type) {
        reason = "ask for bloodPressure instead of \(word)"
      } else {
        reason = "\(word) cannot be written"
      }
    case .statistics: reason = "\(word) has no statistics"
    case .samples: reason = "\(word) is not read as samples"
    case .changes: reason = "\(word) has no changes"
    case .save, .delete: reason = "\(word) cannot be saved or deleted here"
    }
    throw AHFailure(.invalid, reason)
  }

  static func find(identifier: String) -> AHType? { byIdentifier[identifier] }

  /// The distance type a workout of this activity is measured with, nil where the catalogue has none.
  static func distance(for activity: String) -> AHType? {
    switch activity {
    case "walking", "running", "hiking": return byWord["distance"]
    case "cycling", "handCycling": return byWord["distanceCycling"]
    case "swimming": return byWord["distanceSwimming"]
    default: return nil
    }
  }

  static let all: [AHType] = totals + averages + nutrients + others

  static let pressureParts: [AHType] = averages.filter { $0.word.hasPrefix("bloodPressure") }

  /// What a part of a food can be: the nutrients and dietary energy, not water.
  static let foodParts: [AHType] = nutrients + totals.filter { $0.word == "dietaryEnergy" }

  private static let byWord: [String: AHType] = Dictionary(
    uniqueKeysWithValues: all.map { ($0.word, $0) })

  private static let byIdentifier: [String: AHType] = Dictionary(
    uniqueKeysWithValues: all.compactMap { type in type.identifier.map { ($0, type) } })
}

extension AHType {
  private static func total(
    _ word: String, _ identifier: HKQuantityTypeIdentifier, _ unit: AHUnit, saves: Bool = true
  ) -> AHType {
    AHType(word: word, kind: .quantity(identifier.rawValue), unit: unit, sums: true, saves: saves)
  }

  private static func average(
    _ word: String, _ identifier: HKQuantityTypeIdentifier, _ unit: AHUnit, saves: Bool = true
  ) -> AHType {
    AHType(word: word, kind: .quantity(identifier.rawValue), unit: unit, sums: false, saves: saves)
  }

  private static func other(
    _ word: String, _ kind: Kind, unit: AHUnit? = nil, sums: Bool = false, saves: Bool = false
  ) -> AHType {
    AHType(word: word, kind: kind, unit: unit, sums: sums, saves: saves)
  }

  private static let totals: [AHType] = [
    total("steps", .stepCount, .count),
    total("distance", .distanceWalkingRunning, .meter),
    total("activeEnergy", .activeEnergyBurned, .kilocalorie),
    total("basalEnergy", .basalEnergyBurned, .kilocalorie),
    total("distanceCycling", .distanceCycling, .meter),
    total("distanceSwimming", .distanceSwimming, .meter),
    total("flightsClimbed", .flightsClimbed, .count),
    total("exerciseTime", .appleExerciseTime, .minute, saves: false),
    total("standTime", .appleStandTime, .minute, saves: false),
    total("nikeFuel", .nikeFuel, .count, saves: false),
    total("insulin", .insulinDelivery, .internationalUnit),
    total("dietaryEnergy", .dietaryEnergyConsumed, .kilocalorie),
    total("water", .dietaryWater, .milliliter),
  ]

  private static let averages: [AHType] = [
    average("runningSpeed", .runningSpeed, .meterPerSecond),
    average("runningPower", .runningPower, .watt),
    average("runningStrideLength", .runningStrideLength, .meter),
    average("runningVerticalOscillation", .runningVerticalOscillation, .centimeter),
    average("runningGroundContactTime", .runningGroundContactTime, .millisecond),
    average("heartRate", .heartRate, .perMinute),
    average("restingHeartRate", .restingHeartRate, .perMinute, saves: false),
    average("walkingHeartRateAverage", .walkingHeartRateAverage, .perMinute, saves: false),
    average("heartRateVariability", .heartRateVariabilitySDNN, .millisecond, saves: false),
    average("vo2Max", .vo2Max, .milliliterPerKilogramMinute, saves: false),
    average("bodyTemperature", .bodyTemperature, .celsius),
    average("respiratoryRate", .respiratoryRate, .perMinute, saves: false),
    average("oxygenSaturation", .oxygenSaturation, .percent, saves: false),
    average("bloodGlucose", .bloodGlucose, .milligramPerDeciliter),
    average("peakFlow", .peakExpiratoryFlowRate, .literPerMinute),
    average("bloodAlcohol", .bloodAlcoholContent, .percent),
    average("environmentalAudio", .environmentalAudioExposure, .decibel, saves: false),
    average("headphoneAudio", .headphoneAudioExposure, .decibel, saves: false),
    average("bloodPressureSystolic", .bloodPressureSystolic, .millimeterOfMercury, saves: false),
    average("bloodPressureDiastolic", .bloodPressureDiastolic, .millimeterOfMercury, saves: false),
    average("weight", .bodyMass, .kilogram),
    average("height", .height, .meter),
    average("bmi", .bodyMassIndex, .count),
    average("bodyFat", .bodyFatPercentage, .percent),
    average("leanBodyMass", .leanBodyMass, .kilogram),
    average("waistCircumference", .waistCircumference, .meter),
  ]

  private static let nutrients: [AHType] = [
    total("biotin", .dietaryBiotin, .gram),
    total("caffeine", .dietaryCaffeine, .gram),
    total("calcium", .dietaryCalcium, .gram),
    total("carbohydrates", .dietaryCarbohydrates, .gram),
    total("chloride", .dietaryChloride, .gram),
    total("cholesterol", .dietaryCholesterol, .gram),
    total("copper", .dietaryCopper, .gram),
    total("fatMonounsaturated", .dietaryFatMonounsaturated, .gram),
    total("fatPolyunsaturated", .dietaryFatPolyunsaturated, .gram),
    total("fatSaturated", .dietaryFatSaturated, .gram),
    total("fatTotal", .dietaryFatTotal, .gram),
    total("fiber", .dietaryFiber, .gram),
    total("folate", .dietaryFolate, .gram),
    total("iodine", .dietaryIodine, .gram),
    total("iron", .dietaryIron, .gram),
    total("magnesium", .dietaryMagnesium, .gram),
    total("manganese", .dietaryManganese, .gram),
    total("molybdenum", .dietaryMolybdenum, .gram),
    total("niacin", .dietaryNiacin, .gram),
    total("pantothenicAcid", .dietaryPantothenicAcid, .gram),
    total("phosphorus", .dietaryPhosphorus, .gram),
    total("potassium", .dietaryPotassium, .gram),
    total("protein", .dietaryProtein, .gram),
    total("riboflavin", .dietaryRiboflavin, .gram),
    total("selenium", .dietarySelenium, .gram),
    total("sodium", .dietarySodium, .gram),
    total("sugar", .dietarySugar, .gram),
    total("thiamin", .dietaryThiamin, .gram),
    total("vitaminA", .dietaryVitaminA, .gram),
    total("vitaminB6", .dietaryVitaminB6, .gram),
    total("vitaminB12", .dietaryVitaminB12, .gram),
    total("vitaminC", .dietaryVitaminC, .gram),
    total("vitaminD", .dietaryVitaminD, .gram),
    total("vitaminE", .dietaryVitaminE, .gram),
    total("vitaminK", .dietaryVitaminK, .gram),
    total("zinc", .dietaryZinc, .gram),
  ]

  private static let others: [AHType] = [
    other("mindfulMinutes", .mindful, unit: .minute, sums: true, saves: true),
    other("standHours", .stand, unit: .count, sums: true),
    other("sleep", .sleep, saves: true),
    other("bloodPressure", .bloodPressure, saves: true),
    other("food", .food, saves: true),
    other("electrocardiogram", .electrocardiogram, unit: .perMinute),
    other("heartbeat", .heartbeat, unit: .count),
    other("workouts", .workouts, saves: true),
    other("workoutRoutes", .routes),
    other("activityRings", .rings),
    other("birthDate", .birthDate),
    other("sex", .sex),
    other("bloodType", .bloodType),
  ]
}

/// Our words for one HealthKit enumeration, with its raw numbers. A number without a word is one this
/// version does not know.
struct AHWords: Sendable, Hashable {
  let numbers: [String: Int]

  func number(_ word: String) -> Int? { numbers[word] }

  func word(_ number: Int) -> String? { numbers.first { $0.value == number }?.key }

  static let sleep = AHWords(numbers: [
    "inBed": 0, "unspecified": 1, "awake": 2, "core": 3, "deep": 4, "rem": 5,
  ])

  static let stand = AHWords(numbers: ["stood": 0, "idle": 1])

  static let mealTime = AHWords(numbers: ["beforeMeal": 1, "afterMeal": 2])

  static let insulinReason = AHWords(numbers: ["basal": 1, "bolus": 2])

  static let electrocardiogram = AHWords(numbers: [
    "sinusRhythm": 1, "atrialFibrillation": 2, "inconclusiveLowHeartRate": 3,
    "inconclusiveHighHeartRate": 4, "inconclusivePoorReading": 5, "inconclusiveOther": 6,
    "unrecognized": 100,
  ])

  static let sex = AHWords(numbers: ["female": 1, "male": 2, "other": 3])

  static let bloodType = AHWords(numbers: [
    "A+": 1, "A-": 2, "B+": 3, "B-": 4, "AB+": 5, "AB-": 6, "O+": 7, "O-": 8,
  ])

  static let workoutEvent = AHWords(numbers: [
    "pause": 1, "resume": 2, "lap": 3, "marker": 4, "motionPaused": 5, "motionResumed": 6,
    "segment": 7, "pauseOrResumeRequest": 8,
  ])

  /// HealthKit has no activity 81.
  static let activity = AHWords(numbers: [
    "americanFootball": 1, "archery": 2, "australianFootball": 3, "badminton": 4, "baseball": 5,
    "basketball": 6, "bowling": 7, "boxing": 8, "climbing": 9, "cricket": 10, "crossTraining": 11,
    "curling": 12, "cycling": 13, "dance": 14, "danceInspiredTraining": 15, "elliptical": 16,
    "equestrianSports": 17, "fencing": 18, "fishing": 19, "functionalStrengthTraining": 20, "golf": 21,
    "gymnastics": 22, "handball": 23, "hiking": 24, "hockey": 25, "hunting": 26, "lacrosse": 27,
    "martialArts": 28, "mindAndBody": 29, "mixedMetabolicCardioTraining": 30, "paddleSports": 31,
    "play": 32, "preparationAndRecovery": 33, "racquetball": 34, "rowing": 35, "rugby": 36,
    "running": 37, "sailing": 38, "skatingSports": 39, "snowSports": 40, "soccer": 41, "softball": 42,
    "squash": 43, "stairClimbing": 44, "surfingSports": 45, "swimming": 46, "tableTennis": 47,
    "tennis": 48, "trackAndField": 49, "traditionalStrengthTraining": 50, "volleyball": 51,
    "walking": 52, "waterFitness": 53, "waterPolo": 54, "waterSports": 55, "wrestling": 56, "yoga": 57,
    "barre": 58, "coreTraining": 59, "crossCountrySkiing": 60, "downhillSkiing": 61, "flexibility": 62,
    "highIntensityIntervalTraining": 63, "jumpRope": 64, "kickboxing": 65, "pilates": 66,
    "snowboarding": 67, "stairs": 68, "stepTraining": 69, "wheelchairWalkPace": 70,
    "wheelchairRunPace": 71, "taiChi": 72, "mixedCardio": 73, "handCycling": 74, "discSports": 75,
    "fitnessGaming": 76, "cardioDance": 77, "socialDance": 78, "pickleball": 79, "cooldown": 80,
    "swimBikeRun": 82, "transition": 83, "underwaterDiving": 84, "other": 3000,
  ])
}
