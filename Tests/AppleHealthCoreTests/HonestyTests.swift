import Foundation
import Testing

@testable import AppleHealthCore

private typealias Read = @Sendable (AppleHealth) async throws -> Void

/// One call of each read that needs a type, with the types that gate it.
private let reads: [(name: String, types: [String], run: Read)] = [
  (
    "statistics", ["steps"],
    { health in
      _ = try await health.statistics(
        AHStatisticsQuery(type: "steps", range: AHRange(date: "2026-10-12")))
    }
  ),
  (
    "samples", ["steps"],
    { _ = try await $0.samples(AHSamplesQuery(type: "steps")) }
  ),
  (
    "sleep", ["sleep"],
    { _ = try await $0.sleep(AHSleepQuery(range: AHRange(date: "2026-10-12"))) }
  ),
  (
    "workouts", ["workouts"],
    { _ = try await $0.workouts(AHWorkoutsQuery(range: AHRange(date: "2026-10-12"))) }
  ),
  (
    "changes", ["steps"],
    { _ = try await $0.changes(AHChangesQuery(type: "steps")) }
  ),
  (
    "route", ["workouts"],
    { _ = try await $0.route(id: uuid(1).uuidString, limit: nil, after: nil) }
  ),
  (
    "route without routes", ["workoutRoutes"],
    { _ = try await $0.route(id: uuid(1).uuidString, limit: nil, after: nil) }
  ),
  (
    "series", ["electrocardiogram"],
    { health in
      _ = try await health.series(
        type: "electrocardiogram", id: uuid(2).uuidString, limit: nil, after: nil)
    }
  ),
  (
    "rings", ["activityRings"],
    { _ = try await $0.rings(from: "2026-10-12", to: "2026-10-12") }
  ),
  (
    "profile", ["birthDate", "sex", "bloodType"],
    { _ = try await $0.profile() }
  ),
]

private func readableStore() -> FakeStore {
  let store = FakeStore()
  store.with { state in
    state.routes[uuid(1)] = []
    state.series[uuid(2)] = AHSeriesSlice(start: instant(october(12)), points: [])
  }
  return store
}

@Suite struct HonestyTests {
  @Test func aReadOfATypeNeverAskedForFails() async {
    for read in reads {
      let store = readableStore()
      store.with { state in
        for type in read.types { state.asks[type] = .prompt }
      }
      let word = await failureWord { try await read.run(makeHealth(store)) }
      #expect(word == .requestHealthAuthorization, "\(read.name)")
      let data = ["rows", "totals", "delta", "points", "series", "rings", "profile"]
      #expect(store.log.allSatisfy { !data.contains($0) }, "\(read.name)")
    }
  }

  // Fails if write access, the only access HealthKit reports, is used to decide a read.
  @Test func aReadNeverFailsWithDenied() async {
    for read in reads {
      let store = readableStore()
      store.with { state in
        for type in AHType.all { state.writeStates[type.word] = .denied }
      }
      let word = await failureWord { try await read.run(makeHealth(store)) }
      #expect(word == nil, "\(read.name)")
    }
  }

  // Fails if a status that could not be read is reported as never asked.
  @Test func requestStatusUnknownIsNeverPrompt() async throws {
    let table: [(AHAsk, AHReadState, AHRequestStatus)] = [
      (.prompt, .prompt, .shouldRequest), (.asked, .unknown, .unnecessary),
      (.unknown, .unknown, .unknown),
    ]
    for (ask, state, request) in table {
      let store = FakeStore()
      store.with { $0.defaultAsk = ask }
      let status = try await makeHealth(store).status(read: ["steps"], write: [])
      #expect(status.available)
      #expect(status.types.map(\.read) == [state])
      #expect(status.state == state)
      #expect(status.apple?.requestStatus == request)
    }
    let store = FakeStore()
    store.with { $0.defaultAsk = .unknown }
    for read in reads where read.name == "statistics" || read.name == "samples" {
      let word = await failureWord { try await read.run(makeHealth(store)) }
      #expect(word == nil)
    }
  }

  // Fails if any answer carries "granted" for a read.
  @Test func noReadIsEverGranted() async throws {
    let health = makeHealth(FakeStore())
    let words = AHType.all.filter { $0.allows(.askRead) }.map(\.word)
    for status in [
      try await health.status(read: words, write: []),
      try await health.request(read: words, write: []),
    ] {
      #expect(status.types.map(\.type) == words)
      #expect(status.types.allSatisfy { !$0.complete && $0.since == nil })
      let json = String(decoding: try JSONEncoder().encode(status), as: UTF8.self)
      #expect(!json.contains("granted"))
    }
  }

  @Test func oneTypeNeverAskedMakesTheStatePrompt() async throws {
    let store = FakeStore()
    store.with { $0.asks["sleep"] = .prompt }
    let status = try await makeHealth(store).status(read: ["steps", "sleep"], write: [])
    #expect(status.state == .prompt)
    #expect(status.types.map(\.read) == [.unknown, .prompt])
    #expect(!store.log.contains("request"))
  }

  @Test func writeAccessIsReportedAsItIs() async throws {
    let store = FakeStore()
    store.with { state in
      state.writeStates = ["steps": .granted, "weight": .denied, "sleep": .prompt]
    }
    let status = try await makeHealth(store).status(
      read: ["steps"], write: ["steps", "weight", "sleep"])
    #expect(status.writes.map(\.type) == ["steps", "weight", "sleep"])
    #expect(status.writes.map(\.write) == [.granted, .denied, .prompt])
  }

  @Test func requestAsksOnceAndAnswersTheNewStatus() async throws {
    let store = FakeStore()
    let status = try await makeHealth(store).request(
      read: ["steps", "sleep"], write: ["weight"])
    let requests = store.with { $0.requests }
    #expect(requests.count == 1)
    #expect(Set(requests.first?.read ?? []) == ["steps", "sleep"])
    #expect(requests.first?.write == ["weight"])
    #expect(status.types.map(\.type) == ["steps", "sleep"])
    #expect(status.writes.map(\.type) == ["weight"])
  }

  @Test func badPermissionListsAreInvalid() async {
    let lists: [([String], [String])] = [
      ([], []), (["food"], []), (["bloodPressureSystolic"], []), (["nothing"], []),
      (["steps"], ["food"]), (["steps"], ["restingHeartRate"]),
    ]
    for (read, write) in lists {
      let store = FakeStore()
      let health = makeHealth(store)
      let status = await failureWord { try await health.status(read: read, write: write) }
      let request = await failureWord { try await health.request(read: read, write: write) }
      #expect(status == .invalid, "\(read) \(write)")
      #expect(request == .invalid, "\(read) \(write)")
      #expect(!store.log.contains("request"))
    }
  }

  @Test func theWindowIsReportedAsSince() async throws {
    let store = FakeStore()
    store.with { $0.windows["steps"] = instant(october(1)) }
    store.add("steps", [sample(1, october(12))])
    let health = makeHealth(store)
    let status = try await health.status(read: ["steps", "sleep"], write: [])
    #expect(status.types.map(\.since) == [october(1), nil])
    let page = try await health.samples(AHSamplesQuery(type: "steps"))
    #expect(page.since == october(1))
    #expect(!page.complete)
  }

  @Test func anEmptyReadIsAnAnswer() async throws {
    let health = makeHealth(FakeStore())
    let range = AHRange(date: "2026-10-12")
    let totals = try await health.statistics(AHStatisticsQuery(type: "steps", range: range))
    #expect(totals.buckets.map(\.value) == [nil])
    let page = try await health.samples(AHSamplesQuery(type: "steps", range: range))
    #expect(page.samples.isEmpty)
    #expect(page.next == nil)
    let workouts = try await health.workouts(AHWorkoutsQuery(range: range))
    #expect(workouts.workouts.isEmpty)
    #expect(workouts.next == nil)
    let sleep = try await health.sleep(AHSleepQuery(range: range))
    #expect(sleep.sessions.isEmpty)
  }

  @Test func foodNeverAskedForFails() async throws {
    let store = FakeStore()
    store.with { $0.defaultAsk = .prompt }
    let health = makeHealth(store)
    let word = await failureWord { try await health.samples(AHSamplesQuery(type: "food")) }
    #expect(word == .requestHealthAuthorization)
    #expect(!store.log.contains("rows"))
    for asked in ["protein", "dietaryEnergy"] {
      store.with { $0.asks = [asked: .asked] }
      let page = try await health.samples(AHSamplesQuery(type: "food"))
      #expect(page.samples.isEmpty, "\(asked)")
    }
    let asked = store.with { $0.asked }
    #expect(!asked.contains("food"))
  }

  @Test func theProfileReadsOnlyWhatWasAskedFor() async throws {
    let store = FakeStore()
    store.with { state in
      state.asks = ["birthDate": .prompt, "sex": .asked, "bloodType": .prompt]
    }
    let profile = try await makeHealth(store).profile()
    #expect(profile.sex == "female")
    #expect(profile.birthDate == nil)
    #expect(profile.bloodType == nil)
    let read = store.with { $0.profileReads }
    #expect(read == [["sex"]])
  }

  @Test func aLockedPhoneFailsTheProfile() async {
    let store = FakeStore()
    store.with { $0.error = AHFailure(.locked) }
    let word = await failureWord { try await makeHealth(store).profile() }
    #expect(word == .locked)
  }

  @Test func withoutAStoreOnlyTheStatusAnswers() async throws {
    let store = FakeStore()
    store.with { $0.available = false }
    let health = makeHealth(store)
    let status = try await health.status(read: ["steps"], write: ["steps"])
    #expect(!status.available)
    #expect(status.state == .unknown)
    #expect(status.types.isEmpty)
    #expect(status.writes.isEmpty)
    for read in reads {
      let word = await failureWord { try await read.run(health) }
      #expect(word == .unavailable, "\(read.name)")
    }
    let save = await failureWord {
      try await health.save([
        AHSampleInit(type: "steps", start: october(12), value: 1, unit: "count")
      ])
    }
    #expect(save == .unavailable)
    let workout = await failureWord {
      try await health.saveWorkout(
        AHWorkoutInit(activity: "running", start: october(12), end: october(12, 1)))
    }
    #expect(workout == .unavailable)
    let delete = await failureWord {
      try await health.delete(type: "steps", ids: [uuid(1).uuidString])
    }
    #expect(delete == .unavailable)
  }
}
