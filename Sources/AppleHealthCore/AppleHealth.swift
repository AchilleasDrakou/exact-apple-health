import Foundation

/// Reads and writes Apple Health. Checks every question before HealthKit sees it, and throws only
/// `AHFailure`.
public struct AppleHealth: Sendable {
  let store: any AHStore
  let device: @Sendable () -> TimeZone

  public init() {
    self.init(store: HealthKitStore())
  }

  init(store: any AHStore, device: @escaping @Sendable () -> TimeZone = { .current }) {
    self.store = store
    self.device = device
  }

  // MARK: Permissions

  public func status(read: [String], write: [String]) async throws -> AHStatus {
    try await failing {
      let (reads, writes) = try Self.asked(read, write)
      return try await status(of: reads, writes)
    }
  }

  public func request(read: [String], write: [String]) async throws -> AHStatus {
    try await failing {
      let (reads, writes) = try Self.asked(read, write)
      try requireStore()
      try await store.request(read: reads, write: writes)
      return try await status(of: reads, writes)
    }
  }

  // MARK: Reads

  public func statistics(_ query: AHStatisticsQuery) async throws -> AHStatistics {
    try await failing {
      let type = try Self.statisticsType(query)
      let value = try Self.statistic(query.appleStatistics, of: type)
      if let unit = query.unit, let other = query.appleUnit, unit != other {
        throw AHFailure(.invalid, "unit and apple.unit differ")
      }
      guard let unit = try AHUnit.pick(query.unit ?? query.appleUnit, for: type) else {
        throw AHFailure(.invalid, "\(type.word) has no statistics")
      }
      let window = try AHDays.window(query.range, device: device())
      let span = try window.closed()
      let edges = try AHDays.edges(
        from: span.start, to: span.end, interval: query.interval, zone: window.zone)

      try await admit(type)
      let since = await self.since(of: type)
      let found = try await totals(
        type, unit: unit, edges: edges, since: since, includeManual: query.includeManual ?? true)
      let buckets = zip(zip(edges, edges.dropFirst()), found).map { edge, totals in
        AHBucket(
          start: edge.0.milliseconds, end: edge.1.milliseconds, value: totals.flatMap(value),
          min: totals?.min, max: totals?.max, latest: totals?.latest)
      }
      return AHStatistics(
        type: query.appleQuantityType ?? type.word, unit: unit.rawValue, zone: window.zoneName,
        since: since?.milliseconds, buckets: buckets)
    }
  }

  public func samples(_ query: AHSamplesQuery) async throws -> AHSamplePage {
    try await failing {
      let type = try AHType.find(query.type, for: .samples)
      let unit = try AHUnit.pick(query.unit, for: type)
      let newest = try Self.isNewestFirst(query.order)
      let limit = try AHLimit.samples.pick(query.limit)
      let window = try AHDays.window(query.range, device: device())
      let scope = ["healthSamples", type.word, newest ? "newest" : "oldest"]
      let place = try query.after.map { try AHCursor<AHPlace>.open($0, scope: scope) }
      let filter = AHFilter(
        match: .overlaps, start: window.start, end: window.end,
        includeManual: query.includeManual ?? true)
      let metadata = query.metadata ?? false

      try await admit(type)
      let page: (items: [AHSample], next: AHPlace?) = try await AHPaging.page(
        store, type, unit: unit, filter: filter, newest: newest, limit: limit, after: place,
        shape: { AHSample($0, metadata: metadata) })
      return AHSamplePage(
        type: type.word, unit: unit?.rawValue, start: window.start?.milliseconds,
        end: window.end?.milliseconds, zone: window.zoneName, samples: page.items,
        next: try page.next.map { try AHCursor(scope: scope, place: $0).sealed() },
        since: await since(of: type)?.milliseconds)
    }
  }

  public func sleep(_ query: AHSleepQuery) async throws -> AHSleep {
    try await failing {
      let type = try AHType.find("sleep", for: .samples)
      let gap = query.gapMinutes ?? 60
      guard gap.isFinite else { throw AHFailure(.invalid, "gapMinutes must be a number") }
      if let source = query.sourceBundleId, source.isEmpty {
        throw AHFailure(.invalid, "sourceBundleId is empty")
      }
      let window = try AHDays.window(query.range, device: device())
      let span = try window.closed()
      // 31 local days can be an hour longer than 31 times 24 hours.
      guard span.duration < 32 * 86_400,
        try AHDays.edges(from: span.start, to: span.end, interval: "P1D", zone: window.zone).count <= 32
      else { throw AHFailure(.tooLarge, "at most 31 days") }

      try await admit(type)
      let filter = AHFilter(
        match: .overlaps, start: span.start.addingTimeInterval(-36 * 3600),
        end: span.end.addingTimeInterval(24 * 3600))
      var rows = try await allRows(type, filter: filter, atMost: 20_000)
      if let source = query.sourceBundleId {
        rows.removeAll { $0.sourceBundleId != source }
      }
      let sessions = AHSleepRules.sessions(
        rows, endingIn: span, zone: window.zone, gapMinutes: min(max(gap, 0), 720))
      let answer = AHSleep(
        zone: window.zoneName, sessions: sessions, since: await since(of: type)?.milliseconds)
      guard try AHPaging.fits(answer) else {
        throw AHFailure(.tooLarge, "the answer is too long, use a shorter range")
      }
      return answer
    }
  }

  public func workouts(_ query: AHWorkoutsQuery) async throws -> AHWorkoutPage {
    try await failing {
      let type = try AHType.find("workouts", for: .changes)
      let newest = try Self.isNewestFirst(query.order)
      let limit = try AHLimit.workouts.pick(query.limit)
      let span = try AHDays.window(query.range, device: device()).closed()
      let scope = ["healthWorkouts", type.word, newest ? "newest" : "oldest"]
      let place = try query.after.map { try AHCursor<AHPlace>.open($0, scope: scope) }
      let filter = AHFilter(
        match: .starts, start: span.start, end: span.end,
        includeManual: query.includeManual ?? true)
      let metadata = query.metadata ?? false

      try await admit(type)
      let page: (items: [AHWorkout], next: AHPlace?) = try await AHPaging.page(
        store, type, unit: nil, filter: filter, newest: newest, limit: limit, after: place,
        shape: { AHWorkout($0, metadata: metadata) })
      return AHWorkoutPage(
        workouts: page.items,
        next: try page.next.map { try AHCursor(scope: scope, place: $0).sealed() },
        since: await since(of: type)?.milliseconds)
    }
  }

  public func changes(_ query: AHChangesQuery) async throws -> AHChanges {
    try await failing {
      let type = try AHType.find(query.type, for: .changes)
      let unit = try AHUnit.pick(query.unit, for: type)
      var limit = try AHLimit.changes.pick(query.limit)
      if query.after != nil, query.start != nil {
        throw AHFailure(.invalid, "give after or start, not both")
      }
      let scope = ["healthChanges", type.word]
      let place = try query.after.map { try AHCursor<AHChangesPlace>.open($0, scope: scope) }
      let start = try query.start.map { AHInstant(try AHDays.time($0)) } ?? place?.start
      let filter = AHFilter(
        match: type.kind == .workouts ? .starts : .overlaps, start: start?.date)
      let metadata = query.metadata ?? false

      try await admit(type)
      let since = await self.since(of: type)
      while true {
        let delta = try await store.delta(
          type, unit: unit, filter: filter, anchor: place?.anchor, limit: limit)
        let rows = delta.rows.filter { filter.covers($0) }
        let next = AHChangesPlace(start: start, anchor: delta.anchor)
        let answer = AHChanges(
          type: type.word, unit: unit?.rawValue,
          samples: type.kind == .workouts ? [] : rows.map { AHSample($0, metadata: metadata) },
          workouts: rows.compactMap { AHWorkout($0, metadata: metadata) },
          deleted: delta.deleted.map { $0.uuidString },
          next: try AHCursor(scope: scope, place: next).sealed(),
          more: delta.rows.count + delta.deleted.count >= limit, since: since?.milliseconds)
        if limit == 1 { return answer }
        if try AHPaging.fits(answer) { return answer }
        // Asking again from the same anchor loses nothing.
        limit /= 2
      }
    }
  }

  public func route(id: String, limit: Double?, after: String?) async throws -> AHRoute {
    try await failing {
      let workout = try Self.uuid(id)
      let most = try AHLimit.points.pick(limit)
      let scope = ["healthRoute", workout.uuidString]
      let place = try after.map { try AHCursor<AHRoutePlace>.open($0, scope: scope) }

      try await admit(AHType.find("workouts", for: .changes))
      try await admit(AHType.find("workoutRoutes", for: .askRead))
      let parts = try await store.routeParts(workout: workout).sorted { left, right in
        left.start != right.start
          ? left.start < right.start : left.id.uuidString < right.id.uuidString
      }
      var part = 0
      if let place {
        guard let index = parts.firstIndex(where: { $0.id == place.part }) else {
          throw AHFailure(.cursorStale)
        }
        part = index
      }
      var from = place?.at.date
      var skip = Int(place?.skip ?? 0)
      var found: [(part: Int, point: AHPoint)] = []
      while part < parts.count, found.count <= most {
        let index = part
        let slice = try await store.points(
          part: parts[index].id, from: from, limit: most + 1 - found.count + skip)
        found.append(contentsOf: slice.dropFirst(skip).map { (part: index, point: $0) })
        part += 1
        from = nil
        skip = 0
      }

      let points = found.prefix(most).map { AHRoutePoint($0.point, part: $0.part) }
      let count = try AHPaging.fitting(points)
      var next: String?
      if count > 0, found.count > count {
        let last = found[count - 1]
        let before = found[..<count].lastIndex(where: {
          $0.part != last.part || $0.point.at != last.point.at
        })
        var given = count - 1 - (before ?? -1)
        if let place, place.part == parts[last.part].id, place.at.date == last.point.at {
          given += Int(place.skip)
        }
        let end = AHRoutePlace(
          part: parts[last.part].id, at: AHInstant(last.point.at), skip: UInt32(clamping: given))
        next = try AHCursor(scope: scope, place: end).sealed()
      }
      return AHRoute(id: workout.uuidString, points: Array(points.prefix(count)), next: next)
    }
  }

  public func series(
    type: String, id: String, limit: Double?, after: String?
  ) async throws -> AHSeries {
    try await failing {
      let series = try AHType.find(type, for: .samples)
      guard series.kind == .electrocardiogram || series.kind == .heartbeat else {
        throw AHFailure(.invalid, "type must be electrocardiogram or heartbeat")
      }
      let sample = try Self.uuid(id)
      let most = try AHLimit.points.pick(limit)
      let scope = ["healthSeries", series.word, sample.uuidString]
      let place = try after.map { try AHCursor<AHSeriesPlace>.open($0, scope: scope) }
      let skip = Int(place?.skip ?? 0)

      try await admit(series)
      let slice = try await store.series(series, id: sample, skip: skip, limit: most + 1)
      let points = Array(slice.points.prefix(most))
      let count = try AHPaging.fitting(points)
      var next: String?
      if count > 0, slice.points.count > count {
        let end = AHSeriesPlace(skip: UInt32(clamping: skip + count))
        next = try AHCursor(scope: scope, place: end).sealed()
      }
      return AHSeries(
        id: sample.uuidString, start: slice.start.milliseconds, samplingHertz: slice.samplingHertz,
        points: Array(points.prefix(count)), next: next)
    }
  }

  public func rings(from: String, to: String) async throws -> [AHRings] {
    try await failing {
      let first = try AHDays.civil(from)
      let last = try AHDays.civil(to)
      guard let start = AHDays.noon(first, in: .gmt), let end = AHDays.noon(last, in: .gmt),
        start <= end
      else { throw AHFailure(.invalid, "fromDate must not be after toDate") }
      guard end.timeIntervalSince(start) < 366 * 86_400 else {
        throw AHFailure(.tooLarge, "at most 366 days")
      }
      try await admit(AHType.find("activityRings", for: .askRead))
      return try await store.rings(from: first, to: last).sorted { $0.date < $1.date }
    }
  }

  public func profile() async throws -> AHProfile {
    try await failing {
      try requireStore()
      var facts: [AHType] = []
      for word in ["birthDate", "sex", "bloodType"] {
        let type = try AHType.find(word, for: .askRead)
        let ask = try await store.asks(type)
        if ask != .prompt { facts.append(type) }
      }
      guard !facts.isEmpty else {
        throw AHFailure(.requestHealthAuthorization, "the profile was never asked for")
      }
      return try store.profile(facts)
    }
  }

  /// Yields a type's word each time its data changes, until the stream is let go. Takes our words and
  /// HealthKit's quantity identifiers. Text that names no readable type is ignored.
  public func watch(_ types: Set<String>) -> AsyncStream<String> {
    let source = store
    let named = types.compactMap {
      AHType.find(identifier: $0) ?? (try? AHType.find($0, for: .changes))
    }
    let watched = source.available ? named : []
    return AsyncStream { continuation in
      let stops: [AHStop] = watched.map { type in
        source.observe(type) { continuation.yield(type.word) }
      }
      continuation.onTermination = { _ in
        for stop in stops { stop() }
      }
    }
  }
}

// MARK: Shared checks

extension AppleHealth {
  func failing<Answer: Sendable>(
    _ work: () async throws -> Answer
  ) async throws -> Answer {
    do {
      return try await work()
    } catch {
      throw AHFailure(wrapping: error)
    }
  }

  func requireStore() throws {
    guard store.available else {
      throw AHFailure(.unavailable, "this device has no Health store")
    }
  }

  static func uuid(_ text: String) throws -> UUID {
    guard let id = UUID(uuidString: text) else { throw AHFailure(.invalid, "an id must be a UUID") }
    return id
  }

  private static func asked(
    _ read: [String], _ write: [String]
  ) throws -> (reads: [AHType], writes: [AHType]) {
    guard !read.isEmpty || !write.isEmpty else {
      throw AHFailure(.invalid, "name at least one type")
    }
    return (
      reads: try read.map { try AHType.find($0, for: .askRead) },
      writes: try write.map { try AHType.find($0, for: .askWrite) }
    )
  }

  private static func isNewestFirst(_ order: String?) throws -> Bool {
    switch order ?? "oldest" {
    case "oldest": return false
    case "newest": return true
    default: throw AHFailure(.invalid, "order must be oldest or newest")
    }
  }

  private static func statisticsType(_ query: AHStatisticsQuery) throws -> AHType {
    if let identifier = query.appleQuantityType {
      guard let type = AHType.find(identifier: identifier) else {
        throw AHFailure(.invalid, "unknown apple.quantityType")
      }
      return type
    }
    guard let word = query.type else {
      throw AHFailure(.invalid, "give type or apple.quantityType")
    }
    return try AHType.find(word, for: .statistics)
  }

  /// What a bucket's `value` holds. HealthKit raises an exception for one that does not fit the type.
  private static func statistic(
    _ asked: String?, of type: AHType
  ) throws -> (AHTotals) -> Double? {
    let word = asked ?? (type.sums ? "cumulativeSum" : "discreteAverage")
    switch (word, type.sums) {
    case ("cumulativeSum", true): return { $0.sum }
    case ("discreteAverage", false): return { $0.average }
    case ("discreteMin", false): return { $0.min }
    case ("discreteMax", false): return { $0.max }
    case ("mostRecent", false): return { $0.latest }
    default: throw AHFailure(.invalid, "apple.statistics does not fit \(type.word)")
    }
  }

  private func status(of reads: [AHType], _ writes: [AHType]) async throws -> AHStatus {
    guard store.available else {
      return AHStatus(available: false, state: .unknown, types: [], writes: [], apple: nil)
    }
    var asks: [AHAsk] = []
    for type in reads {
      let ask = try await store.asks(type)
      asks.append(ask)
    }
    let states = writes.map { store.writeState($0) }
    var windows: [String: Date] = [:]
    if !reads.isEmpty { windows = await store.windows(reads) }

    let prompts = asks.contains(.prompt) || states.contains(.prompt)
    let request: AHRequestStatus =
      prompts ? .shouldRequest : asks.contains(.unknown) ? .unknown : .unnecessary
    return AHStatus(
      available: true, state: prompts ? .prompt : .unknown,
      types: zip(reads, asks).map { type, ask in
        AHTypeStatus(
          type: type.word, read: ask == .prompt ? .prompt : .unknown,
          since: windows[type.word]?.milliseconds)
      },
      writes: zip(writes, states).map { type, state in
        AHWriteStatus(type: type.word, write: state)
      },
      apple: AHAppleStatus(requestStatus: request))
  }

  /// Food cannot be asked for itself, so its nutrients stand for it.
  private static func askable(_ type: AHType) -> [AHType] {
    type.kind == .food ? AHType.foodParts : [type]
  }

  /// Refuses a read of a type that was never asked for. HealthKit tells nothing more about a read.
  private func admit(_ type: AHType) async throws {
    try requireStore()
    for part in Self.askable(type) {
      let ask = try await store.asks(part)
      if ask != .prompt { return }
    }
    throw AHFailure(.requestHealthAuthorization, "\(type.word) was never asked for")
  }

  /// The start of a limited window. Before the latest of several, something may be missing.
  private func since(of type: AHType) async -> Date? {
    await store.windows(Self.askable(type)).values.max()
  }

  /// Every row of a range, for the answers that cannot be split into pages.
  private func allRows(
    _ type: AHType, filter: AHFilter, atMost maximum: Int
  ) async throws -> [AHRow] {
    let rows = try await store.rows(
      type, unit: type.unit, filter: filter, newest: false, limit: maximum + 1)
    guard rows.count <= maximum else {
      throw AHFailure(.tooLarge, "more than \(maximum) entries, use a shorter range")
    }
    return rows.filter { filter.covers($0) }
  }

  // MARK: Buckets

  private func totals(
    _ type: AHType, unit: AHUnit, edges: [Date], since: Date?, includeManual: Bool
  ) async throws -> [AHTotals?] {
    guard type.identifier != nil else {
      return try await counted(
        type, unit: unit, edges: edges, since: since, includeManual: includeManual)
    }
    var totals: [AHTotals?] = []
    for run in AHDays.runs(edges, since: since) {
      if run.start < run.end {
        let part = try await store.totals(type, unit: unit, run: run, includeManual: includeManual)
        totals.append(contentsOf: part)
      } else {
        totals.append(contentsOf: [AHTotals?](repeating: nil, count: run.count))
      }
    }
    return totals
  }

  /// HealthKit has no statistics for mindful sessions and stand hours, so these come from the rows.
  private func counted(
    _ type: AHType, unit: AHUnit, edges: [Date], since: Date?, includeManual: Bool
  ) async throws -> [AHTotals?] {
    let buckets = Array(zip(edges, edges.dropFirst()))
    let end = edges[edges.count - 1]
    let start = max(edges[0], since ?? edges[0])
    guard start < end else { return [AHTotals?](repeating: nil, count: buckets.count) }
    let filter = AHFilter(
      match: type.kind == .stand ? .starts : .overlaps, start: start, end: end,
      includeManual: includeManual)
    let rows = try await allRows(type, filter: filter, atMost: 100_000)

    if type.kind == .stand {
      return buckets.map { from, to in
        let hours = rows.filter { $0.start >= from && $0.start < to }
        // Two devices record the same hour twice.
        let stood = Set(hours.filter { $0.category == "stood" }.map { $0.start })
        return hours.isEmpty ? nil : AHTotals(sum: Double(stood.count))
      }
    }
    let sessions = AHDays.union(rows.map { DateInterval(start: $0.start, end: $0.end) })
    return buckets.map { from, to in
      let open = max(from, start)
      guard open < to else { return nil }
      let touching = sessions.filter { $0.start < to && ($0.end > open || $0.start >= open) }
      let milliseconds = touching.reduce(0.0) { sum, session in
        sum + min(session.end, to).milliseconds - max(session.start, open).milliseconds
      }
      return touching.isEmpty ? nil : AHTotals(sum: Self.time(milliseconds, in: unit))
    }
  }

  private static func time(_ milliseconds: Double, in unit: AHUnit) -> Double {
    switch unit {
    case .millisecond: return milliseconds
    case .second: return milliseconds / 1000
    case .hour: return milliseconds / 3_600_000
    default: return milliseconds / 60_000
    }
  }
}
