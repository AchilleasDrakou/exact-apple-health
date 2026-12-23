import AppleHealthCore
import ExactAppModules
import ExactModules
import Foundation

final class HealthModule: ExactModule {
  private let health = AppleHealth()
  /// The types read since the app opened, which `healthChanged` speaks about.
  private var known: Set<String> = []
  private var watchers: [String: Task<Void, Never>] = [:]
  private var listeners: [UUID: AsyncStream<HealthNotice>.Continuation] = [:]
  private var pending: Set<String> = []

  func healthStatus(
    context _: CallContext, args: LocalHealth_HealthStatusArgs
  ) async throws -> HealthStatus {
    await answer { try await $0.status(read: args.read, write: args.write ?? []) }
  }

  func requestHealthAuthorization(
    context _: CallContext, args: LocalHealth_RequestHealthAuthorizationArgs
  ) async throws -> HealthStatus {
    await answer { try await $0.request(read: args.read, write: args.write ?? []) }
  }

  func healthStatistics(
    context _: CallContext, args: LocalHealth_HealthStatisticsArgs
  ) async throws -> HealthStatistics {
    let query = AHStatisticsQuery(
      type: args.type,
      range: AHRange(start: args.start, end: args.end, date: args.date, zone: args.zone),
      interval: args.interval, unit: args.unit, includeManual: args.includeManual)
    return await answer(reading: args.type) { try await $0.statistics(query) }
  }

  func healthSamples(
    context _: CallContext, args: LocalHealth_HealthSamplesArgs
  ) async throws -> HealthSamplePage {
    let query = AHSamplesQuery(
      type: args.type,
      range: AHRange(start: args.start, end: args.end, date: args.date, zone: args.zone),
      order: args.order, limit: args.limit, after: args.after, unit: args.unit,
      includeManual: args.includeManual, metadata: args.metadata)
    return await answer(reading: args.type) { try await $0.samples(query) }
  }

  func healthSleep(
    context _: CallContext, args: LocalHealth_HealthSleepArgs
  ) async throws -> HealthSleep {
    let query = AHSleepQuery(
      range: AHRange(start: args.start, end: args.end, date: args.date, zone: args.zone),
      gapMinutes: args.gapMinutes, sourceBundleId: args.sourceBundleId)
    return await answer(reading: "sleep") { try await $0.sleep(query) }
  }

  func healthWorkouts(
    context _: CallContext, args: LocalHealth_HealthWorkoutsArgs
  ) async throws -> HealthWorkoutPage {
    let query = AHWorkoutsQuery(
      range: AHRange(start: args.start, end: args.end, date: args.date, zone: args.zone),
      order: args.order, limit: args.limit, after: args.after, includeManual: args.includeManual,
      metadata: args.metadata)
    return await answer(reading: "workouts") { try await $0.workouts(query) }
  }

  func healthChanges(
    context _: CallContext, args: LocalHealth_HealthChangesArgs
  ) async throws -> HealthChanges {
    let query = AHChangesQuery(
      type: args.type, after: args.after, start: args.start, limit: args.limit, unit: args.unit,
      metadata: args.metadata)
    return await answer(reading: args.type) { try await $0.changes(query) }
  }

  func healthRoute(
    context _: CallContext, args: LocalHealth_HealthRouteArgs
  ) async throws -> HealthRoute {
    await answer { try await $0.route(id: args.id, limit: args.limit, after: args.after) }
  }

  func healthSeries(
    context _: CallContext, args: LocalHealth_HealthSeriesArgs
  ) async throws -> HealthSeries {
    await answer {
      try await $0.series(type: args.type, id: args.id, limit: args.limit, after: args.after)
    }
  }

  func healthActivityRings(
    context _: CallContext, args: LocalHealth_HealthActivityRingsArgs
  ) async throws -> HealthActivityRings {
    await answer { try await $0.rings(from: args.fromDate, to: args.toDate) }
  }

  func healthProfile(
    context _: CallContext, args _: LocalHealth_HealthProfileArgs
  ) async throws -> HealthProfile {
    await answer { try await $0.profile() }
  }

  func healthChanged(context _: CallContext) -> AsyncStream<HealthNotice> {
    let (stream, listener) = AsyncStream.makeStream(of: HealthNotice.self)
    let id = UUID()
    listener.onTermination = { [weak self] _ in
      Task { @MainActor [weak self] in self?.leave(id) }
    }
    listeners[id] = listener
    for type in known { watch(type) }
    return stream
  }

  override func destroy() {
    for listener in listeners.values { listener.finish() }
    listeners = [:]
    stopWatching()
  }

  /// Runs `work` and shapes its answer off the main thread, and stops it when the call is let go.
  /// Exact 3 hides a module's own errors from the app, so a failure is an answer too.
  func answer<Reply: HealthReply>(
    reading type: String? = nil,
    _ work: @escaping @Sendable (AppleHealth) async throws -> Reply.Found
  ) async -> Reply {
    let health = self.health
    let task = Task.detached { () async -> Reply in
      do {
        return Reply(HealthOutcome(found: try await work(health)))
      } catch {
        return Reply(HealthOutcome(failure: AHFailure(wrapping: error)))
      }
    }
    let reply = await withTaskCancellationHandler {
      await task.value
    } onCancel: {
      task.cancel()
    }
    if let type, reply.status == "ok" {
      known.insert(type)
      if !listeners.isEmpty { watch(type) }
    }
    return reply
  }

  private func watch(_ type: String) {
    guard watchers[type] == nil else { return }
    let changes = health.watch([type])
    watchers[type] = Task { @MainActor [weak self] in
      for await _ in changes { self?.changed(type) }
    }
  }

  private func leave(_ id: UUID) {
    listeners[id] = nil
    if listeners.isEmpty { stopWatching() }
  }

  private func stopWatching() {
    for watcher in watchers.values { watcher.cancel() }
    watchers = [:]
  }

  /// Joins a burst of changes into one notice for each type.
  private func changed(_ type: String) {
    guard pending.insert(type).inserted else { return }
    Task { @MainActor [weak self] in
      try? await Task.sleep(nanoseconds: 250_000_000)
      self?.announce(type)
    }
  }

  private func announce(_ type: String) {
    pending.remove(type)
    for listener in listeners.values { listener.yield(HealthNotice(type: type)) }
  }
}

struct HealthOutcome<Found: Sendable>: Sendable {
  /// Nil after a failure.
  let found: Found?
  let status: String
  let message: String?

  init(found: Found) {
    self.found = found
    status = "ok"
    message = nil
  }

  init(failure: AHFailure) {
    found = nil
    status = failure.word.rawValue
    message = failure.detail.isEmpty ? nil : failure.detail
  }
}

protocol HealthReply: Sendable {
  associatedtype Found: Sendable
  var status: String { get }
  init(_ outcome: HealthOutcome<Found>)
}

extension HealthStatus: HealthReply {
  init(_ outcome: HealthOutcome<AHStatus>) {
    let found = outcome.found
    let types = found?.types ?? []
    let writes = found?.writes ?? []
    self.init(
      status: outcome.status, message: outcome.message, available: found?.available ?? false,
      state: found?.state.rawValue ?? "unknown",
      types: types.map {
        HealthTypeStatus(
          type: $0.type, read: $0.read.rawValue, since: $0.since, complete: $0.complete)
      },
      writes: writes.map { HealthWriteStatus(type: $0.type, write: $0.write.rawValue) })
  }
}

extension HealthStatistics: HealthReply {
  init(_ outcome: HealthOutcome<AHStatistics>) {
    let found = outcome.found
    let buckets = found?.buckets ?? []
    self.init(
      status: outcome.status, message: outcome.message, type: found?.type ?? "",
      unit: found?.unit ?? "", zone: found?.zone ?? "", since: found?.since,
      complete: found?.complete ?? false,
      buckets: buckets.map {
        HealthBucket(
          start: $0.start, end: $0.end, value: $0.value, min: $0.min, max: $0.max,
          latest: $0.latest)
      })
  }
}

extension HealthSamplePage: HealthReply {
  init(_ outcome: HealthOutcome<AHSamplePage>) {
    let found = outcome.found
    let samples = found?.samples ?? []
    self.init(
      status: outcome.status, message: outcome.message, type: found?.type ?? "", unit: found?.unit,
      start: found?.start, end: found?.end, zone: found?.zone ?? "",
      samples: samples.map { HealthSample($0) }, next: found?.next, since: found?.since,
      complete: found?.complete ?? false)
  }
}

extension HealthSleep: HealthReply {
  init(_ outcome: HealthOutcome<AHSleep>) {
    let found = outcome.found
    let sessions = found?.sessions ?? []
    self.init(
      status: outcome.status, message: outcome.message, zone: found?.zone ?? "",
      sessions: sessions.map { HealthSleepSession($0) }, since: found?.since,
      complete: found?.complete ?? false)
  }
}

extension HealthWorkoutPage: HealthReply {
  init(_ outcome: HealthOutcome<AHWorkoutPage>) {
    let found = outcome.found
    let workouts = found?.workouts ?? []
    self.init(
      status: outcome.status, message: outcome.message,
      workouts: workouts.map { HealthWorkout($0) }, durationUnit: "s", distanceUnit: "m",
      energyUnit: "kcal", next: found?.next, since: found?.since,
      complete: found?.complete ?? false)
  }
}

extension HealthChanges: HealthReply {
  init(_ outcome: HealthOutcome<AHChanges>) {
    let found = outcome.found
    let samples = found?.samples ?? []
    let workouts = found?.workouts ?? []
    self.init(
      status: outcome.status, message: outcome.message, type: found?.type ?? "", unit: found?.unit,
      samples: samples.map { HealthSample($0) }, workouts: workouts.map { HealthWorkout($0) },
      deleted: found?.deleted ?? [], next: found?.next, more: found?.more ?? false,
      since: found?.since, complete: found?.complete ?? false)
  }
}

extension HealthRoute: HealthReply {
  init(_ outcome: HealthOutcome<AHRoute>) {
    let found = outcome.found
    let points = found?.points ?? []
    self.init(
      status: outcome.status, message: outcome.message, id: found?.id ?? "",
      points: points.map {
        HealthRoutePoint(
          at: $0.at, part: Double($0.part), latitude: $0.latitude, longitude: $0.longitude,
          altitudeMeters: $0.altitudeMeters, horizontalAccuracyMeters: $0.horizontalAccuracyMeters,
          verticalAccuracyMeters: $0.verticalAccuracyMeters, metersPerSecond: $0.metersPerSecond,
          courseDegrees: $0.courseDegrees)
      },
      next: found?.next)
  }
}

extension HealthSeries: HealthReply {
  init(_ outcome: HealthOutcome<AHSeries>) {
    let found = outcome.found
    let points = found?.points ?? []
    self.init(
      status: outcome.status, message: outcome.message, id: found?.id ?? "", start: found?.start,
      samplingHertz: found?.samplingHertz,
      points: points.map {
        HealthSeriesPoint(atSeconds: $0.atSeconds, volts: $0.volts, gap: $0.gap)
      },
      next: found?.next)
  }
}

extension HealthActivityRings: HealthReply {
  init(_ outcome: HealthOutcome<[AHRings]>) {
    let days = outcome.found ?? []
    self.init(
      status: outcome.status, message: outcome.message,
      days: days.map {
        HealthRings(
          date: $0.date, activeEnergyKcal: $0.activeEnergyKcal,
          activeEnergyGoalKcal: $0.activeEnergyGoalKcal, moveMinutes: $0.moveMinutes,
          moveGoalMinutes: $0.moveGoalMinutes, exerciseMinutes: $0.exerciseMinutes,
          exerciseGoalMinutes: $0.exerciseGoalMinutes, standHours: $0.standHours,
          standGoalHours: $0.standGoalHours, moveMode: $0.moveMode.rawValue, paused: $0.paused)
      })
  }
}

extension HealthProfile: HealthReply {
  init(_ outcome: HealthOutcome<AHProfile>) {
    self.init(
      status: outcome.status, message: outcome.message, birthDate: outcome.found?.birthDate,
      sex: outcome.found?.sex, bloodType: outcome.found?.bloodType)
  }
}

extension HealthSample {
  init(_ sample: AHSample) {
    self.init(
      id: sample.id, start: sample.start, end: sample.end, value: sample.value,
      category: sample.category, name: sample.name,
      parts: sample.parts.map { HealthPart(type: $0.type, value: $0.value, unit: $0.unit) },
      zone: sample.zone, manual: sample.manual, source: sample.source, syncId: sample.syncId,
      metadata: sample.metadata.map { HealthMetadata(key: $0.key, value: $0.value) },
      apple: AppleHealthSample(sample.apple))
  }
}

extension AppleHealthSample {
  init(_ apple: AHAppleSample) {
    self.init(sourceBundleId: apple.sourceBundleId, device: apple.device)
  }
}

extension HealthSleepSession {
  init(_ session: AHSleepSession) {
    self.init(
      date: session.date, start: session.start, end: session.end,
      asleepMinutes: session.asleepMinutes, awakeMinutes: session.awakeMinutes,
      coreMinutes: session.coreMinutes, deepMinutes: session.deepMinutes,
      remMinutes: session.remMinutes, unspecifiedMinutes: session.unspecifiedMinutes,
      inBedMinutes: session.inBedMinutes,
      stages: session.stages.map {
        HealthSleepStage(stage: $0.stage, start: $0.start, end: $0.end)
      },
      zone: session.zone, source: session.source, apple: AppleHealthSample(session.apple))
  }
}

extension HealthWorkout {
  init(_ workout: AHWorkout) {
    let apple = workout.apple
    self.init(
      id: workout.id, activity: workout.activity, start: workout.start, end: workout.end,
      duration: workout.duration, distance: workout.distance, energy: workout.energy,
      indoor: workout.indoor,
      events: workout.events.map {
        HealthWorkoutEvent(type: $0.type, start: $0.start, end: $0.end)
      },
      zone: workout.zone, manual: workout.manual, source: workout.source, syncId: workout.syncId,
      metadata: workout.metadata.map { HealthMetadata(key: $0.key, value: $0.value) },
      apple: AppleHealthWorkout(
        activityType: apple.activityType, sourceBundleId: apple.sourceBundleId,
        device: apple.device))
  }
}
