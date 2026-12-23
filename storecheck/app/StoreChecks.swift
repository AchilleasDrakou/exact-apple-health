import AppleHealthCore
import Foundation
import HealthKit

// What depends on the store itself: permissions, changes, syncing, paging, cancelling, watching.

enum StoreChecks {
  static let readWords =
    Quantity.all.map(\.word) + [
      "mindfulMinutes", "standHours", "sleep", "bloodPressure", "electrocardiogram", "heartbeat",
      "workouts", "workoutRoutes", "activityRings", "birthDate", "sex", "bloodType",
    ]
  static let writeWords =
    Quantity.all.filter(\.saves).map(\.word) + ["mindfulMinutes", "sleep", "bloodPressure", "workouts"]

  // MARK: Permissions

  /// Only true on a fresh install, so it runs once, before the sheet.
  static func beforeAsking(_ c: Checks) async {
    await c.attempt("status before asking") {
      let status = try await health.status(read: ["steps"], write: ["steps"])
      c.same(
        "status before asking",
        [
          "available \(status.available)", "state \(status.state.rawValue)",
          "read \(status.types.map(\.read.rawValue))", "write \(status.writes.map(\.write.rawValue))",
          "request \(status.apple?.requestStatus.rawValue ?? "none")",
        ],
        [
          "available true", "state prompt", "read [\"prompt\"]", "write [\"prompt\"]",
          "request shouldRequest",
        ])
    }
    for type in ["steps", "food", "sleep", "bloodPressure", "electrocardiogram"] {
      await c.fails("reading \(type) before asking", .requestHealthAuthorization) {
        _ = try await health.samples(AHSamplesQuery(type: type))
      }
    }
    await c.fails("the profile before asking", .requestHealthAuthorization) {
      _ = try await health.profile()
    }
    await c.fails("the rings before asking", .requestHealthAuthorization) {
      _ = try await health.rings(from: "2025-01-01", to: "2025-01-02")
    }
    await c.fails("saving before asking", .requestHealthAuthorization) {
      _ = try await health.save([
        AHSampleInit(type: "weight", start: ms("2024-05-01T08:00:00Z"), value: 70, unit: "kg")
      ])
    }
  }

  static func permissions(_ c: Checks) async throws {
    let offered = { (word: String) in word != "bloodPressure" || Plain.asksPressure }
    let readWords = Self.readWords.filter(offered)
    let writeWords = Self.writeWords.filter(offered)
    if !Plain.asksPressure { c.skip("permission for blood pressure", Plain.noPressure) }
    let status = try await health.status(read: readWords, write: writeWords)
    c.same("available", status.available, true)
    c.same("the state is unknown once asked", status.state.rawValue, "unknown")
    c.same("every type asked about is answered, in order", status.types.map(\.type), readWords)
    c.same("a read is never called granted", Set(status.types.map(\.read.rawValue)), ["unknown"])
    c.same("nothing is called complete", status.types.contains { $0.complete }, false)
    c.same(
      "every write that docs/API.md lists is granted",
      status.writes.filter { $0.write != .granted }.map { "\($0.type) \($0.write.rawValue)" }, [])
    c.same("no request is needed", status.apple?.requestStatus.rawValue, "unnecessary")
    let again = try await health.request(read: readWords, write: writeWords)
    c.same("asking again answers the same, without a sheet", again == status, true)
    for (type, name) in [("food", "food itself"), ("bloodPressureSystolic", "one half of blood pressure")] {
      await c.fails("asking for \(name)", .invalid) {
        _ = try await health.status(read: [type], write: [])
      }
    }
    c.skip("a refused write is `denied`", Other.covers("partial"))
    c.skip("a limited window, `since`", Other.covers("window") + " on iOS 27")
  }

  // MARK: Changes

  private static func edited(_ cursor: String, _ edit: (inout [String: Any]) -> Void) throws -> String {
    var base64 = cursor.replacingOccurrences(of: "-", with: "+")
      .replacingOccurrences(of: "_", with: "/")
    while base64.count % 4 != 0 { base64 += "=" }
    guard let data = Data(base64Encoded: base64),
      var fields = try JSONSerialization.jsonObject(with: data) as? [String: Any],
      var place = fields["place"] as? [String: Any]
    else { throw Missing(what: "the cursor is not what this check expects") }
    edit(&place)
    fields["place"] = place
    return try JSONSerialization.data(withJSONObject: fields).base64EncodedString()
  }

  static func changes(_ c: Checks) async throws {
    let start = ms("2025-06-01T00:00:00Z")
    func water(_ litres: Double, _ time: String) -> HKQuantitySample {
      Plain.quantity(.dietaryWater, litres, .liter(), at(time))
    }
    let early = water(0.9, "2025-05-31T08:00:00Z")
    let seeds = (1...3).map { water(Double($0) / 10, "2025-06-01T0\($0):00:00Z") }
    try await Plain.store.save([early] + seeds)
    func ids(_ samples: [HKSample]) -> [String] { samples.map(\.uuid.uuidString).sorted() }

    let first = try await drain("water", start: start)
    c.same("the first call: everything from start", first.samples.map(\.id).sorted(), ids(seeds))
    c.near("in the type's unit", first.samples.compactMap(\.value).sorted(), [100, 200, 300])
    let quiet = try await drain("water", after: first.next)
    c.same("nothing new", [quiet.samples.count, quiet.deleted.count, quiet.calls], [0, 0, 1])

    let added = water(0.5, "2025-06-02T08:00:00Z")
    let before = water(0.6, "2025-05-30T08:00:00Z")
    try await Plain.store.save([added, before])
    try await Plain.store.delete(seeds[1])
    let second = try await drain("water", after: first.next)
    c.same(
      "what was added, and not what lies before start", second.samples.map(\.id), ids([added]))
    c.holds(
      "deletions are still reported when start was given",
      second.deleted.contains(seeds[1].uuid.uuidString), expected: seeds[1].uuid.uuidString,
      got: second.deleted.joined(separator: " "))
    let replay = try await drain("water", after: first.next)
    c.same("the same cursor gives the same again", replay.samples.map(\.id), second.samples.map(\.id))

    let single = try await drain("water", start: start, limit: 1)
    c.same(
      "one at a time, nothing is lost", single.samples.map(\.id).sorted(),
      ids([seeds[0], seeds[2], added]))

    let garbage = try edited(first.next) { $0["anchor"] = "AAAA" }
    for (name, cursor, type) in [
      ("damaged text", "not a cursor", "water"), ("empty text", "", "water"),
      ("a cursor of another type", first.next, "weight"), ("a damaged anchor", garbage, "water"),
    ] {
      await c.fails(name, .cursorStale) {
        _ = try await health.changes(AHChangesQuery(type: type, after: cursor))
      }
    }
    await c.fails("after together with start", .invalid) {
      _ = try await health.changes(AHChangesQuery(type: "water", after: first.next, start: start))
    }
    // A well-formed anchor that this store never gave out, as after a restore on another device.
    let anchor = try NSKeyedArchiver.archivedData(
      withRootObject: HKQueryAnchor(fromValue: 9_000_000_000), requiringSecureCoding: true)
    let foreign = try edited(first.next) { $0["anchor"] = anchor.base64EncodedString() }
    do {
      let answer = try await drain("water", after: foreign)
      c.saw(
        "an anchor from another store",
        "accepted, \(answer.samples.count) samples and \(answer.deleted.count) deletions")
    } catch let failure as AHFailure {
      c.saw("an anchor from another store", "refused with \(failure.word.rawValue)")
    }

    // Workouts, food and sleep go the same way.
    let run = try await Plain.run(
      start: at("2025-06-03T08:00:00Z"), end: at("2025-06-03T08:30:00Z"), kilocalories: 210,
      metres: 5000, events: [], metadata: [:], routes: [])
    let workouts = try await drain("workouts", start: start)
    c.same("a new workout", workouts.workouts.map(\.id), ids([run.workout]))
    try await Plain.store.delete(run.workout)
    let gone = try await drain("workouts", after: workouts.next)
    c.same("a deleted workout", gone.deleted, ids([run.workout]))
    let nights = try await drain("sleep", start: start)
    let night = Plain.category(
      .sleepAnalysis, 5, at("2025-06-04T01:00:00Z"), at("2025-06-04T02:00:00Z"))
    try await Plain.store.save(night)
    let sleep = try await drain("sleep", after: nights.next)
    c.same(
      "a new sleep stage", sleep.samples.map { "\($0.id) \($0.category ?? "none")" },
      ["\(night.uuid.uuidString) rem"])
    guard Plain.asksPressure else { return c.skip("a new blood pressure", Plain.noPressure) }
    let bed = Plain.pressure(118, 77, at("2025-06-04T08:00:00Z"))
    try await Plain.store.save(bed)
    let pressure = try await drain("bloodPressure", start: start)
    c.same(
      "a new blood pressure", pressure.samples.map { "\($0.id) \($0.parts.count) parts" },
      ["\(bed.uuid.uuidString) 2 parts"])
  }

  // MARK: Sync versions

  static func syncing(_ c: Checks, tag: String) async throws {
    let start = ms("2024-05-01T08:00:00Z")
    func save(_ id: String, _ value: Double, _ version: Double, hour: Double) async throws -> [String] {
      try await health.save([
        AHSampleInit(
          type: "weight", start: start + hour * 3_600_000, value: value, unit: "kg",
          syncId: "\(id)-\(tag)", syncVersion: version)
      ])
    }
    func found(hour: Double) async throws -> [String] {
      let from = Date(timeIntervalSince1970: start / 1000 + hour * 3600)
      return try await Plain.quantities(.bodyMass, from, from.addingTimeInterval(60)).map {
        "\($0.uuid.uuidString) \($0.quantity.doubleValue(for: .gramUnit(with: .kilo)))"
      }.sorted()
    }

    _ = try await save("higher", 70, 1, hour: 0)
    let second = try await save("higher", 72, 2, hour: 0)
    var stored = try await found(hour: 0)
    c.same("a higher version replaces", stored, second.map { "\($0) 72.0" })
    let read = try await samples("weight", AHRange(start: start, end: start + 60_000))
    c.same("syncId is read back", read.map { $0.syncId ?? "none" }, ["higher-\(tag)"])
    let lower = await said { try await save("higher", 69, 1, hour: 0) }
    stored = try await found(hour: 0)
    c.same("a lower version changes nothing", stored, second.map { "\($0) 72.0" })
    c.saw("what a save with a lower version answers", lower)

    let one = try await save("equal", 80, 1, hour: 1)
    let equal = await said { try await save("equal", 81, 1, hour: 1) }
    stored = try await found(hour: 1)
    let values = stored.map { line in
      "\(line.split(separator: " ").last ?? "")\(line.hasPrefix(one[0]) ? " (the first)" : "")"
    }
    c.saw(
      "saving the same version twice, 80 and then 81",
      "stored \(values.joined(separator: ", ")); the second save answered \(equal)")
  }

  private static func said(_ work: () async throws -> [String]) async -> String {
    do {
      let ids = try await work()
      return "\(ids.count) id"
    } catch {
      return text(error)
    }
  }

  // MARK: Saving and deleting

  static func batches(_ c: Checks) async throws {
    let start = ms("2024-05-20T08:00:00Z")
    func batch(_ count: Int, bad: Int? = nil) -> [AHSampleInit] {
      (0..<count).map { index in
        AHSampleInit(
          type: "height", start: start + Double(index) * 1000, value: 1.5 + Double(index) / 1000,
          unit: index == bad ? "kg" : "m")
      }
    }
    func found() async throws -> [HKQuantitySample] {
      try await Plain.quantities(.height, at("2024-05-20T08:00:00Z"), at("2024-05-20T09:00:00Z"))
    }
    await c.fails("201 samples", .tooLarge) { _ = try await health.save(batch(201)) }
    await c.fails("one bad sample among 200", .invalid) {
      _ = try await health.save(batch(200, bad: 199))
    }
    var stored = try await found()
    c.same("neither saved anything", stored.count, 0)
    let ids = try await health.save(batch(200))
    stored = try await found()
    c.same("200 samples in one call, ids in order", stored.map(\.uuid.uuidString), ids)
    c.near(
      "their values", stored.map { $0.quantity.doubleValue(for: .meter()) },
      (0..<200).map { 1.5 + Double($0) / 1000 })

    let some = Array(ids.prefix(3))
    let deleted = try await health.delete(type: "height", ids: some + [UUID().uuidString])
    c.same("deleting three and an unknown id counts three", deleted, 3)
    let again = try await health.delete(type: "height", ids: some)
    c.same("deleting them again counts none", again, 0)
    let wrong = try await health.delete(type: "weight", ids: [ids[5]])
    stored = try await found()
    c.same("an id of another type is not deleted", [wrong, stored.count], [0, 197])
    c.skip("another app's data is not deleted", Other.covers("check"))
  }

  // MARK: Paging

  static func paging(_ c: Checks) async throws {
    let first = at("2024-07-01T00:00:00Z")
    let many = (0..<10_000).map { index in
      Plain.quantity(
        .heartRate, Double(60 + index % 40), Quantity.perMinute,
        first.addingTimeInterval(Double(index) * 5))
    }
    try await Plain.store.save(many)
    let range = span("2024-07-01T00:00:00Z", "2024-07-02T00:00:00Z", "UTC")
    let ids = many.map(\.uuid.uuidString)

    for order in ["oldest", "newest"] {
      let all = try await pages("heartRate", range, order: order, limit: 1000)
      let expected: [String] = order == "oldest" ? ids : ids.reversed()
      c.holds(
        "10,000 heart rates, \(order) first: each once, in order", all.samples.map(\.id) == expected,
        expected: "10000 in order", got: "\(all.samples.count) samples in \(all.seconds.count) pages")
      let times = all.seconds.map { String(format: "%.2f", $0) }.joined(separator: " ")
      c.holds(
        "10,000 heart rates, \(order) first: seconds for each page",
        (all.seconds.max() ?? 99) < 5, expected: "every page under 5 seconds", got: times)
      let half = all.seconds.count / 2
      let start = all.seconds.prefix(half).max() ?? 0
      let end = all.seconds.dropFirst(half).max() ?? 0
      c.holds(
        "10,000 heart rates, \(order) first: later pages are not slower", end <= start * 3 + 0.5,
        expected: "the second half at most 3 times the first, and half a second",
        got: String(format: "%.2f and %.2f", start, end))
    }
    let latest = try await health.samples(
      AHSamplesQuery(type: "heartRate", range: range, order: "newest", limit: 1))
    c.same("the latest of 10,000", latest.samples.map(\.id), [ids[9999]])
    let minutes = try await buckets("heartRate", range, "PT15M")
    c.same("10,000 heart rates in 96 buckets", minutes.count, 96)
    c.near(
      "the highest and lowest of the first bucket", minutes.first.map { [$0.min, $0.max] } ?? [],
      [60, 99])

    // Five at one moment, with one before and one after.
    let moment = at("2024-07-03T08:00:00Z")
    let ties = [-60.0, 0, 0, 0, 0, 0, 60].enumerated().map { index, seconds in
      Plain.quantity(
        .heartRate, Double(61 + index), Quantity.perMinute, moment.addingTimeInterval(seconds))
    }
    try await Plain.store.save(ties)
    let tied = try await pages("heartRate", day("2024-07-03", "UTC"), order: "oldest", limit: 2)
    c.same(
      "samples at one moment, over page edges", tied.samples.map(\.id).sorted(),
      ties.map(\.uuid.uuidString).sorted())
    let mirrored = try await pages("heartRate", day("2024-07-03", "UTC"), order: "newest", limit: 2)
    c.same(
      "the same, newest first, is the exact reverse", mirrored.samples.map(\.id),
      tied.samples.map(\.id).reversed())

    // Starts that no whole number of milliseconds can hold.
    let fine = (0..<5).map { index in
      Plain.quantity(
        .heartRate, Double(70 + index), Quantity.perMinute,
        at("2024-07-04T08:00:00Z").addingTimeInterval(0.1234567 + Double(index) * 0.0001))
    }
    try await Plain.store.save(fine)
    let exact = try await pages("heartRate", day("2024-07-04", "UTC"), order: "oldest", limit: 1)
    c.same(
      "starts within one millisecond, one a page", exact.samples.map(\.id),
      fine.map(\.uuid.uuidString))

    let page = try await health.samples(
      AHSamplesQuery(type: "heartRate", range: day("2024-07-04", "UTC"), limit: 2))
    try await Plain.store.delete(fine[1])
    let next = try await health.samples(
      AHSamplesQuery(type: "heartRate", range: day("2024-07-04", "UTC"), limit: 2, after: page.next))
    c.same(
      "the last row seen was deleted, the next page still works", next.samples.map(\.id),
      fine[2...3].map(\.uuid.uuidString))
    await c.fails("a cursor used in the other order", .cursorStale) {
      _ = try await health.samples(
        AHSamplesQuery(
          type: "heartRate", range: day("2024-07-04", "UTC"), order: "newest", after: page.next))
    }
  }

  // MARK: Cancelling. Uses the 10,000 heart rates.

  static func cancelling(_ c: Checks) async throws {
    let range = span("2024-07-01T00:00:00Z", "2024-07-02T00:00:00Z", "UTC")
    let endless: Task<Void, any Error> = Task.detached {
      while true {
        _ = try await health.samples(AHSamplesQuery(type: "heartRate", range: range, limit: 1000))
      }
    }
    try await Task.sleep(nanoseconds: 300_000_000)
    let began = Date()
    endless.cancel()
    let result = await outcome(within: 10) { () async throws -> String in
      do {
        try await endless.value
        return "no failure"
      } catch let failure as AHFailure {
        return failure.word.rawValue
      }
    }
    let seconds = Date().timeIntervalSince(began)
    switch result {
    case .success(let word)?: c.same("a running read is cancelled", word, "cancelled")
    case .failure(let error)?: c.same("a running read is cancelled", text(error), "cancelled")
    case nil: c.same("a running read is cancelled", "still running after 10 seconds", "cancelled")
    }
    c.holds(
      "it ends at once", seconds < 1, expected: "under 1 second", got: String(format: "%.3f s", seconds))

    var ends: [String: Int] = [:]
    for step in 0..<30 {
      let read = Task.detached { () async throws -> String in
        do {
          _ = try await health.samples(AHSamplesQuery(type: "heartRate", range: range, limit: 1000))
          return "an answer"
        } catch let failure as AHFailure {
          return failure.word.rawValue
        }
      }
      try await Task.sleep(nanoseconds: UInt64(step) * 3_000_000)
      read.cancel()
      let end = await outcome(within: 10) { try await read.value }
      ends[(try? end?.get()) ?? "never", default: 0] += 1
    }
    let odd = ends.keys.filter { $0 != "cancelled" && $0 != "an answer" }.sorted()
    c.same("30 reads cancelled at different moments all end, as cancelled or answered", odd, [])
    let after = try await samples("heartRate", day("2024-07-03", "UTC"))
    c.same("a read after all that works", after.count, 7)
  }

  // MARK: Watching

  private final class Heard: @unchecked Sendable {
    private let lock = NSLock()
    private var words: [String] = []
    func add(_ word: String) { lock.withLock { words.append(word) } }
    var all: [String] { lock.withLock { words } }
  }

  static func watching(_ c: Checks) async throws {
    let heard = Heard()
    let listener = Task.detached {
      for await word in health.watch(["weight", "nonsense"]) { heard.add(word) }
    }
    defer { listener.cancel() }
    // An observer may speak once when it starts.
    try await Task.sleep(nanoseconds: 1_500_000_000)
    let before = heard.all.count
    try await Plain.store.save(
      Plain.quantity(.bodyMass, 77, .gramUnit(with: .kilo), at("2024-05-02T08:00:00Z")))
    let began = Date()
    while heard.all.count == before, Date().timeIntervalSince(began) < 15 {
      try await Task.sleep(nanoseconds: 100_000_000)
    }
    c.holds(
      "a new weight is announced", heard.all.count > before, expected: "weight within 15 seconds",
      got: "\(heard.all.count - before) times")
    c.same("and only its type is named", Set(heard.all).subtracting(["weight"]), [])
    c.skip("what another app adds and deletes", Other.covers("changes"))
    c.skip("changes from a watch or another app in the background", "needs a real iPhone")
  }

  // MARK: ECG, heartbeats, rings and profile

  static func others(_ c: Checks) async throws {
    let electrocardiograms = try await Plain.samples(
      HKObjectType.electrocardiogramType(), matching: nil)
    let read = try await health.samples(AHSamplesQuery(type: "electrocardiogram", limit: 1000))
    c.same("as many ECGs as HealthKit has", read.samples.count, electrocardiograms.count)
    if electrocardiograms.isEmpty {
      c.skip("the voltages of an ECG", "no app may write an ECG, needs a real iPhone with a watch")
    }
    for type in ["electrocardiogram", "heartbeat"] {
      await c.fails("the series of an unknown \(type)", .notFound) {
        _ = try await health.series(type: type, id: UUID().uuidString, limit: nil, after: nil)
      }
    }
    await c.fails("a series of steps", .invalid) {
      _ = try await health.series(type: "steps", id: UUID().uuidString, limit: nil, after: nil)
    }

    let start = at("2025-05-16T08:00:00Z")
    do {
      let seed = try await Plain.heartbeats(start: start, [0.5, 1.25, -3.5, 4.25, 5])
      let listed = try await samples("heartbeat", day("2025-05-16", "UTC"))
      c.same(
        "known heartbeats", listed.map { "\($0.id) \(text($0.value))" }, ["\(seed.uuid.uuidString) 5.0"])
      var points: [AHSeriesPoint] = []
      var after: String?
      repeat {
        let page = try await health.series(
          type: "heartbeat", id: seed.uuid.uuidString, limit: 2, after: after)
        points += page.points
        after = page.next
      } while after != nil && points.count < 20
      c.near("their seconds, in pages of two", points.map(\.atSeconds), [0.5, 1.25, 3.5, 4.25, 5])
      c.same("the missed beats", points.map(\.gap), [false, false, true, false, false])
    } catch where !(error is AHFailure) {
      c.skip("known heartbeats", "HealthKit did not store them: " + text(error))
    }

    let calendar = Calendar(identifier: .gregorian)
    func component(_ day: Int) -> DateComponents {
      DateComponents(calendar: calendar, era: 1, year: 2025, month: 1, day: day)
    }
    let summaries = try await Plain.activitySummaries(from: component(1), to: component(31))
    let rings = try await health.rings(from: "2025-01-01", to: "2025-01-31")
    c.same("as many days with rings as HealthKit has", rings.count, summaries)
    if summaries == 0 {
      c.skip("the numbers of the rings", "no app may write them, needs a real iPhone with a watch")
    }
    await c.fails("rings over 367 days", .tooLarge) {
      _ = try await health.rings(from: "2024-01-01", to: "2025-01-01")
    }

    let profile = try await health.profile()
    let birth = (try? Plain.store.dateOfBirthComponents()).flatMap { parts -> String? in
      guard let year = parts.year, let month = parts.month, let day = parts.day else { return nil }
      return String(format: "%04d-%02d-%02d", year, month, day)
    }
    let sexes: [HKBiologicalSex: String] = [.female: "female", .male: "male", .other: "other"]
    let groups: [HKBloodType: String] = [
      .aPositive: "A+", .aNegative: "A-", .bPositive: "B+", .bNegative: "B-", .abPositive: "AB+",
      .abNegative: "AB-", .oPositive: "O+", .oNegative: "O-",
    ]
    let sex = (try? Plain.store.biologicalSex()).flatMap { sexes[$0.biologicalSex] }
    let blood = (try? Plain.store.bloodType()).flatMap { groups[$0.bloodType] }
    c.same(
      "birth date, sex and blood type, none when not set",
      [profile.birthDate, profile.sex, profile.bloodType].map { $0 ?? "none" },
      [birth, sex, blood].map { $0 ?? "none" })
  }

  /// Facts the design rests on that one simulator cannot show.
  static func beyond(_ c: Checks) async throws {
    let why = "needs a real iPhone"
    c.skip("totals of two apps", Other.covers("check"))
    c.skip("totals count a phone and a watch once", why)
    c.skip("no protected data while locked: `locked`", why)
    c.skip("a device policy: `restricted`", why)
    c.skip("two devices record the same stand hour", why)
    c.skip("sleep sessions against the Health app on real nights", why)
  }
}
