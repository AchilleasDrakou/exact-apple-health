import Foundation

/// The limits the API declares. A limit outside its range is moved to the nearest one allowed.
struct AHLimit: Sendable, Equatable {
  let standard: Int
  let maximum: Int

  static let samples = AHLimit(standard: 100, maximum: 1000)
  static let workouts = AHLimit(standard: 50, maximum: 500)
  static let changes = AHLimit(standard: 100, maximum: 500)
  static let points = AHLimit(standard: 1000, maximum: 2000)

  func pick(_ asked: Double?) throws -> Int {
    guard let asked else { return standard }
    guard asked.isFinite else { throw AHFailure(.invalid, "limit must be a number") }
    return Int(min(max(asked.rounded(.down), 1), Double(maximum)))
  }
}

enum AHPaging {
  /// Exact 2 refuses a reply over 1 MiB, so a page stops well before it.
  static let maximumBytes = 512 * 1024
  static let maximumTies = 10_000

  /// One page in the order (start, id). HealthKit is asked for at most `limit + 1` rows, plus the rows
  /// that share one start time.
  static func page<Item: Encodable & Sendable>(
    _ store: any AHStore, _ type: AHType, unit: AHUnit?, filter: AHFilter, newest: Bool,
    limit: Int, after place: AHPlace?, shape: @Sendable (AHRow) -> Item?
  ) async throws -> (items: [Item], next: AHPlace?) {
    var rows: [AHRow] = []
    var rest = filter
    if let place {
      rest.beyond = place.at.date
      rows = try await tied(store, type, unit: unit, filter: filter, at: place.at.date)
        .filter { newest ? $0.id.uuidString < place.id.uuidString : $0.id.uuidString > place.id.uuidString }
    }
    let need = limit + 1 - rows.count
    if need > 0 {
      var more = try await store.rows(type, unit: unit, filter: rest, newest: newest, limit: need)
      // The limit may have cut through rows that share the last start.
      if more.count == need, let last = more.last?.start {
        more.removeAll { $0.start == last }
        more += try await tied(store, type, unit: unit, filter: filter, at: last)
      }
      rows += more
    }
    rows.sort { left, right in
      let (first, second) = newest ? (right, left) : (left, right)
      if first.start != second.start { return first.start < second.start }
      return first.id.uuidString < second.id.uuidString
    }

    let items = rows.prefix(limit).map(shape)
    let count = try fitting(items)
    var next: AHPlace?
    if count > 0, rows.count > count {
      next = AHPlace(at: AHInstant(rows[count - 1].start), id: rows[count - 1].id)
    }
    var shown: [Item] = []
    for (row, item) in zip(rows, items).prefix(count) where filter.covers(row) {
      if let item { shown.append(item) }
    }
    return (shown, next)
  }

  /// How many of the first items fit in one answer, at least one when there are any.
  static func fitting<Item: Encodable>(_ items: [Item]) throws -> Int {
    let encoder = JSONEncoder()
    var used = 0
    for (index, item) in items.enumerated() {
      used += try encoder.encode(item).count + 1
      if used > maximumBytes, index > 0 { return index }
    }
    return items.count
  }

  /// For an answer that is not a list of items to cut short.
  static func fits(_ answer: some Encodable) throws -> Bool {
    try JSONEncoder().encode(answer).count <= maximumBytes
  }

  private static func tied(
    _ store: any AHStore, _ type: AHType, unit: AHUnit?, filter: AHFilter, at start: Date
  ) async throws -> [AHRow] {
    var same = filter
    same.at = start
    let rows = try await store.rows(
      type, unit: unit, filter: same, newest: false, limit: maximumTies + 1)
    guard rows.count <= maximumTies else {
      throw AHFailure(.tooLarge, "more than \(maximumTies) entries start at the same moment")
    }
    return rows
  }
}
