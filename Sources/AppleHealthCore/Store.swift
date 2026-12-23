import Foundation

/// Everything the facade needs from HealthKit. No HealthKit object crosses it, so tests can use a fake.
///
/// A store throws `AHFailure`, or `CancellationError` when its task is cancelled. A read throws
/// `.denied` never. `bloodPressure` stands for its two quantities in every permission call; `food` is
/// never passed to one.
protocol AHStore: Sendable {
  var available: Bool { get }

  /// Whether the type was ever asked for reading.
  func asks(_ type: AHType) async throws -> AHAsk

  func writeState(_ type: AHType) -> AHWriteState

  /// Shows Apple's sheet when there is something new to ask.
  func request(read: [AHType], write: [AHType]) async throws

  /// The start of the limited window by type word. Types without a known window are absent.
  func windows(_ types: [AHType]) async -> [String: Date]

  /// One entry per bucket of the run, nil for a bucket without data. Quantities only.
  func totals(
    _ type: AHType, unit: AHUnit, run: AHRun, includeManual: Bool
  ) async throws -> [AHTotals?]

  /// Rows sorted by start. `metadata` is always filled in.
  func rows(
    _ type: AHType, unit: AHUnit?, filter: AHFilter, newest: Bool, limit: Int?
  ) async throws -> [AHRow]

  /// `limit` counts rows and deletions together. An anchor that cannot be used is `.cursorStale`.
  func delta(
    _ type: AHType, unit: AHUnit?, filter: AHFilter, anchor: Data?, limit: Int
  ) async throws -> AHDelta

  /// In any order. `.notFound` when there is no such workout.
  func routeParts(workout: UUID) async throws -> [AHRoutePart]

  /// The first `limit` valid points at or after `start`, by time. `.notFound` when the part is gone.
  func points(part: UUID, from start: Date?, limit: Int) async throws -> [AHPoint]

  /// Up to `limit` points after the first `skip`. `.notFound` when there is no such sample.
  func series(_ type: AHType, id: UUID, skip: Int, limit: Int) async throws -> AHSeriesSlice

  /// Both days included. The components hold year, month and day only.
  func rings(from first: DateComponents, to last: DateComponents) async throws -> [AHRings]

  /// Reads only the facts in `types` and leaves the others nil.
  func profile(_ types: [AHType]) throws -> AHProfile

  /// All or none. Checks each type's allowed duration before it makes a sample. Ids are in order.
  func save(_ drafts: [AHDraft]) async throws -> [UUID]

  /// Nil when the workout was saved while the phone was locked.
  func saveWorkout(_ draft: AHWorkoutDraft) async throws -> UUID?

  /// Deletes only what this app saved, with its parts, and counts only the ids asked for.
  func delete(_ type: AHType, ids: [UUID]) async throws -> Int

  func observe(_ type: AHType, changed: @escaping @Sendable () -> Void) -> AHStop
}

typealias AHStop = @Sendable () -> Void

enum AHAsk: Sendable {
  case prompt, asked, unknown
}

/// Buckets of one length, asked for in one query.
struct AHRun: Sendable, Equatable {
  /// The first bucket's first edge. Bucket n starts `n * length` seconds later.
  var anchor: Date
  var length: Int
  var count: Int
  /// What the query covers. A limited window can move `start` past `anchor`, up to `end`, and then
  /// there is nothing to ask. `end` can fall inside the last bucket.
  var start: Date
  var end: Date
}

/// `sum` for a type that adds up, the others for the rest.
struct AHTotals: Sendable, Equatable {
  var sum: Double? = nil
  var average: Double? = nil
  var min: Double? = nil
  var max: Double? = nil
  var latest: Double? = nil
}

struct AHFilter: Sendable, Equatable {
  enum Match: Sendable {
    /// Any part of the row is in the range.
    case overlaps
    /// The row starts in the range.
    case starts
  }

  var match = Match.overlaps
  var start: Date? = nil
  var end: Date? = nil
  /// Only rows that start strictly later, or strictly earlier when the newest come first.
  var beyond: Date? = nil
  /// Only rows with exactly this start.
  var at: Date? = nil
  var includeManual = true

  /// Whether the row belongs to the range. HealthKit may also return rows that only touch it.
  func covers(_ row: AHRow) -> Bool {
    if let end, row.start >= end { return false }
    guard let start else { return true }
    return row.start >= start || (match == .overlaps && row.end > start)
  }
}

struct AHRow: Sendable, Equatable {
  var id: UUID
  var start: Date
  var end: Date
  var value: Double? = nil
  var category: String? = nil
  var name: String? = nil
  var parts: [AHPart] = []
  var zone: String? = nil
  var manual = false
  var source: String? = nil
  var sourceBundleId: String? = nil
  var device: String? = nil
  var syncId: String? = nil
  var metadata: [AHMetadata] = []
  var workout: AHWorkoutFacts? = nil
}

struct AHWorkoutFacts: Sendable, Equatable {
  struct Event: Sendable, Equatable {
    /// HealthKit's number.
    var type: Int
    var start: Date
    var end: Date
  }

  /// HealthKit's number.
  var activityType: Int
  /// Seconds without pauses.
  var duration: Double
  var distance: Double? = nil
  var energy: Double? = nil
  var indoor: Bool? = nil
  var events: [Event] = []
}

struct AHDelta: Sendable, Equatable {
  var rows: [AHRow]
  var deleted: [UUID]
  var anchor: Data
}

struct AHRoutePart: Sendable, Equatable {
  var id: UUID
  var start: Date
}

/// A point with a valid position. A value the sensor marked as not valid is nil.
struct AHPoint: Sendable, Equatable {
  var at: Date
  var latitude: Double
  var longitude: Double
  var altitude: Double? = nil
  var horizontalAccuracy: Double? = nil
  var verticalAccuracy: Double? = nil
  var speed: Double? = nil
  var course: Double? = nil
}

struct AHSeriesSlice: Sendable, Equatable {
  var start: Date
  var samplingHertz: Double? = nil
  var points: [AHSeriesPoint]
}

struct AHSync: Sendable, Equatable {
  var id: String
  var version: Int
}

/// A checked sample to save.
struct AHDraft: Sendable, Equatable {
  struct Part: Sendable, Equatable {
    var type: AHType
    var value: Double
    var unit: AHUnit
  }

  var type: AHType
  var start: Date
  var end: Date
  var value: Double? = nil
  var unit: AHUnit? = nil
  var category: String? = nil
  var name: String? = nil
  var parts: [Part] = []
  var zone: String? = nil
  var manual = false
  var sync: AHSync? = nil
  var metadata: [AHMetadata] = []
}

/// A checked workout to save. Energy is in kilocalories, distance in metres.
struct AHWorkoutDraft: Sendable, Equatable {
  /// HealthKit's number.
  var activityType: Int
  var start: Date
  var end: Date
  var energy: Double? = nil
  var distance: Double? = nil
  /// Set when `distance` is.
  var distanceType: AHType? = nil
  var indoor: Bool? = nil
  var zone: String? = nil
  var manual = false
  var sync: AHSync? = nil
  var metadata: [AHMetadata] = []
}
