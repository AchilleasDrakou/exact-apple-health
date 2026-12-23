import Foundation
import HealthKit

/// The only type that talks to `HKHealthStore`.
///
/// HealthKit answers several mistakes with an Objective-C exception, which Swift cannot catch: a
/// unit or a statistics option that does not fit the type, a correlation in a permission request, a
/// request without its usage text, a type asked for without the type it belongs to, a second run of one
/// query. Each is ruled out before HealthKit is called.
struct HealthKitStore: AHStore {
  private let store = HKHealthStore()
  private static let sheet = Sheet()

  var available: Bool { HKHealthStore.isHealthDataAvailable() }

  // MARK: Permissions

  func asks(_ type: AHType) async throws -> AHAsk {
    try Self.requireUsageText("NSHealthShareUsageDescription")
    do {
      let status = try await store.statusForAuthorizationRequest(
        toShare: [], read: Set(type.readRequest))
      switch status {
      case .shouldRequest: return .prompt
      case .unnecessary: return .asked
      default: return .unknown
      }
    } catch {
      throw AHFailure(health: error)
    }
  }

  func writeState(_ type: AHType) -> AHWriteState {
    let states = type.permissions.map { store.authorizationStatus(for: $0) }
    if states.contains(.sharingDenied) { return .denied }
    return states.contains(.notDetermined) ? .prompt : .granted
  }

  func request(read: [AHType], write: [AHType]) async throws {
    let reads = Set(read.flatMap(\.readRequest))
    let writes = Set(write.flatMap(\.permissions).compactMap { $0 as? HKSampleType })
    if !reads.isEmpty { try Self.requireUsageText("NSHealthShareUsageDescription") }
    if !writes.isEmpty { try Self.requireUsageText("NSHealthUpdateUsageDescription") }
    do {
      guard try await needsSheet(reads, writes) else { return }
      try await Self.sheet.waitForTurn()
      do {
        // The request we waited for may have asked for the same types.
        if try await needsSheet(reads, writes) {
          try await store.requestAuthorization(toShare: writes, read: reads)
        }
      } catch {
        await Self.sheet.answered()
        throw error
      }
      await Self.sheet.answered()
    } catch {
      throw AHFailure(health: error)
    }
  }

  private func needsSheet(_ reads: Set<HKObjectType>, _ writes: Set<HKSampleType>) async throws -> Bool {
    try await store.statusForAuthorizationRequest(toShare: writes, read: reads) != .unnecessary
  }

  func windows(_ types: [AHType]) async -> [String: Date] {
    #if compiler(>=6.4)
      if #available(iOS 27.0, macOS 27.0, *), !types.isEmpty {
        let asked = Set(types.flatMap(\.permissions))
        guard let dates = try? await store.earliestAuthorizedSampleDate(for: asked)
        else { return [:] }
        var windows: [String: Date] = [:]
        for type in types {
          windows[type.word] = type.permissions.compactMap { dates[$0] }.max()
        }
        return windows
      }
    #endif
    return [:]
  }

  private static func requireUsageText(_ key: String) throws {
    let text = Bundle.main.object(forInfoDictionaryKey: key) as? String ?? ""
    if text.isEmpty { throw AHFailure(.failed, "the app's Info.plist has no \(key)") }
  }

  // MARK: Reading

  func totals(
    _ type: AHType, unit: AHUnit, run: AHRun, includeManual: Bool
  ) async throws -> [AHTotals?] {
    guard let quantityType = type.quantityType, quantityType.is(compatibleWith: unit.hk) else {
      throw AHFailure(.invalid, "\(type.word) has no statistics in \(unit.rawValue)")
    }
    let none = [AHTotals?](repeating: nil, count: run.count)
    guard run.start < run.end else { return none }
    let filter = AHFilter(start: run.start, end: run.end, includeManual: includeManual)
    let options: HKStatisticsOptions =
      quantityType.aggregationStyle == .cumulative
      ? .cumulativeSum : [.discreteAverage, .discreteMin, .discreteMax, .mostRecent]

    return try await answer { task in
      let query = HKStatisticsCollectionQuery(
        quantityType: quantityType, quantitySamplePredicate: Self.predicate(filter),
        options: options, anchorDate: run.anchor,
        intervalComponents: DateComponents(second: run.length))
      query.initialResultsHandler = { _, collection, error in
        let totals = collection.map { collection in
          (0..<run.count).map { index -> AHTotals? in
            let middle = run.anchor.addingTimeInterval((Double(index) + 0.5) * Double(run.length))
            return collection.statistics(for: middle).flatMap { AHTotals($0, unit: unit) }
          }
        }
        task.finish(totals, empty: none, error: error)
      }
      return query
    }
  }

  func rows(
    _ type: AHType, unit: AHUnit?, filter: AHFilter, newest: Bool, limit: Int?
  ) async throws -> [AHRow] {
    let found = try await find(
      try type.readable(), Self.predicate(filter, newest: newest), newest: newest, limit: limit)
    return found.map { AHRow($0, type: type, unit: unit) }
  }

  func delta(
    _ type: AHType, unit: AHUnit?, filter: AHFilter, anchor: Data?, limit: Int
  ) async throws -> AHDelta {
    let sampleType = try type.readable()
    let from = try anchor.map { try Self.open($0) }
    let empty = AHDelta(
      rows: [], deleted: [], anchor: try Self.seal(from ?? HKQueryAnchor(fromValue: 0)))

    return try await answer { task in
      HKAnchoredObjectQuery(
        type: sampleType, predicate: Self.predicate(filter), anchor: from, limit: limit,
        resultsHandler: { _, samples, deleted, next, error in
          if from != nil, (error as? HKError)?.code == .errorInvalidArgument {
            task.finish(.failure(AHFailure(.cursorStale)))
            return
          }
          let delta = next.flatMap { try? Self.seal($0) }.map { sealed in
            AHDelta(
              rows: (samples ?? []).map { AHRow($0, type: type, unit: unit) },
              deleted: (deleted ?? []).map(\.uuid), anchor: sealed)
          }
          task.finish(delta, empty: empty, error: error)
        })
    }
  }

  func routeParts(workout: UUID) async throws -> [AHRoutePart] {
    let workout: HKWorkout = try await one(HKObjectType.workoutType(), workout)
    let routes = try await find(
      HKSeriesType.workoutRoute(), HKQuery.predicateForObjects(from: workout))
    return routes.map { AHRoutePart(id: $0.uuid, start: $0.startDate) }
  }

  func points(part: UUID, from start: Date?, limit: Int) async throws -> [AHPoint] {
    let route: HKWorkoutRoute = try await one(HKSeriesType.workoutRoute(), part)
    let first = start ?? route.startDate
    // Whether HealthKit includes the ends of the interval is not documented, so ask for more.
    let interval = DateInterval(
      start: first.addingTimeInterval(-1), end: max(first, route.endDate).addingTimeInterval(1))
    let pieces = AHPieces<AHPoint>(limit: limit)
    return try await answer { task in
      HKWorkoutRouteQuery(route: route, dateInterval: interval) { _, locations, done, error in
        let points = (locations ?? []).compactMap { AHPoint($0) }
          .filter { $0.at >= start ?? .distantPast }
        pieces.add(points, done: done, error: error, to: task)
      }
    }
  }

  func series(_ type: AHType, id: UUID, skip: Int, limit: Int) async throws -> AHSeriesSlice {
    switch type.kind {
    case .electrocardiogram:
      let sample: HKElectrocardiogram = try await one(HKObjectType.electrocardiogramType(), id)
      let points = try await voltages(sample, limit: skip + limit)
      return AHSeriesSlice(
        start: sample.startDate, samplingHertz: sample.samplingFrequency?.number(in: .hertz()),
        points: Array(points.dropFirst(skip)))
    case .heartbeat:
      let sample: HKHeartbeatSeriesSample = try await one(HKSeriesType.heartbeat(), id)
      let points = try await beats(sample, limit: skip + limit)
      return AHSeriesSlice(start: sample.startDate, points: Array(points.dropFirst(skip)))
    default:
      throw AHFailure(.invalid, "\(type.word) has no series")
    }
  }

  private func voltages(
    _ sample: HKElectrocardiogram, limit: Int
  ) async throws -> [AHSeriesPoint] {
    let pieces = AHPieces<AHSeriesPoint>(limit: limit)
    return try await answer { task in
      HKElectrocardiogramQuery(sample) { _, result in
        switch result {
        case .measurement(let measurement):
          let point = AHSeriesPoint(
            atSeconds: measurement.timeSinceSampleStart,
            volts: measurement.quantity(for: .appleWatchSimilarToLeadI)?.number(in: .volt()),
            gap: false)
          pieces.add([point], done: false, error: nil, to: task)
        case .done:
          pieces.add([], done: true, error: nil, to: task)
        case .error(let error):
          pieces.add([], done: true, error: error, to: task)
        @unknown default:
          break
        }
      }
    }
  }

  private func beats(
    _ sample: HKHeartbeatSeriesSample, limit: Int
  ) async throws -> [AHSeriesPoint] {
    // HealthKit calls the handler for each beat, so without one it may never answer.
    guard sample.count > 0 else { return [] }
    // The last call may carry no beat, and only the sample's own count can tell.
    let pieces = AHPieces<AHSeriesPoint>(limit: min(limit, sample.count))
    return try await answer { task in
      HKHeartbeatSeriesQuery(heartbeatSeries: sample) { _, seconds, gap, done, error in
        let point = AHSeriesPoint(atSeconds: seconds, volts: nil, gap: gap)
        pieces.add([point], done: done, error: error, to: task)
      }
    }
  }

  func rings(from first: DateComponents, to last: DateComponents) async throws -> [AHRings] {
    let calendar = Calendar(identifier: .gregorian)
    // HealthKit needs the calendar and the era as well.
    func whole(_ day: DateComponents) -> DateComponents {
      DateComponents(calendar: calendar, era: 1, year: day.year, month: day.month, day: day.day)
    }
    let predicate = HKQuery.predicate(
      forActivitySummariesBetweenStart: whole(first), end: whole(last))
    let days: [AHRings] = try await answer { task in
      HKActivitySummaryQuery(predicate: predicate) { _, summaries, error in
        let days = summaries.map { summaries in summaries.map { AHRings($0, in: calendar) } }
        task.finish(days, empty: [], error: error)
      }
    }
    return days.sorted { $0.date < $1.date }
  }

  func profile(_ types: [AHType]) throws -> AHProfile {
    func fact(_ kind: AHType.Kind, _ read: () throws -> String?) throws -> String? {
      guard types.contains(where: { $0.kind == kind }) else { return nil }
      do {
        return try read()
      } catch let error as HKError {
        switch error.code {
        case .errorNoData, .errorAuthorizationNotDetermined, .errorAuthorizationDenied: return nil
        default: throw AHFailure(health: error)
        }
      } catch {
        // A fact that is not set can come back as nil without a HealthKit error.
        return nil
      }
    }
    return AHProfile(
      birthDate: try fact(.birthDate) {
        let day = try store.dateOfBirthComponents()
        return day.year == nil ? nil : AHDays.word(day)
      },
      sex: try fact(.sex) { AHWords.sex.word(try store.biologicalSex().biologicalSex.rawValue) },
      bloodType: try fact(.bloodType) {
        AHWords.bloodType.word(try store.bloodType().bloodType.rawValue)
      })
  }

  // MARK: Writing

  func save(_ drafts: [AHDraft]) async throws -> [UUID] {
    let samples = try drafts.map { try $0.sample() }
    guard !samples.isEmpty else { return [] }
    do {
      try Task.checkCancellation()
      try await store.save(samples)
    } catch {
      throw AHFailure(health: error, writing: true)
    }
    return samples.map(\.uuid)
  }

  func saveWorkout(_ draft: AHWorkoutDraft) async throws -> UUID? {
    let samples = try draft.samples()
    let builder = HKWorkoutBuilder(
      healthStore: store, configuration: try draft.configuration(), device: nil)
    do {
      try Task.checkCancellation()
      try await builder.beginCollection(at: draft.start)
    } catch {
      throw AHFailure(health: error, writing: true)
    }
    do {
      if !samples.isEmpty { try await builder.addSamples(samples) }
      let metadata = draft.healthMetadata()
      if !metadata.isEmpty { try await builder.addMetadata(metadata) }
      try await builder.endCollection(at: draft.end)
      return try await builder.finishWorkout()?.uuid
    } catch {
      builder.discardWorkout()
      // Discarding a workout leaves the samples that were added to it.
      if !samples.isEmpty {
        do {
          try await store.delete(samples)
        } catch {
          throw AHFailure(
            .failed, "the workout was not saved, but its energy and distance may still be in Health")
        }
      }
      throw AHFailure(health: error, writing: true)
    }
  }

  func delete(_ type: AHType, ids: [UUID]) async throws -> Int {
    let source = HKSource.default()
    let mine = HKQuery.predicateForObjects(from: source)
    let named = HKQuery.predicateForObjects(with: Set(ids))
    let found = try await find(
      try type.readable(), NSCompoundPredicate(andPredicateWithSubpredicates: [named, mine]))
    guard !found.isEmpty else { return 0 }

    var objects = found
    for case let correlation as HKCorrelation in found {
      objects += correlation.objects.filter {
        $0.sourceRevision.source.bundleIdentifier == source.bundleIdentifier
      }
    }
    let workouts = found.compactMap { $0 as? HKWorkout }
    if !workouts.isEmpty {
      let inside = NSCompoundPredicate(
        orPredicateWithSubpredicates: workouts.map { HKQuery.predicateForObjects(from: $0) })
      // A type this app never asked for holds nothing of ours, and reading it would fail.
      for part in AHWorkoutDraft.partTypes
      where store.authorizationStatus(for: part) != .notDetermined {
        objects += try await find(
          part, NSCompoundPredicate(andPredicateWithSubpredicates: [inside, mine]))
      }
    }
    do {
      try Task.checkCancellation()
      try await store.delete(objects)
    } catch {
      throw AHFailure(health: error, writing: true)
    }
    return found.count
  }

  // MARK: Watching

  func observe(_ type: AHType, changed: @escaping @Sendable () -> Void) -> AHStop {
    let queries = type.permissions.compactMap { $0 as? HKSampleType }.map { sampleType in
      HKObserverQuery(sampleType: sampleType, predicate: nil) { _, completion, error in
        if error == nil { changed() }
        completion()
      }
    }
    for query in queries { store.execute(query) }
    return { [store] in
      for query in queries { store.stop(query) }
    }
  }
}

/// Shows one permission sheet at a time. HealthKit never answers a request made while another sheet is
/// open, or still closing, and it answers the first one before its sheet has closed.
private actor Sheet {
  private var isOpen = false
  private var closed = ContinuousClock.now

  func waitForTurn() async throws {
    while isOpen || .now < closed { try await Task.sleep(for: .milliseconds(100)) }
    isOpen = true
  }

  func answered() {
    isOpen = false
    closed = .now + .seconds(1)
  }
}

// MARK: - Queries

extension HealthKitStore {
  private func answer<Value: Sendable>(
    _ make: (AHQueryTask<Value>) -> HKQuery
  ) async throws -> Value {
    let task = AHQueryTask<Value>(store)
    let query = make(task)
    return try await withTaskCancellationHandler {
      try await withCheckedThrowingContinuation { task.start(query, resuming: $0) }
    } onCancel: {
      task.finish(.failure(CancellationError()))
    }
  }

  private func find(
    _ type: HKSampleType, _ predicate: NSPredicate?, newest: Bool = false, limit: Int? = nil
  ) async throws -> [HKSample] {
    try await answer { task in
      HKSampleQuery(
        sampleType: type, predicate: predicate, limit: limit ?? HKObjectQueryNoLimit,
        sortDescriptors: [
          NSSortDescriptor(key: HKSampleSortIdentifierStartDate, ascending: !newest)
        ]
      ) { _, samples, error in
        task.finish(samples, empty: [], error: error)
      }
    }
  }

  private func one<Sample: HKSample>(_ type: HKSampleType, _ id: UUID) async throws -> Sample {
    let found = try await find(type, HKQuery.predicateForObject(with: id), limit: 1)
    guard let sample = found.first as? Sample else {
      throw AHFailure(.notFound, "nothing with this id is visible")
    }
    return sample
  }

  private static func predicate(_ filter: AHFilter, newest: Bool = false) -> NSPredicate? {
    let key = HKPredicateKeyPathStartDate
    var all: [NSPredicate] = []
    if filter.start != nil || filter.end != nil {
      all.append(
        HKQuery.predicateForSamples(
          withStart: filter.start, end: filter.end,
          options: filter.match == .starts ? .strictStartDate : []))
    }
    if let beyond = filter.beyond {
      all.append(NSPredicate(format: newest ? "%K < %@" : "%K > %@", key, beyond as NSDate))
    }
    if let at = filter.at {
      all.append(NSPredicate(format: "%K >= %@", key, at as NSDate))
      all.append(NSPredicate(format: "%K <= %@", key, at as NSDate))
    }
    if !filter.includeManual {
      all.append(
        HKQuery.predicateForObjects(
          withMetadataKey: HKMetadataKeyWasUserEntered, operatorType: .notEqualTo, value: true))
    }
    return all.isEmpty ? nil : NSCompoundPredicate(andPredicateWithSubpredicates: all)
  }

  private static func seal(_ anchor: HKQueryAnchor) throws -> Data {
    do {
      return try NSKeyedArchiver.archivedData(withRootObject: anchor, requiringSecureCoding: true)
    } catch {
      throw AHFailure(wrapping: error)
    }
  }

  private static func open(_ data: Data) throws -> HKQueryAnchor {
    guard
      let anchor = try? NSKeyedUnarchiver.unarchivedObject(ofClass: HKQueryAnchor.self, from: data)
    else { throw AHFailure(.cursorStale) }
    return anchor
  }
}

/// One HealthKit query as one async answer. It is resumed once, and the query is stopped when it is
/// answered or its task is cancelled. HealthKit calls no handler after a stop, so cancelling has to
/// resume it as well.
private final class AHQueryTask<Value: Sendable>: @unchecked Sendable {
  private let store: HKHealthStore
  private let lock = NSLock()
  private var result: Result<Value, any Error>?
  private var continuation: CheckedContinuation<Value, any Error>?
  private var running: HKQuery?

  init(_ store: HKHealthStore) {
    self.store = store
  }

  func start(_ query: HKQuery, resuming continuation: CheckedContinuation<Value, any Error>) {
    let early = lock.withLock { () -> Result<Value, any Error>? in
      if result == nil { self.continuation = continuation }
      return result
    }
    if let early {
      continuation.resume(with: early)
      return
    }
    store.execute(query)
    // An answer that came before this point had no query to stop.
    let ended = lock.withLock { () -> Bool in
      if result == nil { running = query }
      return result != nil
    }
    if ended { store.stop(query) }
  }

  func finish(_ answer: Result<Value, any Error>) {
    let (waiting, query) = lock.withLock {
      () -> (CheckedContinuation<Value, any Error>?, HKQuery?) in
      guard result == nil else { return (nil, nil) }
      result = answer
      let ended = (continuation, running)
      continuation = nil
      running = nil
      return ended
    }
    if let query { store.stop(query) }
    waiting?.resume(with: answer)
  }

  /// Finishes with what a handler was given. No data is an empty answer, not a failure.
  func finish(_ value: Value?, empty: Value, error: (any Error)?) {
    if let error {
      let none = (error as? HKError)?.code == .errorNoData
      finish(none ? .success(empty) : .failure(AHFailure(health: error)))
    } else if let value {
      finish(.success(value))
    } else {
      finish(.failure(AHFailure(.failed, "HealthKit gave no answer")))
    }
  }
}

/// Collects what a query hands over piece by piece, and finishes its task at `limit` or at the end.
private final class AHPieces<Piece: Sendable>: @unchecked Sendable {
  private let limit: Int
  private let lock = NSLock()
  private var pieces: [Piece] = []

  init(limit: Int) {
    self.limit = limit
  }

  func add(_ more: [Piece], done: Bool, error: (any Error)?, to task: AHQueryTask<[Piece]>) {
    if let error {
      task.finish(nil, empty: [], error: error)
      return
    }
    let all = lock.withLock { () -> [Piece]? in
      pieces += more
      return done || pieces.count >= limit ? Array(pieces.prefix(limit)) : nil
    }
    if let all { task.finish(.success(all)) }
  }
}

// MARK: - Errors

extension AHFailure {
  /// A refused read is `.failed`: `.denied` would claim to know what HealthKit does not tell.
  init(health error: any Error, writing: Bool = false) {
    guard let code = (error as? HKError)?.code else {
      self.init(wrapping: error)
      return
    }
    let word: Word
    switch code {
    case .errorHealthDataUnavailable: word = .unavailable
    case .errorHealthDataRestricted: word = .restricted
    case .errorAuthorizationNotDetermined: word = .requestHealthAuthorization
    case .errorAuthorizationDenied, .errorRequiredAuthorizationDenied:
      word = writing ? .denied : .failed
    case .errorDatabaseInaccessible: word = .locked
    case .errorUserCanceled: word = .cancelled
    case .errorInvalidArgument: word = .invalid
    case .errorDataSizeExceeded: word = .tooLarge
    default: word = .failed
    }
    self.init(word, error.localizedDescription)
  }
}
