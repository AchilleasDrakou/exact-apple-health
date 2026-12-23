import Foundation

@testable import AppleHealthCore

/// An in-memory store. It answers filters, order and limits the way HealthKit does, including the
/// freedom to return rows that only touch a range, and it records every call.
final class FakeStore: AHStore, @unchecked Sendable {
  struct RowsCall: Sendable {
    let type: String
    let filter: AHFilter
    let newest: Bool
    let limit: Int?
    let returned: Int
  }

  struct TotalsCall: Sendable {
    let type: String
    let unit: AHUnit
    let run: AHRun
    let includeManual: Bool
  }

  struct DeltaCall: Sendable {
    let type: String
    let filter: AHFilter
    let anchor: Data?
    let limit: Int
  }

  enum Change: Sendable {
    case added(AHRow)
    case deleted(UUID)
  }

  struct State {
    var available = true
    var defaultAsk = AHAsk.asked
    var asks: [String: AHAsk] = [:]
    var writeStates: [String: AHWriteState] = [:]
    var windows: [String: Date] = [:]
    var rows: [String: [AHRow]] = [:]
    var changes: [String: [Change]] = [:]
    var refusesAnchor = false
    var routes: [UUID: [AHRoutePart]] = [:]
    var points: [UUID: [AHPoint]] = [:]
    var series: [UUID: AHSeriesSlice] = [:]
    var rings: [AHRings] = []
    var birthDate: String? = "1990-05-17"
    var sex: String? = "female"
    var bloodType: String? = "A+"
    var savedWorkoutId: UUID? = uuid(7_000)
    /// Thrown by every call that can throw.
    var error: (any Error)?
    /// This call waits until it is cancelled.
    var hangsOn: String?

    var log: [String] = []
    var rowsCalls: [RowsCall] = []
    var totalsCalls: [TotalsCall] = []
    var deltaCalls: [DeltaCall] = []
    var asked: [String] = []
    var requests: [(read: [String], write: [String])] = []
    var profileReads: [[String]] = []
    var saves: [[AHDraft]] = []
    var workouts: [AHWorkoutDraft] = []
    var deletes: [(type: String, ids: [UUID])] = []
    var observers: [(type: String, changed: @Sendable () -> Void)] = []
    var stopped = 0
  }

  private let lock = NSLock()
  private var state = State()

  @discardableResult
  func with<T>(_ body: (inout State) -> T) -> T {
    lock.lock()
    defer { lock.unlock() }
    return body(&state)
  }

  var log: [String] { with { $0.log } }
  var rowsCalls: [RowsCall] { with { $0.rowsCalls } }
  var totalsCalls: [TotalsCall] { with { $0.totalsCalls } }
  var deltaCalls: [DeltaCall] { with { $0.deltaCalls } }

  func forget() {
    with {
      $0.log = []
      $0.rowsCalls = []
      $0.totalsCalls = []
      $0.deltaCalls = []
    }
  }

  /// Keeps each type sorted by start. Rows that share a start stay in the order they were added.
  func add(_ type: String, _ new: [AHRow]) {
    with { state in
      let all = (state.rows[type] ?? []) + new
      state.rows[type] = all.enumerated()
        .sorted { ($0.element.start, $0.offset) < ($1.element.start, $1.offset) }
        .map(\.element)
    }
  }

  func remove(_ type: String, _ id: UUID) {
    with { $0.rows[type]?.removeAll { $0.id == id } }
  }

  func change(_ type: String, _ new: [Change]) {
    with { $0.changes[type, default: []] += new }
  }

  private func enter(_ name: String) async throws {
    let (error, hangs) = with { state -> ((any Error)?, Bool) in
      state.log.append(name)
      return (state.error, state.hangsOn == name)
    }
    if hangs { try await Task.sleep(nanoseconds: 30_000_000_000) }
    if let error { throw error }
  }

  var available: Bool { with { $0.available } }

  func asks(_ type: AHType) async throws -> AHAsk {
    try await enter("asks")
    return with { state in
      state.asked.append(type.word)
      return state.asks[type.word] ?? state.defaultAsk
    }
  }

  func writeState(_ type: AHType) -> AHWriteState {
    with { state in
      state.log.append("writeState")
      return state.writeStates[type.word] ?? .granted
    }
  }

  func request(read: [AHType], write: [AHType]) async throws {
    try await enter("request")
    with { $0.requests.append((read.map(\.word), write.map(\.word))) }
  }

  func windows(_ types: [AHType]) async -> [String: Date] {
    with { state in
      state.log.append("windows")
      let words = Set(types.map(\.word))
      return state.windows.filter { words.contains($0.key) }
    }
  }

  func totals(
    _ type: AHType, unit: AHUnit, run: AHRun, includeManual: Bool
  ) async throws -> [AHTotals?] {
    try await enter("totals")
    let rows = with { state -> [AHRow] in
      state.totalsCalls.append(
        TotalsCall(type: type.word, unit: unit, run: run, includeManual: includeManual))
      return state.rows[type.word] ?? []
    }
    return (0..<run.count).map { index -> AHTotals? in
      let edge = run.anchor.addingTimeInterval(Double(index * run.length))
      let from = max(edge, run.start)
      let to = min(edge.addingTimeInterval(Double(run.length)), run.end)
      let values = rows
        .filter { $0.start >= from && $0.start < to && (includeManual || !$0.manual) }
        .compactMap(\.value)
      guard let low = values.min(), let high = values.max() else { return nil }
      let sum = values.reduce(0, +)
      if type.sums { return AHTotals(sum: sum) }
      return AHTotals(
        average: sum / Double(values.count), min: low, max: high, latest: values.last)
    }
  }

  private static func matches(_ row: AHRow, _ filter: AHFilter, newest: Bool) -> Bool {
    if !filter.includeManual && row.manual { return false }
    if let at = filter.at, row.start != at { return false }
    if let beyond = filter.beyond {
      if newest ? row.start >= beyond : row.start <= beyond { return false }
    }
    if let end = filter.end, row.start > end { return false }
    guard let start = filter.start else { return true }
    switch filter.match {
    case .starts: return row.start >= start
    case .overlaps: return row.end >= start
    }
  }

  func rows(
    _ type: AHType, unit: AHUnit?, filter: AHFilter, newest: Bool, limit: Int?
  ) async throws -> [AHRow] {
    try await enter("rows")
    return with { state in
      var found = (state.rows[type.word] ?? []).filter {
        Self.matches($0, filter, newest: newest)
      }
      if newest { found.reverse() }
      if let limit, found.count > limit { found.removeSubrange(limit...) }
      state.rowsCalls.append(
        RowsCall(
          type: type.word, filter: filter, newest: newest, limit: limit, returned: found.count))
      return found
    }
  }

  func delta(
    _ type: AHType, unit: AHUnit?, filter: AHFilter, anchor: Data?, limit: Int
  ) async throws -> AHDelta {
    try await enter("delta")
    let (changes, refuses) = with { state -> ([Change], Bool) in
      state.deltaCalls.append(
        DeltaCall(type: type.word, filter: filter, anchor: anchor, limit: limit))
      return (state.changes[type.word] ?? [], state.refusesAnchor)
    }
    var index = 0
    if let anchor {
      guard !refuses, let place = Int(String(decoding: anchor, as: UTF8.self)) else {
        throw AHFailure(.cursorStale)
      }
      index = place
    }
    var rows: [AHRow] = []
    var deleted: [UUID] = []
    while index < changes.count, rows.count + deleted.count < limit {
      switch changes[index] {
      case .added(let row):
        if Self.matches(row, filter, newest: false) { rows.append(row) }
      case .deleted(let id):
        deleted.append(id)
      }
      index += 1
    }
    return AHDelta(rows: rows, deleted: deleted, anchor: Data(String(index).utf8))
  }

  func routeParts(workout: UUID) async throws -> [AHRoutePart] {
    try await enter("routeParts")
    guard let parts = with({ $0.routes[workout] }) else { throw AHFailure(.notFound) }
    return parts
  }

  func points(part: UUID, from start: Date?, limit: Int) async throws -> [AHPoint] {
    try await enter("points")
    guard let points = with({ $0.points[part] }) else { throw AHFailure(.notFound) }
    let later = points.filter { point in start.map { point.at >= $0 } ?? true }
    return Array(later.prefix(limit))
  }

  func series(_ type: AHType, id: UUID, skip: Int, limit: Int) async throws -> AHSeriesSlice {
    try await enter("series")
    guard var slice = with({ $0.series[id] }) else { throw AHFailure(.notFound) }
    slice.points = Array(slice.points.dropFirst(skip).prefix(limit))
    return slice
  }

  func rings(from first: DateComponents, to last: DateComponents) async throws -> [AHRings] {
    try await enter("rings")
    func word(_ day: DateComponents) -> String {
      String(format: "%04d-%02d-%02d", day.year ?? 0, day.month ?? 0, day.day ?? 0)
    }
    let range = word(first)...word(last)
    return with { $0.rings.filter { range.contains($0.date) } }
  }

  func profile(_ types: [AHType]) throws -> AHProfile {
    try with { state -> Result<AHProfile, any Error> in
      state.log.append("profile")
      if let error = state.error { return .failure(error) }
      let words = types.map(\.word)
      state.profileReads.append(words)
      return .success(
        AHProfile(
          birthDate: words.contains("birthDate") ? state.birthDate : nil,
          sex: words.contains("sex") ? state.sex : nil,
          bloodType: words.contains("bloodType") ? state.bloodType : nil))
    }.get()
  }

  func save(_ drafts: [AHDraft]) async throws -> [UUID] {
    try await enter("save")
    with { $0.saves.append(drafts) }
    return drafts.indices.map { uuid(9_000 + $0) }
  }

  func saveWorkout(_ draft: AHWorkoutDraft) async throws -> UUID? {
    try await enter("saveWorkout")
    return with { state in
      state.workouts.append(draft)
      return state.savedWorkoutId
    }
  }

  func delete(_ type: AHType, ids: [UUID]) async throws -> Int {
    try await enter("delete")
    return with { state in
      state.deletes.append((type.word, ids))
      let wanted = Set(ids)
      let before = state.rows[type.word]?.count ?? 0
      state.rows[type.word]?.removeAll { wanted.contains($0.id) }
      return before - (state.rows[type.word]?.count ?? 0)
    }
  }

  func observe(_ type: AHType, changed: @escaping @Sendable () -> Void) -> AHStop {
    with { state in
      state.log.append("observe")
      state.observers.append((type.word, changed))
    }
    return { [self] in with { $0.stopped += 1 } }
  }
}
