import Foundation
import Testing

@testable import AppleHealthCore

private let noon = october(12, 12)
private let later = october(12, 13)

private func steps(_ value: Double = 10) -> AHSampleInit {
  AHSampleInit(type: "steps", start: noon, value: value, unit: "count")
}

/// The word `save` fails with. The store must not have been asked to save anything.
private func rejected(
  _ bad: AHSampleInit, sourceLocation: SourceLocation = #_sourceLocation
) async -> AHFailure.Word? {
  let store = FakeStore()
  let word = await failureWord(
    { try await makeHealth(store).save([steps(), bad]) }, sourceLocation: sourceLocation)
  let saves = store.with { $0.saves }
  #expect(saves.isEmpty, sourceLocation: sourceLocation)
  return word
}

private func rejectedWorkout(_ bad: AHWorkoutInit) async -> AHFailure.Word? {
  let store = FakeStore()
  let word = await failureWord { try await makeHealth(store).saveWorkout(bad) }
  let workouts = store.with { $0.workouts }
  #expect(workouts.isEmpty)
  return word
}

private func saved(_ samples: [AHSampleInit]) async throws -> [AHDraft] {
  let store = FakeStore()
  _ = try await makeHealth(store).save(samples)
  return try #require(store.with { $0.saves }.first)
}

private let pressure = [
  AHPart(type: "bloodPressureSystolic", value: 120, unit: "mmHg"),
  AHPart(type: "bloodPressureDiastolic", value: 80, unit: "mmHg"),
]

@Suite struct WriteTests {
  // Fails if samples are saved one at a time while later ones are still unchecked.
  @Test func oneBadSampleSavesNothing() async {
    let word = await rejected(AHSampleInit(type: "weight", start: noon, value: 70))
    #expect(word == .invalid)
  }

  @Test func aValueNeedsAUnit() async {
    let missing = await rejected(AHSampleInit(type: "weight", start: noon, value: 70))
    #expect(missing == .invalid)
    let noValue = await rejected(AHSampleInit(type: "weight", start: noon, unit: "kg"))
    #expect(noValue == .invalid)
  }

  // Fails if a sync id without a version, or a fraction, is passed on.
  @Test func syncIdAndVersionComeTogether() async throws {
    let pairs: [(String?, Double?)] = [("a", nil), (nil, 1), ("a", 1.5), ("a", .nan)]
    for (id, version) in pairs {
      var bad = steps()
      bad.syncId = id
      bad.syncVersion = version
      let word = await rejected(bad)
      #expect(word == .invalid, "\(String(describing: id)) \(String(describing: version))")
      let workout = await rejectedWorkout(
        AHWorkoutInit(
          activity: "running", start: noon, end: later, syncId: id, syncVersion: version))
      #expect(workout == .invalid)
    }
    var good = steps()
    good.syncId = "a"
    good.syncVersion = 3
    let drafts = try await saved([good])
    #expect(drafts.first?.sync == AHSync(id: "a", version: 3))
  }

  // Fails if insulin is saved without saying why it was given.
  @Test func insulinNeedsAReason() async throws {
    for category in [nil, "lunch"] as [String?] {
      let word = await rejected(
        AHSampleInit(type: "insulin", start: noon, value: 4, unit: "IU", category: category))
      #expect(word == .invalid)
    }
    let drafts = try await saved([
      AHSampleInit(type: "insulin", start: noon, value: 4, unit: "IU", category: "bolus")
    ])
    #expect(drafts.first?.category == "bolus")
  }

  @Test func sleepAndMindfulNeedARealEndAndNoValue() async throws {
    let bad = [
      AHSampleInit(type: "sleep", start: noon, category: "core"),
      AHSampleInit(type: "sleep", start: noon, end: noon, category: "core"),
      AHSampleInit(type: "sleep", start: noon, end: later),
      AHSampleInit(type: "sleep", start: noon, end: later, category: "stood"),
      AHSampleInit(type: "sleep", start: noon, end: later, value: 1, category: "core"),
      AHSampleInit(type: "mindfulMinutes", start: noon),
      AHSampleInit(type: "mindfulMinutes", start: noon, end: later, value: 5, unit: "min"),
    ]
    for sample in bad {
      let word = await rejected(sample)
      #expect(word == .invalid, "\(sample)")
    }
    let drafts = try await saved([
      AHSampleInit(type: "sleep", start: noon, end: later, category: "inBed"),
      AHSampleInit(type: "mindfulMinutes", start: noon, end: later),
    ])
    #expect(drafts.map(\.type.word) == ["sleep", "mindfulMinutes"])
    #expect(drafts.map(\.value) == [nil, nil])
    #expect(drafts.map(\.end) == [instant(later), instant(later)])
  }

  @Test func endDefaultsToStartAndIdsComeBackInOrder() async throws {
    let store = FakeStore()
    var typed = steps(5)
    typed.manual = true
    typed.metadata = [AHMetadata(key: "meal", value: "lunch")]
    let ids = try await makeHealth(store).save([steps(), typed])
    #expect(ids == [uuid(9_000).uuidString, uuid(9_001).uuidString])
    let drafts = try #require(store.with { $0.saves }.first)
    #expect(drafts.map(\.start) == [instant(noon), instant(noon)])
    #expect(drafts.map(\.end) == [instant(noon), instant(noon)])
    #expect(drafts.map(\.value) == [10, 5])
    #expect(drafts.map(\.unit) == [.count, .count])
    #expect(drafts.map(\.manual) == [false, true])
    #expect(drafts.last?.metadata == typed.metadata)
  }

  @Test func bloodPressureNeedsBothParts() async throws {
    let bad: [[AHPart]?] = [nil, [], [pressure[0]], [pressure[1]], [pressure[0], pressure[0]]]
    for parts in bad {
      let word = await rejected(AHSampleInit(type: "bloodPressure", start: noon, parts: parts))
      #expect(word == .invalid)
    }
    let single = await rejected(
      AHSampleInit(type: "bloodPressureSystolic", start: noon, value: 120, unit: "mmHg"))
    #expect(single == .invalid)
    let drafts = try await saved([
      AHSampleInit(type: "bloodPressure", start: noon, parts: pressure)
    ])
    #expect(Set(drafts.first?.parts.map(\.type.word) ?? []) == Set(pressure.map(\.type)))
  }

  @Test func foodNeedsANameAndNutrients() async throws {
    let protein = AHPart(type: "protein", value: 20, unit: "g")
    let bad = [
      AHSampleInit(type: "food", start: noon, parts: [protein]),
      AHSampleInit(type: "food", start: noon, name: "Oats"),
      AHSampleInit(type: "food", start: noon, name: "Oats", parts: []),
      AHSampleInit(
        type: "food", start: noon, name: "Oats",
        parts: [AHPart(type: "water", value: 20, unit: "mL")]),
      AHSampleInit(
        type: "food", start: noon, name: "Oats",
        parts: [AHPart(type: "protein", value: 20, unit: "kcal")]),
    ]
    for sample in bad {
      let word = await rejected(sample)
      #expect(word == .invalid, "\(sample)")
    }
    let energy = AHPart(type: "dietaryEnergy", value: 150, unit: "kcal")
    let drafts = try await saved([
      AHSampleInit(type: "food", start: noon, name: "Oats", parts: [protein, energy])
    ])
    #expect(drafts.first?.name == "Oats")
    #expect(drafts.first?.parts.map(\.value) == [20, 150])
  }

  @Test func impossibleNumbersAreRefused() async throws {
    let bad = [
      steps(-1),
      steps(.nan),
      steps(.infinity),
      AHSampleInit(type: "bodyFat", start: noon, value: 101, unit: "percent"),
      AHSampleInit(type: "bodyFat", start: noon, value: 16.7, unit: "fraction"),
      AHSampleInit(type: "bloodAlcohol", start: noon, value: 1.5, unit: "fraction"),
      AHSampleInit(type: "steps", start: later, end: noon, value: 1, unit: "count"),
      AHSampleInit(type: "steps", start: .nan, value: 1, unit: "count"),
      AHSampleInit(
        type: "steps", start: noon, value: 1, unit: "count", zone: "EST"),
    ]
    for sample in bad {
      let word = await rejected(sample)
      #expect(word == .invalid, "\(sample)")
    }
    let drafts = try await saved([
      AHSampleInit(type: "bodyTemperature", start: noon, value: -1, unit: "degC")
    ])
    #expect(drafts.first?.value == -1)
  }

  @Test func readOnlyTypesAndOurKeysAreRefused() async {
    for type in ["restingHeartRate", "standHours", "workouts", "electrocardiogram", "nothing"] {
      let word = await rejected(AHSampleInit(type: type, start: noon))
      #expect(word == .invalid, "\(type)")
    }
    var reserved = steps()
    reserved.metadata = [AHMetadata(key: "HKWasUserEntered", value: "1")]
    let word = await rejected(reserved)
    #expect(word == .invalid)
  }

  @Test func atMost200Samples() async throws {
    let drafts = try await saved(Array(repeating: steps(), count: 200))
    #expect(drafts.count == 200)
    let store = FakeStore()
    let word = await failureWord {
      try await makeHealth(store).save(Array(repeating: steps(), count: 201))
    }
    #expect(word == .tooLarge)
    #expect(store.log.isEmpty)
  }

  @Test func aWorkoutCarriesItsDistanceType() async throws {
    let pairs = [
      ("walking", "distance"), ("running", "distance"), ("hiking", "distance"),
      ("cycling", "distanceCycling"), ("handCycling", "distanceCycling"),
      ("swimming", "distanceSwimming"),
    ]
    for (activity, type) in pairs {
      let store = FakeStore()
      let id = try await makeHealth(store).saveWorkout(
        AHWorkoutInit(activity: activity, start: noon, end: later, energy: 300, distance: 5_000))
      #expect(id == uuid(7_000).uuidString)
      let draft = try #require(store.with { $0.workouts }.first)
      #expect(draft.distanceType?.word == type, "\(activity)")
      #expect(draft.distance == 5_000)
      #expect(draft.energy == 300)
    }
  }

  @Test func badWorkoutsNeverReachTheStore() async {
    let bad = [
      AHWorkoutInit(activity: "flying", start: noon, end: later),
      AHWorkoutInit(activity: "running", start: noon, end: noon),
      AHWorkoutInit(activity: "running", start: later, end: noon),
      AHWorkoutInit(activity: "running", start: noon, end: later, energy: -1),
      AHWorkoutInit(activity: "running", start: noon, end: later, distance: .nan),
      AHWorkoutInit(activity: "yoga", start: noon, end: later, distance: 1),
      AHWorkoutInit(activity: "swimBikeRun", start: noon, end: later, distance: 1),
      AHWorkoutInit(activity: "wheelchairRunPace", start: noon, end: later, distance: 1),
      AHWorkoutInit(
        activity: "running", start: noon, end: later,
        metadata: [AHMetadata(key: "HKIndoorWorkout", value: "1")]),
    ]
    for workout in bad {
      let word = await rejectedWorkout(workout)
      #expect(word == .invalid, "\(workout)")
    }
  }

  // Fails if a missing id is treated as an error, when the workout was saved.
  @Test func aWorkoutSavedWhileLockedHasNoId() async throws {
    let store = FakeStore()
    store.with { $0.savedWorkoutId = nil }
    let id = try await makeHealth(store).saveWorkout(
      AHWorkoutInit(activity: "yoga", start: noon, end: later))
    #expect(id == nil)
    let workouts = store.with { $0.workouts }
    #expect(workouts.count == 1)
  }

  @Test func deleteCountsWhatTheStoreDeleted() async throws {
    let store = FakeStore()
    store.add("steps", [sample(1, noon), sample(2, noon)])
    let count = try await makeHealth(store).delete(
      type: "steps", ids: [uuid(1).uuidString, uuid(3).uuidString])
    #expect(count == 1)
    let call = try #require(store.with { $0.deletes }.first)
    #expect(call.type == "steps")
    #expect(call.ids == [uuid(1), uuid(3)])
  }

  @Test func badDeletesNeverReachTheStore() async {
    let many = (0..<201).map { uuid($0).uuidString }
    let cases: [(String, [String], AHFailure.Word)] = [
      ("steps", ["not-an-id"], .invalid),
      ("restingHeartRate", [uuid(1).uuidString], .invalid),
      ("steps", many, .tooLarge),
    ]
    for (type, ids, expected) in cases {
      let store = FakeStore()
      let word = await failureWord { try await makeHealth(store).delete(type: type, ids: ids) }
      #expect(word == expected, "\(type)")
      let deletes = store.with { $0.deletes }
      #expect(deletes.isEmpty)
    }
  }

  @Test func aRefusedWriteKeepsItsWord() async {
    let store = FakeStore()
    store.with { $0.error = AHFailure(.denied) }
    let word = await failureWord { try await makeHealth(store).save([steps()]) }
    #expect(word == .denied)
  }
}
