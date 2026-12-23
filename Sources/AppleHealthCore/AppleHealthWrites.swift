import Foundation

extension AppleHealth {
  private static let maximumWrites = 200

  /// The new ids, in the order given.
  public func save(_ samples: [AHSampleInit]) async throws -> [String] {
    try await failing {
      guard samples.count <= Self.maximumWrites else {
        throw AHFailure(.tooLarge, "at most \(Self.maximumWrites) samples")
      }
      var drafts: [AHDraft] = []
      for (index, sample) in samples.enumerated() {
        do {
          drafts.append(try Self.draft(sample))
        } catch let failure as AHFailure {
          throw AHFailure(failure.word, "samples[\(index)]: \(failure.detail)")
        }
      }
      try requireStore()
      guard !drafts.isEmpty else { return [] }
      try requireWriting(
        drafts.flatMap { $0.type.kind == .food ? $0.parts.map { $0.type } : [$0.type] })
      return try await store.save(drafts).map { $0.uuidString }
    }
  }

  /// Nil when the workout was saved but the phone was locked.
  public func saveWorkout(_ workout: AHWorkoutInit) async throws -> String? {
    try await failing {
      let draft = try Self.draft(workout)
      try requireStore()
      var types = try [AHType.find("workouts", for: .askWrite)]
      if draft.energy != nil { types.append(try AHType.find("activeEnergy", for: .askWrite)) }
      if let type = draft.distanceType { types.append(type) }
      try requireWriting(types)
      return try await store.saveWorkout(draft)?.uuidString
    }
  }

  /// How many of the ids were deleted.
  public func delete(type: String, ids: [String]) async throws -> Int {
    try await failing {
      let deleted = try AHType.find(type, for: .delete)
      guard ids.count <= Self.maximumWrites else {
        throw AHFailure(.tooLarge, "at most \(Self.maximumWrites) ids")
      }
      var seen: Set<UUID> = []
      let unique = try ids.map { try Self.uuid($0) }.filter { seen.insert($0).inserted }
      try requireStore()
      guard !unique.isEmpty else { return 0 }
      return try await store.delete(deleted, ids: unique)
    }
  }

  private func requireWriting(_ types: [AHType]) throws {
    for type in types {
      switch store.writeState(type) {
      case .granted: continue
      case .denied: throw AHFailure(.denied, "writing \(type.word) was refused")
      case .prompt:
        throw AHFailure(.requestHealthAuthorization, "\(type.word) was never asked for")
      }
    }
  }

  // MARK: Checks

  private static func draft(_ sample: AHSampleInit) throws -> AHDraft {
    let type = try AHType.find(sample.type, for: .save)
    let start = try AHDays.time(sample.start)
    let end = try sample.end.map { try AHDays.time($0) } ?? start
    guard start <= end else { throw AHFailure(.invalid, "end must not be before start") }
    var draft = AHDraft(type: type, start: start, end: end)

    switch type.kind {
    case .quantity:
      guard let value = sample.value else { throw AHFailure(.invalid, "\(type.word) needs a value") }
      draft.unit = try unit(sample.unit, value, for: type)
      draft.value = value
    default:
      guard sample.value == nil, sample.unit == nil else {
        throw AHFailure(.invalid, "\(type.word) takes no value or unit")
      }
    }
    if type.kind == .mindful || type.kind == .sleep, start == end {
      throw AHFailure(.invalid, "\(type.word) needs an end after its start")
    }

    if let category = sample.category {
      guard type.categories?.number(category) != nil else {
        throw AHFailure(.invalid, "category does not fit \(type.word)")
      }
    } else if type.kind == .sleep || type.word == "insulin" {
      throw AHFailure(.invalid, "\(type.word) needs a category")
    }
    draft.category = sample.category

    if type.kind == .food {
      guard let name = sample.name, !name.isEmpty else {
        throw AHFailure(.invalid, "food needs a name")
      }
      draft.name = name
    } else if sample.name != nil {
      throw AHFailure(.invalid, "\(type.word) takes no name")
    }

    draft.parts = try parts(sample.parts ?? [], of: type)
    draft.zone = try zone(sample.zone)
    draft.manual = sample.manual ?? false
    draft.sync = try sync(sample.syncId, sample.syncVersion)
    draft.metadata = try metadata(sample.metadata)
    return draft
  }

  private static func draft(_ workout: AHWorkoutInit) throws -> AHWorkoutDraft {
    guard let activity = AHWords.activity.number(workout.activity) else {
      throw AHFailure(.invalid, "unknown activity")
    }
    let start = try AHDays.time(workout.start)
    let end = try AHDays.time(workout.end)
    guard start < end else { throw AHFailure(.invalid, "start must be before end") }
    for (name, number) in [("energy", workout.energy), ("distance", workout.distance)] {
      guard let number else { continue }
      guard number.isFinite, number >= 0 else {
        throw AHFailure(.invalid, "\(name) must be a number, 0 or more")
      }
    }
    var draft = AHWorkoutDraft(activityType: activity, start: start, end: end)
    draft.energy = workout.energy
    if let distance = workout.distance {
      guard let type = AHType.distance(for: workout.activity) else {
        throw AHFailure(.invalid, "distance cannot be saved for \(workout.activity)")
      }
      draft.distance = distance
      draft.distanceType = type
    }
    draft.indoor = workout.indoor
    draft.zone = try zone(workout.zone)
    draft.manual = workout.manual ?? false
    draft.sync = try sync(workout.syncId, workout.syncVersion)
    draft.metadata = try metadata(workout.metadata)
    return draft
  }

  /// The unit of a value to save, once both are known to fit the type.
  private static func unit(_ word: String?, _ value: Double, for type: AHType) throws -> AHUnit {
    guard let word, let unit = try AHUnit.pick(word, for: type) else {
      throw AHFailure(.invalid, "\(type.word) needs a unit")
    }
    guard value.isFinite, value >= 0 || unit.family == .temperature else {
      throw AHFailure(.invalid, "\(type.word) must be a number, 0 or more")
    }
    guard unit.family != .share || value <= unit.scale else {
      throw AHFailure(.invalid, "\(type.word) in \(word) must be at most \(Int(unit.scale))")
    }
    return unit
  }

  private static func parts(_ parts: [AHPart], of type: AHType) throws -> [AHDraft.Part] {
    let allowed: [AHType]
    switch type.kind {
    case .food: allowed = AHType.foodParts
    case .bloodPressure: allowed = AHType.pressureParts
    default: allowed = []
    }
    var drafts: [AHDraft.Part] = []
    for part in parts {
      guard let kind = allowed.first(where: { $0.word == part.type }) else {
        throw AHFailure(.invalid, "\(part.type) is not a part of \(type.word)")
      }
      guard !drafts.contains(where: { $0.type == kind }) else {
        throw AHFailure(.invalid, "\(part.type) is given twice")
      }
      let unit = try Self.unit(part.unit, part.value, for: kind)
      drafts.append(AHDraft.Part(type: kind, value: part.value, unit: unit))
    }
    if type.kind == .food, drafts.isEmpty {
      throw AHFailure(.invalid, "food needs at least one part")
    }
    if type.kind == .bloodPressure, drafts.count != allowed.count {
      throw AHFailure(.invalid, "bloodPressure needs both of its parts")
    }
    return drafts
  }

  private static func zone(_ name: String?) throws -> String? {
    guard let name else { return nil }
    _ = try AHDays.zone(name)
    return name
  }

  private static func sync(_ id: String?, _ version: Double?) throws -> AHSync? {
    if id == nil, version == nil { return nil }
    guard let id, !id.isEmpty, let version else {
      throw AHFailure(.invalid, "give both syncId and syncVersion, or neither")
    }
    guard let whole = Int(exactly: version) else {
      throw AHFailure(.invalid, "syncVersion must be a whole number")
    }
    return AHSync(id: id, version: whole)
  }

  private static func metadata(_ entries: [AHMetadata]?) throws -> [AHMetadata] {
    let entries = entries ?? []
    guard !entries.contains(where: { $0.key.isEmpty || $0.key.hasPrefix("HK") }) else {
      throw AHFailure(.invalid, "a metadata key must not be empty or start with HK")
    }
    guard Set(entries.map { $0.key }).count == entries.count else {
      throw AHFailure(.invalid, "a metadata key is given twice")
    }
    return entries
  }
}
