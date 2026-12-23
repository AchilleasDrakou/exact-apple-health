import Foundation

// Questions. Values are as the app sent them; the facade checks them.

public struct AHRange: Sendable, Equatable {
  public var start: Double?
  public var end: Double?
  public var date: String?
  public var zone: String?

  public init(
    start: Double? = nil, end: Double? = nil, date: String? = nil, zone: String? = nil
  ) {
    self.start = start
    self.end = end
    self.date = date
    self.zone = zone
  }
}

public struct AHStatisticsQuery: Sendable, Equatable {
  public var type: String?
  public var range: AHRange
  public var interval: String?
  public var unit: String?
  public var includeManual: Bool?
  public var appleQuantityType: String?
  public var appleUnit: String?
  public var appleStatistics: String?

  public init(
    type: String?, range: AHRange, interval: String? = nil, unit: String? = nil,
    includeManual: Bool? = nil, appleQuantityType: String? = nil, appleUnit: String? = nil,
    appleStatistics: String? = nil
  ) {
    self.type = type
    self.range = range
    self.interval = interval
    self.unit = unit
    self.includeManual = includeManual
    self.appleQuantityType = appleQuantityType
    self.appleUnit = appleUnit
    self.appleStatistics = appleStatistics
  }
}

public struct AHSamplesQuery: Sendable, Equatable {
  public var type: String
  public var range: AHRange
  public var order: String?
  public var limit: Double?
  public var after: String?
  public var unit: String?
  public var includeManual: Bool?
  public var metadata: Bool?

  public init(
    type: String, range: AHRange = AHRange(), order: String? = nil, limit: Double? = nil,
    after: String? = nil, unit: String? = nil, includeManual: Bool? = nil, metadata: Bool? = nil
  ) {
    self.type = type
    self.range = range
    self.order = order
    self.limit = limit
    self.after = after
    self.unit = unit
    self.includeManual = includeManual
    self.metadata = metadata
  }
}

public struct AHSleepQuery: Sendable, Equatable {
  public var range: AHRange
  public var gapMinutes: Double?
  public var sourceBundleId: String?

  public init(range: AHRange, gapMinutes: Double? = nil, sourceBundleId: String? = nil) {
    self.range = range
    self.gapMinutes = gapMinutes
    self.sourceBundleId = sourceBundleId
  }
}

public struct AHWorkoutsQuery: Sendable, Equatable {
  public var range: AHRange
  public var order: String?
  public var limit: Double?
  public var after: String?
  public var includeManual: Bool?
  public var metadata: Bool?

  public init(
    range: AHRange, order: String? = nil, limit: Double? = nil, after: String? = nil,
    includeManual: Bool? = nil, metadata: Bool? = nil
  ) {
    self.range = range
    self.order = order
    self.limit = limit
    self.after = after
    self.includeManual = includeManual
    self.metadata = metadata
  }
}

public struct AHChangesQuery: Sendable, Equatable {
  public var type: String
  public var after: String?
  public var start: Double?
  public var limit: Double?
  public var unit: String?
  public var metadata: Bool?

  public init(
    type: String, after: String? = nil, start: Double? = nil, limit: Double? = nil,
    unit: String? = nil, metadata: Bool? = nil
  ) {
    self.type = type
    self.after = after
    self.start = start
    self.limit = limit
    self.unit = unit
    self.metadata = metadata
  }
}

public struct AHPart: Sendable, Equatable, Codable {
  public var type: String
  public var value: Double
  public var unit: String

  public init(type: String, value: Double, unit: String) {
    self.type = type
    self.value = value
    self.unit = unit
  }
}

public struct AHMetadata: Sendable, Equatable, Codable {
  public var key: String
  public var value: String

  public init(key: String, value: String) {
    self.key = key
    self.value = value
  }
}

public struct AHSampleInit: Sendable, Equatable, Codable {
  public var type: String
  public var start: Double
  public var end: Double?
  public var value: Double?
  public var unit: String?
  public var category: String?
  public var name: String?
  public var parts: [AHPart]?
  public var zone: String?
  public var manual: Bool?
  public var syncId: String?
  public var syncVersion: Double?
  public var metadata: [AHMetadata]?

  public init(
    type: String, start: Double, end: Double? = nil, value: Double? = nil, unit: String? = nil,
    category: String? = nil, name: String? = nil, parts: [AHPart]? = nil, zone: String? = nil,
    manual: Bool? = nil, syncId: String? = nil, syncVersion: Double? = nil,
    metadata: [AHMetadata]? = nil
  ) {
    self.type = type
    self.start = start
    self.end = end
    self.value = value
    self.unit = unit
    self.category = category
    self.name = name
    self.parts = parts
    self.zone = zone
    self.manual = manual
    self.syncId = syncId
    self.syncVersion = syncVersion
    self.metadata = metadata
  }
}

public struct AHWorkoutInit: Sendable, Equatable, Codable {
  public var activity: String
  public var start: Double
  public var end: Double
  public var energy: Double?
  public var distance: Double?
  public var indoor: Bool?
  public var zone: String?
  public var manual: Bool?
  public var syncId: String?
  public var syncVersion: Double?
  public var metadata: [AHMetadata]?

  public init(
    activity: String, start: Double, end: Double, energy: Double? = nil, distance: Double? = nil,
    indoor: Bool? = nil, zone: String? = nil, manual: Bool? = nil, syncId: String? = nil,
    syncVersion: Double? = nil, metadata: [AHMetadata]? = nil
  ) {
    self.activity = activity
    self.start = start
    self.end = end
    self.energy = energy
    self.distance = distance
    self.indoor = indoor
    self.zone = zone
    self.manual = manual
    self.syncId = syncId
    self.syncVersion = syncVersion
    self.metadata = metadata
  }
}

// Answers. Property names are the field names of the shapes in exact.json, so an encoded answer is
// the reply. Times are whole milliseconds since 1970.

/// Has no word for "granted": HealthKit never says that a read was allowed.
public enum AHReadState: String, Sendable, Encodable {
  case prompt, unknown
}

public enum AHWriteState: String, Sendable, Encodable {
  case prompt, granted, denied
}

public enum AHRequestStatus: String, Sendable, Encodable {
  case shouldRequest, unnecessary, unknown
}

public struct AHTypeStatus: Sendable, Equatable, Encodable {
  public let type: String
  public let read: AHReadState
  public let since: Double?
  public let complete = false
}

public struct AHWriteStatus: Sendable, Equatable, Encodable {
  public let type: String
  public let write: AHWriteState
}

public struct AHAppleStatus: Sendable, Equatable, Encodable {
  public let requestStatus: AHRequestStatus
}

public struct AHStatus: Sendable, Equatable, Encodable {
  public let available: Bool
  public let state: AHReadState
  public let types: [AHTypeStatus]
  public let writes: [AHWriteStatus]
  public let apple: AHAppleStatus?
}

public struct AHBucket: Sendable, Equatable, Encodable {
  public let start: Double
  public let end: Double
  public let value: Double?
  public let min: Double?
  public let max: Double?
  public let latest: Double?
}

public struct AHStatistics: Sendable, Equatable, Encodable {
  public let type: String
  public let unit: String
  public let zone: String
  public let since: Double?
  public let complete = false
  public let buckets: [AHBucket]
}

public struct AHAppleSample: Sendable, Equatable, Encodable {
  public let sourceBundleId: String?
  public let device: String?
}

public struct AHSample: Sendable, Equatable, Encodable {
  public let id: String
  public let start: Double
  public let end: Double
  public let value: Double?
  public let category: String?
  public let name: String?
  public let parts: [AHPart]
  public let zone: String?
  public let manual: Bool
  public let source: String?
  public let syncId: String?
  public let metadata: [AHMetadata]
  public let apple: AHAppleSample
}

public struct AHSamplePage: Sendable, Equatable, Encodable {
  public let type: String
  public let unit: String?
  public let start: Double?
  public let end: Double?
  public let zone: String
  public let samples: [AHSample]
  public let next: String?
  public let since: Double?
  public let complete = false
}

public struct AHSleepStage: Sendable, Equatable, Encodable {
  public let stage: String
  public let start: Double
  public let end: Double
}

public struct AHSleepSession: Sendable, Equatable, Encodable {
  public let date: String
  public let start: Double
  public let end: Double
  public let asleepMinutes: Double?
  public let awakeMinutes: Double?
  public let coreMinutes: Double?
  public let deepMinutes: Double?
  public let remMinutes: Double?
  public let unspecifiedMinutes: Double?
  public let inBedMinutes: Double?
  public let stages: [AHSleepStage]
  public let zone: String?
  public let source: String?
  public let apple: AHAppleSample
}

public struct AHSleep: Sendable, Equatable, Encodable {
  public let zone: String
  public let sessions: [AHSleepSession]
  public let since: Double?
  public let complete = false
}

public struct AHWorkoutEvent: Sendable, Equatable, Encodable {
  public let type: String
  public let start: Double
  public let end: Double
}

public struct AHAppleWorkout: Sendable, Equatable, Encodable {
  public let activityType: String
  public let sourceBundleId: String?
  public let device: String?
}

public struct AHWorkout: Sendable, Equatable, Encodable {
  public let id: String
  public let activity: String
  public let start: Double
  public let end: Double
  public let duration: Double
  public let distance: Double?
  public let energy: Double?
  public let indoor: Bool?
  public let events: [AHWorkoutEvent]
  public let zone: String?
  public let manual: Bool
  public let source: String?
  public let syncId: String?
  public let metadata: [AHMetadata]
  public let apple: AHAppleWorkout
}

public struct AHWorkoutPage: Sendable, Equatable, Encodable {
  public let workouts: [AHWorkout]
  public let durationUnit = "s"
  public let distanceUnit = "m"
  public let energyUnit = "kcal"
  public let next: String?
  public let since: Double?
  public let complete = false
}

public struct AHChanges: Sendable, Equatable, Encodable {
  public let type: String
  public let unit: String?
  public let samples: [AHSample]
  public let workouts: [AHWorkout]
  public let deleted: [String]
  public let next: String
  public let more: Bool
  public let since: Double?
  public let complete = false
}

public struct AHRoutePoint: Sendable, Equatable, Encodable {
  public let at: Double
  public let part: Int
  public let latitude: Double
  public let longitude: Double
  public let altitudeMeters: Double?
  public let horizontalAccuracyMeters: Double?
  public let verticalAccuracyMeters: Double?
  public let metersPerSecond: Double?
  public let courseDegrees: Double?
}

public struct AHRoute: Sendable, Equatable, Encodable {
  public let id: String
  public let points: [AHRoutePoint]
  public let next: String?
}

public struct AHSeriesPoint: Sendable, Equatable, Encodable {
  public let atSeconds: Double
  public let volts: Double?
  public let gap: Bool
}

public struct AHSeries: Sendable, Equatable, Encodable {
  public let id: String
  public let start: Double
  public let samplingHertz: Double?
  public let points: [AHSeriesPoint]
  public let next: String?
}

public struct AHRings: Sendable, Equatable, Encodable {
  public enum MoveMode: String, Sendable, Encodable {
    case activeEnergy, moveTime
  }

  public let date: String
  public let activeEnergyKcal: Double
  public let activeEnergyGoalKcal: Double?
  public let moveMinutes: Double?
  public let moveGoalMinutes: Double?
  public let exerciseMinutes: Double
  public let exerciseGoalMinutes: Double?
  public let standHours: Double
  public let standGoalHours: Double?
  public let moveMode: MoveMode
  public let paused: Bool?
}

public struct AHProfile: Sendable, Equatable, Encodable {
  public let birthDate: String?
  public let sex: String?
  public let bloodType: String?
}

extension Date {
  init(milliseconds: Double) {
    self.init(timeIntervalSince1970: milliseconds / 1000)
  }

  var milliseconds: Double { (timeIntervalSince1970 * 1000).rounded() }
}

extension AHSample {
  init(_ row: AHRow, metadata: Bool) {
    self.init(
      id: row.id.uuidString, start: row.start.milliseconds, end: row.end.milliseconds,
      value: row.value, category: row.category, name: row.name, parts: row.parts, zone: row.zone,
      manual: row.manual, source: row.source, syncId: row.syncId,
      metadata: metadata ? row.metadata : [],
      apple: AHAppleSample(sourceBundleId: row.sourceBundleId, device: row.device))
  }
}

extension AHWorkout {
  /// Nil when the row is not a workout.
  init?(_ row: AHRow, metadata: Bool) {
    guard let facts = row.workout else { return nil }
    let activity = AHWords.activity.word(facts.activityType)
    self.init(
      id: row.id.uuidString, activity: activity ?? "other", start: row.start.milliseconds,
      end: row.end.milliseconds, duration: facts.duration, distance: facts.distance,
      energy: facts.energy, indoor: facts.indoor,
      events: facts.events.compactMap { event in
        AHWords.workoutEvent.word(event.type).map { word in
          AHWorkoutEvent(
            type: word, start: event.start.milliseconds, end: event.end.milliseconds)
        }
      },
      zone: row.zone, manual: row.manual, source: row.source, syncId: row.syncId,
      metadata: metadata ? row.metadata : [],
      apple: AHAppleWorkout(
        activityType: activity ?? String(facts.activityType), sourceBundleId: row.sourceBundleId,
        device: row.device))
  }
}

extension AHRoutePoint {
  init(_ point: AHPoint, part: Int) {
    self.init(
      at: point.at.milliseconds, part: part, latitude: point.latitude, longitude: point.longitude,
      altitudeMeters: point.altitude, horizontalAccuracyMeters: point.horizontalAccuracy,
      verticalAccuracyMeters: point.verticalAccuracy, metersPerSecond: point.speed,
      courseDegrees: point.course)
  }
}
