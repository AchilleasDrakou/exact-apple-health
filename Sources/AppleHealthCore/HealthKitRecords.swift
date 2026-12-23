import CoreLocation
import Foundation
import HealthKit

// Between HealthKit's objects and ours. Reading never fails: a value this version does not know is
// left out, because one unreadable sample must not stop a sync.

extension AHType {
  var quantityType: HKQuantityType? {
    identifier.map { HKQuantityType(HKQuantityTypeIdentifier(rawValue: $0)) }
  }

  /// What a query asks for. Nil for a type without samples.
  var sampleType: HKSampleType? {
    switch kind {
    case .quantity: return quantityType
    case .mindful: return HKCategoryType(.mindfulSession)
    case .stand: return HKCategoryType(.appleStandHour)
    case .sleep: return HKCategoryType(.sleepAnalysis)
    case .bloodPressure: return HKCorrelationType(.bloodPressure)
    case .food: return HKCorrelationType(.food)
    case .electrocardiogram: return HKObjectType.electrocardiogramType()
    case .heartbeat: return HKSeriesType.heartbeat()
    case .workouts: return HKObjectType.workoutType()
    case .routes: return HKSeriesType.workoutRoute()
    case .rings, .birthDate, .sex, .bloodType: return nil
    }
  }

  func readable() throws -> HKSampleType {
    guard let sampleType else { throw AHFailure(.invalid, "\(word) is not read as samples") }
    return sampleType
  }

  /// What permission is asked for. A correlation cannot be asked for, so its parts stand in for it.
  var permissions: [HKObjectType] {
    switch kind {
    case .bloodPressure: return Self.pressureParts.compactMap(\.quantityType)
    case .food: return Self.foodParts.compactMap(\.quantityType)
    case .rings: return [HKObjectType.activitySummaryType()]
    case .birthDate: return [HKCharacteristicType(.dateOfBirth)]
    case .sex: return [HKCharacteristicType(.biologicalSex)]
    case .bloodType: return [HKCharacteristicType(.bloodType)]
    default: return [sampleType].compactMap { $0 }
    }
  }

  /// What a request to read must name. HealthKit raises an exception when one of these two is asked
  /// for without the type it belongs to.
  var readRequest: [HKObjectType] {
    switch kind {
    case .heartbeat: return permissions + [HKQuantityType(.heartRateVariabilitySDNN)]
    case .routes: return permissions + [HKObjectType.workoutType()]
    default: return permissions
    }
  }

  /// The metadata key that holds a quantity's category.
  fileprivate var categoryKey: String? {
    switch word {
    case "bloodGlucose": return HKMetadataKeyBloodGlucoseMealTime
    case "insulin": return HKMetadataKeyInsulinDeliveryReason
    default: return nil
    }
  }
}

extension HKQuantity {
  /// Nil for a unit that does not fit, where HealthKit would raise an exception.
  func number(in unit: HKUnit) -> Double? {
    guard self.is(compatibleWith: unit) else { return nil }
    let number = doubleValue(for: unit)
    return number.isFinite ? number : nil
  }

  func number(in unit: AHUnit) -> Double? {
    number(in: unit.hk).map { $0 * unit.scale }
  }
}

// MARK: - Reading

extension AHTotals {
  /// Nil when the bucket has no data.
  init?(_ statistics: HKStatistics, unit: AHUnit) {
    self.init(
      sum: statistics.sumQuantity()?.number(in: unit),
      average: statistics.averageQuantity()?.number(in: unit),
      min: statistics.minimumQuantity()?.number(in: unit),
      max: statistics.maximumQuantity()?.number(in: unit),
      latest: statistics.mostRecentQuantity()?.number(in: unit))
    if self == AHTotals() { return nil }
  }
}

extension AHRow {
  init(_ sample: HKSample, type: AHType, unit: AHUnit?) {
    self.init(id: sample.uuid, start: sample.startDate, end: sample.endDate)
    let facts = sample.metadata ?? [:]
    let revision = sample.sourceRevision
    zone = facts[HKMetadataKeyTimeZone] as? String
    manual = facts[HKMetadataKeyWasUserEntered] as? Bool ?? false
    source = revision.source.name
    sourceBundleId = revision.source.bundleIdentifier
    device = revision.productType
    syncId = facts[HKMetadataKeySyncIdentifier] as? String
    metadata = facts.map { AHMetadata(key: $0.key, value: Self.text($0.value)) }
      .sorted { $0.key < $1.key }

    let unit = unit ?? type.unit
    switch sample {
    case let sample as HKQuantitySample:
      value = unit.flatMap { sample.quantity.number(in: $0) }
      if let key = type.categoryKey, let number = facts[key] as? Int {
        category = type.categories?.word(number)
      }
    case let sample as HKCategorySample:
      category = type.categories?.word(sample.value)
      if type.kind == .mindful {
        let length = HKQuantity(
          unit: .second(), doubleValue: sample.endDate.timeIntervalSince(sample.startDate))
        value = unit.flatMap { length.number(in: $0) }
      } else if type.kind == .stand {
        value = category.map { $0 == "stood" ? 1 : 0 }
      }
    case let sample as HKCorrelation:
      name = facts[HKMetadataKeyFoodType] as? String
      parts = Self.parts(
        sample, of: type.kind == .bloodPressure ? AHType.pressureParts : AHType.foodParts)
    case let sample as HKElectrocardiogram:
      category = type.categories?.word(sample.classification.rawValue)
      value = unit.flatMap { sample.averageHeartRate?.number(in: $0) }
    case let sample as HKHeartbeatSeriesSample:
      value = Double(sample.count)
    case let sample as HKWorkout:
      workout = AHWorkoutFacts(sample)
    default:
      break
    }
  }

  private static func parts(_ correlation: HKCorrelation, of types: [AHType]) -> [AHPart] {
    let samples = correlation.objects.compactMap { $0 as? HKQuantitySample }
    return types.flatMap { type in
      samples.filter { $0.quantityType.identifier == type.identifier }.compactMap { sample in
        guard let unit = type.unit, let value = sample.quantity.number(in: unit) else { return nil }
        return AHPart(type: type.word, value: value, unit: unit.rawValue)
      }
    }
  }

  private static func text(_ value: Any) -> String {
    switch value {
    case let text as String: return text
    case let date as Date: return String(format: "%.0f", date.milliseconds)
    case let number as NSNumber: return number.stringValue
    default: return String(describing: value)
    }
  }
}

extension AHWorkoutFacts {
  init(_ workout: HKWorkout) {
    let energy =
      workout.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()
      ?? workout.totalEnergyBurned
    self.init(
      activityType: Int(workout.workoutActivityType.rawValue), duration: workout.duration,
      distance: Self.distance(workout), energy: energy?.number(in: AHUnit.kilocalorie),
      indoor: workout.metadata?[HKMetadataKeyIndoorWorkout] as? Bool,
      events: (workout.workoutEvents ?? []).map { event in
        Event(
          type: event.type.rawValue, start: event.dateInterval.start, end: event.dateInterval.end)
      })
  }

  private static func distance(_ workout: HKWorkout) -> Double? {
    func sum(_ identifier: HKQuantityTypeIdentifier) -> Double? {
      workout.statistics(for: HKQuantityType(identifier))?.sumQuantity()?.number(in: AHUnit.meter)
    }
    let total = workout.totalDistance?.number(in: AHUnit.meter)
    let own: HKQuantityTypeIdentifier
    switch workout.workoutActivityType {
    // One leg's distance is not the whole.
    case .swimBikeRun: return total
    case .cycling, .handCycling: own = .distanceCycling
    case .swimming: own = .distanceSwimming
    case .wheelchairWalkPace, .wheelchairRunPace: own = .distanceWheelchair
    default: own = .distanceWalkingRunning
    }
    if let distance = sum(own) ?? total { return distance }
    var others: [HKQuantityTypeIdentifier] = [.distanceDownhillSnowSports, .distanceWheelchair]
    if #available(iOS 18.0, macOS 15.0, *) {
      others += [
        .distanceCrossCountrySkiing, .distancePaddleSports, .distanceRowing, .distanceSkatingSports,
      ]
    }
    return others.compactMap { sum($0) }.first
  }
}

extension AHPoint {
  /// Nil when the position is not valid. The sensor marks a value as not valid with a negative one.
  init?(_ location: CLLocation) {
    func valid(_ number: Double) -> Double? { number.isFinite && number >= 0 ? number : nil }
    let place = location.coordinate
    guard let horizontal = valid(location.horizontalAccuracy), place.latitude.isFinite,
      place.longitude.isFinite
    else { return nil }
    let vertical = valid(location.verticalAccuracy)
    self.init(
      at: location.timestamp, latitude: place.latitude, longitude: place.longitude,
      altitude: vertical != nil && location.altitude.isFinite ? location.altitude : nil,
      horizontalAccuracy: horizontal, verticalAccuracy: vertical, speed: valid(location.speed),
      course: valid(location.course))
  }
}

extension AHRings {
  init(_ summary: HKActivitySummary, in calendar: Calendar) {
    let timed = summary.activityMoveMode == .appleMoveTime
    var paused: Bool?
    if #available(iOS 18.0, macOS 15.0, *) { paused = summary.isPaused }
    self.init(
      date: AHDays.word(summary.dateComponents(for: calendar)),
      activeEnergyKcal: summary.activeEnergyBurned.number(in: AHUnit.kilocalorie) ?? 0,
      activeEnergyGoalKcal: timed
        ? nil : summary.activeEnergyBurnedGoal.number(in: AHUnit.kilocalorie),
      moveMinutes: timed ? summary.appleMoveTime.number(in: AHUnit.minute) : nil,
      moveGoalMinutes: timed ? summary.appleMoveTimeGoal.number(in: AHUnit.minute) : nil,
      exerciseMinutes: summary.appleExerciseTime.number(in: AHUnit.minute) ?? 0,
      exerciseGoalMinutes: summary.exerciseTimeGoal?.number(in: AHUnit.minute),
      standHours: summary.appleStandHours.number(in: AHUnit.count) ?? 0,
      standGoalHours: summary.standHoursGoal?.number(in: AHUnit.count),
      moveMode: timed ? .moveTime : .activeEnergy, paused: paused)
  }
}

// MARK: - Writing

extension AHDraft {
  func sample() throws -> HKSample {
    var facts = described(metadata, zone: zone, manual: manual, sync: sync)
    switch type.kind {
    case .quantity:
      // HealthKit requires a reason for insulin.
      if let key = type.categoryKey, category != nil || type.word == "insulin" {
        facts[key] = try number()
      }
      return try quantitySample(type, value, unit, from: start, to: end, facts)
    case .mindful, .sleep:
      let categoryType = HKCategoryType(type.kind == .sleep ? .sleepAnalysis : .mindfulSession)
      let value = type.kind == .sleep ? try number() : HKCategoryValue.notApplicable.rawValue
      try categoryType.check(type.word, from: start, to: end)
      return HKCategorySample(
        type: categoryType, value: value, start: start, end: end, metadata: facts)
    case .bloodPressure, .food:
      let correlationType = HKCorrelationType(type.kind == .food ? .food : .bloodPressure)
      guard !parts.isEmpty else { throw AHFailure(.invalid, "\(type.word) needs parts") }
      let samples = try parts.map { part in
        try quantitySample(
          part.type, part.value, part.unit, from: start, to: end,
          described([], zone: zone, manual: manual, sync: sync?.part(part.type.word)))
      }
      if let name { facts[HKMetadataKeyFoodType] = name }
      try correlationType.check(type.word, from: start, to: end)
      return HKCorrelation(
        type: correlationType, start: start, end: end, objects: Set(samples), metadata: facts)
    default:
      throw AHFailure(.invalid, "\(type.word) cannot be saved")
    }
  }

  private func number() throws -> Int {
    guard let category, let number = type.categories?.number(category) else {
      throw AHFailure(.invalid, "\(type.word) needs one of its categories")
    }
    return number
  }
}

extension AHWorkoutDraft {
  /// The types of the samples saved with a workout.
  static let partTypes = [
    HKQuantityType(.activeEnergyBurned), HKQuantityType(.distanceWalkingRunning),
    HKQuantityType(.distanceCycling), HKQuantityType(.distanceSwimming),
  ]

  func configuration() throws -> HKWorkoutConfiguration {
    guard
      let activity = UInt(exactly: activityType).flatMap({ HKWorkoutActivityType(rawValue: $0) })
    else { throw AHFailure(.invalid, "unknown activity") }
    let configuration = HKWorkoutConfiguration()
    configuration.activityType = activity
    if let indoor { configuration.locationType = indoor ? .indoor : .outdoor }
    return configuration
  }

  func healthMetadata() -> [String: Any] {
    var facts = described(metadata, zone: zone, manual: manual, sync: sync)
    if let indoor { facts[HKMetadataKeyIndoorWorkout] = indoor }
    return facts
  }

  /// The energy and the distance, over the whole time of the workout.
  func samples() throws -> [HKSample] {
    var samples: [HKSample] = []
    if let energy {
      let type = AHType.find(identifier: HKQuantityTypeIdentifier.activeEnergyBurned.rawValue)
      samples.append(try sample(type, energy, .kilocalorie, named: "energy"))
    }
    if let distance {
      samples.append(try sample(distanceType, distance, .meter, named: "distance"))
    }
    return samples
  }

  private func sample(
    _ type: AHType?, _ value: Double, _ unit: AHUnit, named name: String
  ) throws -> HKSample {
    guard let type else { throw AHFailure(.invalid, "\(name) has no type to save it as") }
    return try quantitySample(
      type, value, unit, from: start, to: end,
      described([], zone: zone, manual: manual, sync: sync?.part(name)))
  }
}

extension AHSync {
  /// The id of a sample that belongs to a food, a blood pressure or a workout.
  fileprivate func part(_ name: String) -> AHSync {
    AHSync(id: "\(id)/\(name)", version: version)
  }
}

extension HKSampleType {
  /// The allowed durations raise an exception when they are read for a type without a limit.
  fileprivate func check(_ word: String, from start: Date, to end: Date) throws {
    let seconds = end.timeIntervalSince(start)
    guard seconds >= 0 else { throw AHFailure(.invalid, "end must not be before start") }
    if isMaximumDurationRestricted, seconds > maximumAllowedDuration {
      throw AHFailure(
        .invalid, "\(word) can last at most \(maximumAllowedDuration) seconds")
    }
    if isMinimumDurationRestricted, seconds < minimumAllowedDuration {
      throw AHFailure(
        .invalid, "\(word) must last at least \(minimumAllowedDuration) seconds")
    }
  }
}

private func quantitySample(
  _ type: AHType, _ value: Double?, _ unit: AHUnit?, from start: Date, to end: Date,
  _ metadata: [String: Any]
) throws -> HKSample {
  guard let quantityType = type.quantityType, let value, value.isFinite, let unit,
    quantityType.is(compatibleWith: unit.hk)
  else { throw AHFailure(.invalid, "\(type.word) needs a value in a unit that fits") }
  try quantityType.check(type.word, from: start, to: end)
  return HKQuantitySample(
    type: quantityType, quantity: HKQuantity(unit: unit.hk, doubleValue: value / unit.scale),
    start: start, end: end, metadata: metadata)
}

private func described(
  _ own: [AHMetadata], zone: String?, manual: Bool, sync: AHSync?
) -> [String: Any] {
  var facts: [String: Any] = [:]
  for entry in own { facts[entry.key] = entry.value }
  if let zone { facts[HKMetadataKeyTimeZone] = zone }
  if manual { facts[HKMetadataKeyWasUserEntered] = true }
  if let sync {
    facts[HKMetadataKeySyncIdentifier] = sync.id
    facts[HKMetadataKeySyncVersion] = sync.version
  }
  return facts
}
