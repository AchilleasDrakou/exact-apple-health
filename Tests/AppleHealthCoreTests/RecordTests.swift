import CoreLocation
import Foundation
import HealthKit
import Testing

@testable import AppleHealthCore

private let start = october(12, 12)
private let end = october(12, 13)

private func draft(
  _ word: String, value: Double? = nil, unit: AHUnit? = nil, category: String? = nil
) throws -> AHDraft {
  AHDraft(
    type: try AHType.find(word, for: .save), start: instant(start), end: instant(end), value: value,
    unit: unit, category: category)
}

private func location(accuracy: Double, vertical: Double, speed: Double, course: Double)
  -> CLLocation
{
  CLLocation(
    coordinate: CLLocationCoordinate2D(latitude: 48.85, longitude: 2.35), altitude: 35,
    horizontalAccuracy: accuracy, verticalAccuracy: vertical, course: course, speed: speed,
    timestamp: instant(start))
}

/// HealthKit's own objects can be made on a Mac, only its store is missing.
@Suite struct RecordTests {
  // Fails if a refused read is reported as denied, which HealthKit never tells.
  @Test func healthErrorsBecomeOurWords() {
    let table: [(HKError.Code, AHFailure.Word, AHFailure.Word)] = [
      (.errorHealthDataUnavailable, .unavailable, .unavailable),
      (.errorHealthDataRestricted, .restricted, .restricted),
      (.errorAuthorizationNotDetermined, .requestHealthAuthorization, .requestHealthAuthorization),
      (.errorAuthorizationDenied, .failed, .denied),
      (.errorRequiredAuthorizationDenied, .failed, .denied),
      (.errorDatabaseInaccessible, .locked, .locked),
      (.errorUserCanceled, .cancelled, .cancelled),
      (.errorInvalidArgument, .invalid, .invalid),
      (.unknownError, .failed, .failed),
    ]
    for (code, read, write) in table {
      let error = NSError(domain: HKErrorDomain, code: code.rawValue)
      #expect(AHFailure(health: error).word == read, "\(code.rawValue)")
      #expect(AHFailure(health: error, writing: true).word == write, "\(code.rawValue)")
    }
    #expect(AHFailure(health: CancellationError()).word == .cancelled)
    #expect(AHFailure(health: URLError(.badURL), writing: true).word == .failed)
  }

  // Fails if a type is summed that HealthKit averages, or the other way round.
  @Test func sumsFollowHealthKitsStyle() {
    for type in AHType.all {
      guard let quantity = type.quantityType else { continue }
      #expect(type.sums == (quantity.aggregationStyle == .cumulative), "\(type.word)")
    }
  }

  // Fails if a percentage is stored as 16.7 where HealthKit keeps 0.167.
  @Test func percentIsStoredAsAShare() throws {
    for (value, unit) in [(16.7, AHUnit.percent), (0.167, .fraction)] {
      let sample = try #require(
        try draft("bodyFat", value: value, unit: unit).sample() as? HKQuantitySample)
      #expect(abs(sample.quantity.doubleValue(for: .percent()) - 0.167) < 1e-9)
      let read = try #require(sample.quantity.number(in: unit))
      #expect(abs(read - value) < 1e-9)
    }
  }

  @Test func whatTheWriterSaysIsStored() throws {
    var made = try draft("insulin", value: 4, unit: .internationalUnit, category: "bolus")
    made.zone = "Europe/Paris"
    made.manual = true
    made.sync = AHSync(id: "dose", version: 3)
    made.metadata = [AHMetadata(key: "pen", value: "left")]
    let sample = try #require(try made.sample() as? HKQuantitySample)
    #expect(sample.startDate == instant(start))
    #expect(sample.endDate == instant(end))
    let facts = try #require(sample.metadata)
    #expect(facts[HKMetadataKeyTimeZone] as? String == "Europe/Paris")
    #expect(facts[HKMetadataKeyWasUserEntered] as? Bool == true)
    #expect(facts[HKMetadataKeySyncIdentifier] as? String == "dose")
    #expect(facts[HKMetadataKeySyncVersion] as? Int == 3)
    #expect(facts["pen"] as? String == "left")
    #expect(
      facts[HKMetadataKeyInsulinDeliveryReason] as? Int == HKInsulinDeliveryReason.bolus.rawValue)
  }

  @Test func aFoodCarriesItsPartsWithTheirOwnSyncIds() throws {
    var made = try draft("food")
    made.name = "Oats"
    made.sync = AHSync(id: "oats", version: 1)
    made.parts = [
      AHDraft.Part(
        type: try AHType.find("protein", for: .save), value: 20_000, unit: .milligram),
      AHDraft.Part(
        type: try AHType.find("dietaryEnergy", for: .save), value: 150, unit: .kilocalorie),
    ]
    let food = try #require(try made.sample() as? HKCorrelation)
    #expect(food.metadata?[HKMetadataKeyFoodType] as? String == "Oats")
    let parts = food.objects.compactMap { $0 as? HKQuantitySample }
    let ids = parts.compactMap { $0.metadata?[HKMetadataKeySyncIdentifier] as? String }
    #expect(Set(ids) == ["oats/protein", "oats/dietaryEnergy"])
    let protein = parts.first { $0.quantityType == HKQuantityType(.dietaryProtein) }
    #expect(protein?.quantity.doubleValue(for: .gram()) == 20)
  }

  // Fails if what is saved does not read back as it was given.
  @Test func aSavedSampleReadsBackTheSame() throws {
    var made = try draft("bodyFat", value: 16.7, unit: .percent)
    made.zone = "Europe/Paris"
    made.manual = true
    made.sync = AHSync(id: "fat", version: 2)
    let fat = AHRow(try made.sample(), type: made.type, unit: nil)
    #expect(abs((fat.value ?? 0) - 16.7) < 1e-9)
    #expect(fat.start == instant(start))
    #expect(fat.end == instant(end))
    #expect(fat.zone == "Europe/Paris")
    #expect(fat.manual)
    #expect(fat.syncId == "fat")
    #expect(fat.metadata.contains(AHMetadata(key: HKMetadataKeyWasUserEntered, value: "1")))

    let glucose = try draft(
      "bloodGlucose", value: 5.5, unit: .millimolePerLiter, category: "afterMeal")
    let read = AHRow(try glucose.sample(), type: glucose.type, unit: .milligramPerDeciliter)
    #expect(read.category == "afterMeal")
    #expect(abs((read.value ?? 0) - 99.09) < 0.1)

    let mindful = try draft("mindfulMinutes")
    #expect(AHRow(try mindful.sample(), type: mindful.type, unit: nil).value == 60)
    let sleep = try draft("sleep", category: "deep")
    let night = AHRow(try sleep.sample(), type: sleep.type, unit: nil)
    #expect(night.category == "deep")
    #expect(night.value == nil)

    var pressure = try draft("bloodPressure")
    pressure.parts = AHType.pressureParts.map {
      AHDraft.Part(type: $0, value: $0.word.hasSuffix("Systolic") ? 16 : 10.7, unit: .kilopascal)
    }
    let parts = AHRow(try pressure.sample(), type: pressure.type, unit: nil).parts
    #expect(parts.map(\.unit) == ["mmHg", "mmHg"])
    #expect(parts.map { ($0.value).rounded() } == [120, 80])
  }

  @Test func sleepStagesHaveHealthKitsNumbers() throws {
    let stages: [(String, HKCategoryValueSleepAnalysis)] = [
      ("inBed", .inBed), ("unspecified", .asleepUnspecified), ("awake", .awake),
      ("core", .asleepCore), ("deep", .asleepDeep), ("rem", .asleepREM),
    ]
    for (word, value) in stages {
      let sample = try draft("sleep", category: word).sample() as? HKCategorySample
      #expect(sample?.value == value.rawValue, "\(word)")
    }
  }

  @Test func activitiesHaveHealthKitsNumbers() {
    let activities: [(String, HKWorkoutActivityType)] = [
      ("americanFootball", .americanFootball), ("elliptical", .elliptical), ("running", .running),
      ("walking", .walking), ("yoga", .yoga), ("barre", .barre), ("handCycling", .handCycling),
      ("cooldown", .cooldown), ("swimBikeRun", .swimBikeRun), ("other", .other),
      ("underwaterDiving", .underwaterDiving),
    ]
    for (word, activity) in activities {
      #expect(AHWords.activity.number(word) == Int(activity.rawValue), "\(word)")
    }
  }

  // Fails if a sample HealthKit would raise an exception for is made.
  @Test func durationsOutsideTheLimitAreInvalid() async throws {
    var checked = 0
    for type in AHType.all where type.allows(.save) {
      guard let unit = type.unit, let quantity = type.quantityType,
        quantity.isMaximumDurationRestricted
      else { continue }
      var long = try draft(
        type.word, value: 1, unit: unit, category: type.word == "insulin" ? "basal" : nil)
      _ = try long.sample()
      long.end = long.start.addingTimeInterval(quantity.maximumAllowedDuration + 1)
      let word = await failureWord { try long.sample() }
      #expect(word == .invalid, "\(type.word)")
      checked += 1
    }
    #expect(checked > 0)
  }

  // Fails if a value the sensor marked as not valid is passed on as a number.
  @Test func negativeSensorValuesAreNone() throws {
    let bad = location(accuracy: -1, vertical: 3, speed: 2, course: 90)
    #expect(AHPoint(bad) == nil)
    let rough = try #require(
      AHPoint(location(accuracy: 5, vertical: -1, speed: -1, course: -1)))
    #expect(rough.horizontalAccuracy == 5)
    #expect(rough.altitude == nil)
    #expect(rough.verticalAccuracy == nil)
    #expect(rough.speed == nil)
    #expect(rough.course == nil)
    let good = try #require(AHPoint(location(accuracy: 5, vertical: 3, speed: 0, course: 0)))
    #expect(good.altitude == 35)
    #expect(good.speed == 0)
    #expect(good.course == 0)
  }
}
