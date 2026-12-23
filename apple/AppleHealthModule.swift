import ExactPackage
import Foundation

#if canImport(AppleHealthCore)
  import AppleHealthCore
#endif

/// Answers the names in exact.json from `AppleHealth`.
///
/// The host makes every call on the main thread, and all state here is only touched there.
public final class AppleHealthModule: ExactPackage, @unchecked Sendable {
  private struct Call: Sendable {
    /// The types whose changes make a live answer out of date.
    var watches: [String] = []
    let run: @Sendable (AppleHealth) async throws -> [String: Any]
  }

  private struct Reply: @unchecked Sendable {
    let send: ([String: Any]) -> Void
  }

  private struct Watcher {
    var names: Set<String>
    let task: Task<Void, Never>
  }

  private static let live: Set<String> = [
    "healthStatus", "healthStatistics", "healthSamples", "healthSleep", "healthWorkouts",
    "healthChanges", "healthActivityRings", "healthProfile",
  ]
  private static let sends: Set<String> = [
    "requestHealthAuthorization", "saveHealthSamples", "saveHealthWorkout", "deleteHealthSamples",
  ]

  private let context: ExactPackageContext
  private lazy var health = AppleHealth()
  private var tasks: [Int: Task<Void, Never>] = [:]
  /// The live names that were read and not released since.
  private var readers: Set<String> = []
  private var watchers: [String: Watcher] = [:]
  private var pending: Set<String> = []
  private var shown = true

  public init(context: ExactPackageContext) {
    self.context = context
  }

  public func later(
    _ name: String, _ args: [String: Any], preferred: Any?,
    reply: @escaping ([String: Any]) -> Void
  ) {
    if context.agent {
      return reply(
        name == "healthStatus" ? Self.noStore : Self.refusal(AHFailure(.unavailable), of: name))
    }
    let call: Call
    do {
      call = try Self.prepare(name, Arguments(values: args))
    } catch {
      return reply(Self.refusal(AHFailure(wrapping: error), of: name))
    }
    if Self.live.contains(name) { readers.insert(name) }

    let request = context.request
    let health = self.health
    let answer = Reply(send: reply)
    let task = Task.detached {
      do {
        answer.send(try await call.run(health))
        await MainActor.run { self.answered(name, watches: call.watches) }
      } catch {
        answer.send(Self.refusal(AHFailure(wrapping: error), of: name))
      }
      if let request {
        await MainActor.run { self.tasks[request] = nil }
      }
    }
    if let request { tasks[request] = task }
  }

  public func cancel(_ request: Int) {
    tasks.removeValue(forKey: request)?.cancel()
  }

  public func release(_ name: String) {
    readers.remove(name)
    for (type, watcher) in watchers {
      let names = watcher.names.subtracting([name])
      if names.isEmpty {
        watcher.task.cancel()
        watchers[type] = nil
      } else {
        watchers[type]?.names = names
      }
    }
  }

  public func foreground(_ shown: Bool) {
    if shown, !self.shown { announce(readers) }
    self.shown = shown
  }

  public func destroy(_ done: @escaping () -> Void) {
    for task in tasks.values { task.cancel() }
    for watcher in watchers.values { watcher.task.cancel() }
    tasks = [:]
    watchers = [:]
    readers = []
    done()
  }

  private func answered(_ name: String, watches: [String]) {
    // A read that was refused because nobody had asked can succeed now.
    if name == "requestHealthAuthorization" { announce(readers) }
    guard readers.contains(name) else { return }
    for type in watches { watch(type, for: name) }
  }

  private func watch(_ type: String, for name: String) {
    if watchers[type] != nil {
      watchers[type]?.names.insert(name)
      return
    }
    let changes = health.watch([type])
    let task = Task { @MainActor [weak self] in
      for await _ in changes { self?.changed(type) }
    }
    watchers[type] = Watcher(names: [name], task: task)
  }

  private func changed(_ type: String) {
    guard let names = watchers[type]?.names else { return }
    // Nothing can watch a day's rings, so any change may have moved them.
    announce(names.union(["healthActivityRings"]))
  }

  /// Has the readers of `names` ask again, at most four times a second.
  private func announce(_ names: Set<String>) {
    let waiting = !pending.isEmpty
    pending.formUnion(names.intersection(readers))
    guard !waiting, !pending.isEmpty else { return }
    DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) { [weak self] in
      self?.announcePending()
    }
  }

  private func announcePending() {
    let names = pending.intersection(readers)
    pending = []
    for name in names { context.changed("exact-apple-health.\(name)") }
  }

  /// `healthStatus` under Exact's agent, which has no store to ask.
  private static var noStore: [String: Any] {
    let none: [Any] = []
    return [
      "available": false, "state": "unknown", "types": none, "writes": none, "apple": NSNull(),
    ]
  }

  /// The three keys are the whole reply: one more and Exact takes it for an answer.
  private static func refusal(_ failure: AHFailure, of name: String) -> [String: Any] {
    let error: String
    switch failure.word {
    case .unavailable: error = "NotSupportedError"
    case .requestHealthAuthorization, .denied, .restricted: error = "NotAllowedError"
    case .locked: error = "NotReadableError"
    case .invalid: error = "TypeError"
    case .tooLarge: error = "RangeError"
    case .notFound: error = "NotFoundError"
    case .cursorStale: error = "InvalidStateError"
    case .cancelled: error = "AbortError"
    case .failed: error = sends.contains(name) ? "OperationError" : "NotReadableError"
    }
    let word = failure.word.rawValue
    let bare =
      failure.detail.isEmpty || failure.word == .requestHealthAuthorization
      || failure.word == .cursorStale
    return [
      "error": error,
      "message": bare ? word : "\(word): \(failure.detail)",
      "apple": ["status": word],
    ]
  }
}

extension AppleHealthModule {
  /// Reads everything it needs from `args` now, since they cannot leave the main thread.
  private static func prepare(_ name: String, _ args: Arguments) throws -> Call {
    switch name {
    case "healthStatus":
      let read = args.texts("read")
      let write = args.texts("write")
      return Call { try await $0.status(read: read, write: write).fields }

    case "requestHealthAuthorization":
      let read = args.texts("read")
      let write = args.texts("write")
      return Call { try await $0.request(read: read, write: write).fields }

    case "healthStatistics":
      let apple = Arguments(values: args.values["apple"] as? [String: Any] ?? [:])
      let query = AHStatisticsQuery(
        type: args.text("type"), range: args.range, interval: args.text("interval"),
        unit: args.text("unit"), includeManual: args.flag("includeManual"),
        appleQuantityType: apple.text("quantityType"), appleUnit: apple.text("unit"),
        appleStatistics: apple.text("statistics"))
      let type = query.appleQuantityType ?? query.type ?? ""
      return Call(watches: [type]) { try await $0.statistics(query).fields }

    case "healthSamples":
      let query = AHSamplesQuery(
        type: args.text("type") ?? "", range: args.range, order: args.text("order"),
        limit: args.number("limit"), after: args.text("after"), unit: args.text("unit"),
        includeManual: args.flag("includeManual"), metadata: args.flag("metadata"))
      return Call(watches: [query.type]) { try await $0.samples(query).fields }

    case "healthSleep":
      let query = AHSleepQuery(
        range: args.range, gapMinutes: args.number("gapMinutes"),
        sourceBundleId: args.text("sourceBundleId"))
      return Call(watches: ["sleep"]) { try await $0.sleep(query).fields }

    case "healthWorkouts":
      let query = AHWorkoutsQuery(
        range: args.range, order: args.text("order"), limit: args.number("limit"),
        after: args.text("after"), includeManual: args.flag("includeManual"),
        metadata: args.flag("metadata"))
      return Call(watches: ["workouts"]) { try await $0.workouts(query).fields }

    case "healthChanges":
      let query = AHChangesQuery(
        type: args.text("type") ?? "", after: args.text("after"), start: args.number("start"),
        limit: args.number("limit"), unit: args.text("unit"), metadata: args.flag("metadata"))
      return Call(watches: [query.type]) { try await $0.changes(query).fields }

    case "healthRoute":
      let id = args.text("id") ?? ""
      let limit = args.number("limit")
      let after = args.text("after")
      return Call { try await $0.route(id: id, limit: limit, after: after).fields }

    case "healthSeries":
      let type = args.text("type") ?? ""
      let id = args.text("id") ?? ""
      let limit = args.number("limit")
      let after = args.text("after")
      return Call { try await $0.series(type: type, id: id, limit: limit, after: after).fields }

    case "healthActivityRings":
      let from = args.text("fromDate") ?? ""
      let to = args.text("toDate") ?? ""
      return Call { ["days": try await $0.rings(from: from, to: to).map { $0.fields }] }

    case "healthProfile":
      return Call { try await $0.profile().fields }

    case "saveHealthSamples":
      let samples: [AHSampleInit] = try decoded(args.values["samples"])
      return Call { ["ids": try await $0.save(samples)] }

    case "saveHealthWorkout":
      let workout: AHWorkoutInit = try decoded(args.values)
      return Call { ["id": orNull(try await $0.saveWorkout(workout))] }

    case "deleteHealthSamples":
      let type = args.text("type") ?? ""
      let ids = args.texts("ids")
      return Call { ["count": try await $0.delete(type: type, ids: ids)] }

    default:
      throw AHFailure(.unavailable, "no such name")
    }
  }

  private static func decoded<Value: Decodable>(_ value: Any?) throws -> Value {
    guard let value, JSONSerialization.isValidJSONObject(value),
      let data = try? JSONSerialization.data(withJSONObject: value),
      let result = try? JSONDecoder().decode(Value.self, from: data)
    else { throw AHFailure(.invalid, "a value to save is missing or has the wrong type") }
    return result
  }
}

/// A missing option and one of the wrong type both read as nil.
private struct Arguments {
  let values: [String: Any]

  func text(_ key: String) -> String? { values[key] as? String }
  func number(_ key: String) -> Double? { values[key] as? Double }
  func flag(_ key: String) -> Bool? { values[key] as? Bool }
  func texts(_ key: String) -> [String] { values[key] as? [String] ?? [] }

  var range: AHRange {
    AHRange(start: number("start"), end: number("end"), date: text("date"), zone: text("zone"))
  }
}

/// TypeScript reads a missing key as `undefined`, so none is written out as null.
private func orNull(_ value: Any?) -> Any {
  value ?? NSNull()
}

extension AHStatus {
  fileprivate var fields: [String: Any] {
    [
      "available": available,
      "state": state.rawValue,
      "types": types.map { $0.fields },
      "writes": writes.map { $0.fields },
      "apple": orNull(apple.map { ["requestStatus": $0.requestStatus.rawValue] }),
    ]
  }
}

extension AHTypeStatus {
  fileprivate var fields: [String: Any] {
    ["type": type, "read": read.rawValue, "since": orNull(since), "complete": complete]
  }
}

extension AHWriteStatus {
  fileprivate var fields: [String: Any] {
    ["type": type, "write": write.rawValue]
  }
}

extension AHStatistics {
  fileprivate var fields: [String: Any] {
    [
      "type": type,
      "unit": unit,
      "zone": zone,
      "since": orNull(since),
      "complete": complete,
      "buckets": buckets.map { $0.fields },
    ]
  }
}

extension AHBucket {
  fileprivate var fields: [String: Any] {
    [
      "start": start,
      "end": end,
      "value": orNull(value),
      "min": orNull(min),
      "max": orNull(max),
      "latest": orNull(latest),
    ]
  }
}

extension AHSamplePage {
  fileprivate var fields: [String: Any] {
    [
      "type": type,
      "unit": orNull(unit),
      "start": orNull(start),
      "end": orNull(end),
      "zone": zone,
      "samples": samples.map { $0.fields },
      "next": orNull(next),
      "since": orNull(since),
      "complete": complete,
    ]
  }
}

extension AHSample {
  fileprivate var fields: [String: Any] {
    [
      "id": id,
      "start": start,
      "end": end,
      "value": orNull(value),
      "category": orNull(category),
      "name": orNull(name),
      "parts": parts.map { $0.fields },
      "zone": orNull(zone),
      "manual": manual,
      "source": orNull(source),
      "syncId": orNull(syncId),
      "metadata": metadata.map { $0.fields },
      "apple": apple.fields,
    ]
  }
}

extension AHPart {
  fileprivate var fields: [String: Any] {
    ["type": type, "value": value, "unit": unit]
  }
}

extension AHMetadata {
  fileprivate var fields: [String: Any] {
    ["key": key, "value": value]
  }
}

extension AHAppleSample {
  fileprivate var fields: [String: Any] {
    ["sourceBundleId": orNull(sourceBundleId), "device": orNull(device)]
  }
}

extension AHSleep {
  fileprivate var fields: [String: Any] {
    [
      "zone": zone,
      "sessions": sessions.map { $0.fields },
      "since": orNull(since),
      "complete": complete,
    ]
  }
}

extension AHSleepSession {
  fileprivate var fields: [String: Any] {
    [
      "date": date,
      "start": start,
      "end": end,
      "asleepMinutes": orNull(asleepMinutes),
      "awakeMinutes": orNull(awakeMinutes),
      "coreMinutes": orNull(coreMinutes),
      "deepMinutes": orNull(deepMinutes),
      "remMinutes": orNull(remMinutes),
      "unspecifiedMinutes": orNull(unspecifiedMinutes),
      "inBedMinutes": orNull(inBedMinutes),
      "stages": stages.map { $0.fields },
      "zone": orNull(zone),
      "source": orNull(source),
      "apple": apple.fields,
    ]
  }
}

extension AHSleepStage {
  fileprivate var fields: [String: Any] {
    ["stage": stage, "start": start, "end": end]
  }
}

extension AHWorkoutPage {
  fileprivate var fields: [String: Any] {
    [
      "workouts": workouts.map { $0.fields },
      "durationUnit": durationUnit,
      "distanceUnit": distanceUnit,
      "energyUnit": energyUnit,
      "next": orNull(next),
      "since": orNull(since),
      "complete": complete,
    ]
  }
}

extension AHWorkout {
  fileprivate var fields: [String: Any] {
    [
      "id": id,
      "activity": activity,
      "start": start,
      "end": end,
      "duration": duration,
      "distance": orNull(distance),
      "energy": orNull(energy),
      "indoor": orNull(indoor),
      "events": events.map { $0.fields },
      "zone": orNull(zone),
      "manual": manual,
      "source": orNull(source),
      "syncId": orNull(syncId),
      "metadata": metadata.map { $0.fields },
      "apple": apple.fields,
    ]
  }
}

extension AHWorkoutEvent {
  fileprivate var fields: [String: Any] {
    ["type": type, "start": start, "end": end]
  }
}

extension AHAppleWorkout {
  fileprivate var fields: [String: Any] {
    [
      "activityType": activityType,
      "sourceBundleId": orNull(sourceBundleId),
      "device": orNull(device),
    ]
  }
}

extension AHChanges {
  fileprivate var fields: [String: Any] {
    [
      "type": type,
      "unit": orNull(unit),
      "samples": samples.map { $0.fields },
      "workouts": workouts.map { $0.fields },
      "deleted": deleted,
      "next": next,
      "more": more,
      "since": orNull(since),
      "complete": complete,
    ]
  }
}

extension AHRoute {
  fileprivate var fields: [String: Any] {
    ["id": id, "points": points.map { $0.fields }, "next": orNull(next)]
  }
}

extension AHRoutePoint {
  fileprivate var fields: [String: Any] {
    [
      "at": at,
      "part": part,
      "latitude": latitude,
      "longitude": longitude,
      "altitudeMeters": orNull(altitudeMeters),
      "horizontalAccuracyMeters": orNull(horizontalAccuracyMeters),
      "verticalAccuracyMeters": orNull(verticalAccuracyMeters),
      "metersPerSecond": orNull(metersPerSecond),
      "courseDegrees": orNull(courseDegrees),
    ]
  }
}

extension AHSeries {
  fileprivate var fields: [String: Any] {
    [
      "id": id,
      "start": start,
      "samplingHertz": orNull(samplingHertz),
      "points": points.map { $0.fields },
      "next": orNull(next),
    ]
  }
}

extension AHSeriesPoint {
  fileprivate var fields: [String: Any] {
    ["atSeconds": atSeconds, "volts": orNull(volts), "gap": gap]
  }
}

extension AHRings {
  fileprivate var fields: [String: Any] {
    [
      "date": date,
      "activeEnergyKcal": activeEnergyKcal,
      "activeEnergyGoalKcal": orNull(activeEnergyGoalKcal),
      "moveMinutes": orNull(moveMinutes),
      "moveGoalMinutes": orNull(moveGoalMinutes),
      "exerciseMinutes": exerciseMinutes,
      "exerciseGoalMinutes": orNull(exerciseGoalMinutes),
      "standHours": standHours,
      "standGoalHours": orNull(standGoalHours),
      "moveMode": moveMode.rawValue,
      "paused": orNull(paused),
    ]
  }
}

extension AHProfile {
  fileprivate var fields: [String: Any] {
    ["birthDate": orNull(birthDate), "sex": orNull(sex), "bloodType": orNull(bloodType)]
  }
}
