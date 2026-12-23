import AppleHealthCore
import ExactAppModules
import ExactModules

// Apart from Provider.swift so that an app that only reads can delete it, together with the write
// lines in module.contract.

extension HealthModule {
  func saveHealthSamples(
    context _: CallContext, args: LocalHealth_SaveHealthSamplesArgs
  ) async throws -> HealthSaved {
    let samples = args.samples.map { AHSampleInit($0) }
    return await answer { try await $0.save(samples) }
  }

  func saveHealthWorkout(
    context _: CallContext, args: LocalHealth_SaveHealthWorkoutArgs
  ) async throws -> HealthSavedWorkout {
    let workout = AHWorkoutInit(
      activity: args.activity, start: args.start, end: args.end, energy: args.energy,
      distance: args.distance, indoor: args.indoor, zone: args.zone, manual: args.manual,
      syncId: args.syncId, syncVersion: args.syncVersion,
      metadata: args.metadata.map { rows in
        rows.map { AHMetadata(key: $0.key, value: $0.value) }
      })
    return await answer { try await $0.saveWorkout(workout) }
  }

  func deleteHealthSamples(
    context _: CallContext, args: LocalHealth_DeleteHealthSamplesArgs
  ) async throws -> HealthDeleted {
    await answer { try await $0.delete(type: args.type, ids: args.ids) }
  }
}

extension HealthSaved: HealthReply {
  init(_ outcome: HealthOutcome<[String]>) {
    self.init(status: outcome.status, message: outcome.message, ids: outcome.found ?? [])
  }
}

extension HealthSavedWorkout: HealthReply {
  init(_ outcome: HealthOutcome<String?>) {
    self.init(status: outcome.status, message: outcome.message, id: outcome.found ?? nil)
  }
}

extension HealthDeleted: HealthReply {
  init(_ outcome: HealthOutcome<Int>) {
    self.init(
      status: outcome.status, message: outcome.message, count: Double(outcome.found ?? 0))
  }
}

extension AHSampleInit {
  init(_ sample: HealthSampleInit) {
    self.init(
      type: sample.type, start: sample.start, end: sample.end, value: sample.value,
      unit: sample.unit, category: sample.category, name: sample.name,
      parts: sample.parts.map { parts in
        parts.map { AHPart(type: $0.type, value: $0.value, unit: $0.unit) }
      },
      zone: sample.zone, manual: sample.manual, syncId: sample.syncId,
      syncVersion: sample.syncVersion,
      metadata: sample.metadata.map { rows in
        rows.map { AHMetadata(key: $0.key, value: $0.value) }
      })
  }
}
