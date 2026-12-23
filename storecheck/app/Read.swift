import AppleHealthCore
import Foundation

let health = AppleHealth()

/// Small wrappers over the public API of AppleHealthCore, shared by the checks.
let paris = "Europe/Paris"

func day(_ date: String, _ zone: String = paris) -> AHRange { AHRange(date: date, zone: zone) }

func span(_ start: String, _ end: String, _ zone: String = paris) -> AHRange {
  AHRange(start: ms(start), end: ms(end), zone: zone)
}

func span(_ start: Date, _ end: Date) -> AHRange {
  AHRange(start: ms(start), end: ms(end), zone: "UTC")
}

func buckets(
  _ type: String, _ range: AHRange, _ interval: String? = nil, unit: String? = nil,
  includeManual: Bool? = nil
) async throws -> [AHBucket] {
  try await health.statistics(
    AHStatisticsQuery(
      type: type, range: range, interval: interval, unit: unit, includeManual: includeManual)
  ).buckets
}

/// The samples of the first page, of at most 1000.
func samples(
  _ type: String, _ range: AHRange, unit: String? = nil, includeManual: Bool? = nil,
  metadata: Bool? = nil
) async throws -> [AHSample] {
  try await health.samples(
    AHSamplesQuery(
      type: type, range: range, limit: 1000, unit: unit, includeManual: includeManual,
      metadata: metadata)
  ).samples
}

struct Pages {
  var samples: [AHSample] = []
  var seconds: [Double] = []
}

func pages(_ type: String, _ range: AHRange, order: String, limit: Double) async throws -> Pages {
  var pages = Pages()
  var after: String?
  repeat {
    let began = Date()
    let page = try await health.samples(
      AHSamplesQuery(type: type, range: range, order: order, limit: limit, after: after))
    pages.seconds.append(Date().timeIntervalSince(began))
    pages.samples += page.samples
    after = page.next
    if pages.seconds.count > 1000 { throw Missing(what: "paging does not end") }
  } while after != nil
  return pages
}

struct Drained {
  var samples: [AHSample] = []
  var workouts: [AHWorkout] = []
  var deleted: [String] = []
  var next = ""
  var calls = 0
}

/// Calls `healthChanges` until it says there is no more, as an app does.
func drain(
  _ type: String, start: Double? = nil, after: String? = nil, limit: Double? = nil
) async throws -> Drained {
  var drained = Drained()
  var cursor = after
  while true {
    let answer = try await health.changes(
      AHChangesQuery(
        type: type, after: cursor, start: cursor == nil ? start : nil, limit: limit))
    drained.samples += answer.samples
    drained.workouts += answer.workouts
    drained.deleted += answer.deleted
    drained.next = answer.next
    drained.calls += 1
    if !answer.more { return drained }
    if drained.calls > 1000 { throw Missing(what: "changes do not end") }
    cursor = answer.next
  }
}

func hours(_ buckets: [AHBucket]) -> [Double?] {
  buckets.map { ($0.end - $0.start) / 3_600_000 }
}

/// A list where all but a few places are none.
func sparse(_ count: Int, _ values: [Int: Double]) -> [Double?] { (0..<count).map { values[$0] } }
