import AppleHealthCore
import Foundation
import HealthKit

// What takes two apps. The second one has written its sets from Other.swift, and this one reads them.

enum OtherChecks {
  private static let bundleId = HKSource.default().bundleIdentifier

  private static func from(_ sample: AHSample) -> String {
    "\(sample.source ?? "none") \(sample.apple.sourceBundleId ?? "none")"
  }
  private static let us = "StoreCheck \(bundleId)"
  private static let them = "\(Other.name) \(Other.bundleId)"

  // MARK: Totals

  static func amounts(_ c: Checks) async throws {
    try await Plain.store.save(Other.amounts(Other.ours))
    let day = day("2025-07-01", "UTC")
    for (type, id, unit) in [
      ("steps", HKQuantityTypeIdentifier.stepCount, HKUnit.count()),
      ("activeEnergy", .activeEnergyBurned, .kilocalorie()),
    ] {
      let raw = try await samples(type, day)
      let expected =
        Other.ours.map { (at($0.start), "\($0.value) \(us)") }
        + Other.theirs.map { (at($0.start), "\($0.value) \(them)") }
      c.same(
        "\(type): the samples of both apps, not merged, each with its source",
        raw.map { "\($0.start) \(text($0.value)) \(from($0))" }.sorted(),
        expected.map { "\(ms($0)) \($1)" }.sorted())

      func plain(_ from: Int, _ to: Int) async throws -> Double? {
        let start = at("2025-07-01T00:00:00Z")
        return try await Plain.statistics(
          id, .cumulativeSum, start.addingTimeInterval(Double(from) * 3600),
          start.addingTimeInterval(Double(to) * 3600)
        )?.sumQuantity()?.doubleValue(for: unit)
      }
      let theirs = [
        try await plain(8, 9), try await plain(9, 10), try await plain(10, 11),
        try await plain(11, 12), try await plain(12, 13), try await plain(0, 24),
      ]
      // HealthKit adds up by quarter hours of the clock. In a quarter where the app it prefers recorded
      // anything, the other app's part is left out, even for the minutes that only the other covers.
      // Which app it prefers is not ours to choose, so both answers are here. A plain sum would be 260,
      // 500, 450 and a day of 1370.
      let first = isNear(theirs[0], 160, within: 1e-6)
      c.saw("\(type): the app HealthKit prefers", first ? "the second" : "this one")
      c.near(
        "\(type): HealthKit takes one app in each quarter of an hour", theirs,
        first ? [160, 300, 150, 70, 90, 770] : [100, 200, 400, 70, 90, 860])
      let hours = try await buckets(type, day, "PT1H").map(\.value)
      let whole = try await buckets(type, day).map(\.value)
      c.near("\(type): healthStatistics says the same", Array(hours[8...12]) + whole, theirs)
      c.near(
        "\(type): every other hour is none", Array(hours[..<8]) + Array(hours[13...]),
        [Double?](repeating: nil, count: 19))
      let ten = try await buckets(
        type, span("2025-07-01T10:00:00Z", "2025-07-01T11:00:00Z"), "PT15M")
      c.near(
        "\(type): the quarters of 10:00", ten.map(\.value), [first ? 50 : 300, 100, nil, nil])
      let cut = try await buckets(type, span("2025-07-01T09:00:00Z", "2025-07-01T09:10:00Z"))
      c.near("\(type): up to an edge inside a sample", cut.map(\.value), [first ? 150 : 200])
    }

    // Two apps with different entries, not the same one twice. The rule is the same.
    try await Plain.store.save([
      Plain.quantity(.dietaryWater, 200, .literUnit(with: .milli), at("2025-07-01T08:05:00Z")),
      Plain.quantity(.dietaryWater, 150, .literUnit(with: .milli), at("2025-07-01T08:20:00Z")),
    ])
    let raw = try await samples("water", day)
    c.near("water: 200, 300 and 150 as samples", raw.map(\.value), [200, 300, 150])
    let water = try await buckets("water", day).map(\.value)
    let first = isNear(water.first ?? nil, 450, within: 1e-6)
    c.near(
      "water: of 200 from here and 300 from there in one quarter of an hour, one counts", water,
      [first ? 450 : 350])

    let start = at("2025-07-09T08:00:00Z")
    try await Plain.store.save(
      [30.0, 40].map {
        Plain.quantity(.stepCount, $0, .count(), start, start.addingTimeInterval(600))
      })
    let twice = try await buckets("steps", AHRange(date: "2025-07-09", zone: "UTC")).map(\.value)
    c.near("steps: two samples of one app over the same minutes are added", twice, [70])
  }

  // MARK: Sleep and mindful minutes

  private static func sleep(_ date: String, _ source: String? = nil) async throws -> [String] {
    try await health.sleep(AHSleepQuery(range: day(date, "UTC"), sourceBundleId: source))
      .sessions.map {
        "\($0.source ?? "none") \($0.apple.sourceBundleId ?? "none") asleep \(text($0.asleepMinutes))"
          + " awake \(text($0.awakeMinutes)) in bed \(text($0.inBedMinutes))"
      }
  }

  static func sleep(_ c: Checks) async throws {
    let night: [(String, HKSample)] = [
      ("inBed", Other.stage(.inBed, "2025-07-02T23:00:00Z", "2025-07-03T07:00:00Z")),
      ("unspecified", Other.stage(.asleepUnspecified, "2025-07-02T23:00:00Z", "2025-07-03T07:00:00Z")),
    ]
    try await Plain.store.save(
      night.map(\.1) + [
        Other.stage(.asleepUnspecified, "2025-07-03T14:00:00Z", "2025-07-03T14:30:00Z"),
        Other.stage(.asleepUnspecified, "2025-07-03T23:00:00Z", "2025-07-04T07:00:00Z"),
      ])
    let third = try await sleep("2025-07-03")
    c.same(
      "one night from two apps: the one with stages, not both added, and our nap", third,
      [
        "\(them) asleep 410.0 awake 10.0 in bed 500.0", "\(us) asleep 30.0 awake none in bed none",
      ])
    let own = try await sleep("2025-07-03", bundleId)
    c.same(
      "the same with sourceBundleId of this app", own,
      [
        "\(us) asleep 480.0 awake none in bed 480.0", "\(us) asleep 30.0 awake none in bed none",
      ])
    let other = try await sleep("2025-07-03", Other.bundleId)
    c.same(
      "the same with sourceBundleId of the second app", other,
      ["\(them) asleep 410.0 awake 10.0 in bed 500.0"])
    let fourth = try await sleep("2025-07-04")
    c.same(
      "stages for a quarter of the night do not win", fourth,
      ["\(us) asleep 480.0 awake none in bed none"])
    let raw = try await samples("sleep", span("2025-07-02T20:00:00Z", "2025-07-03T12:00:00Z"))
    c.same(
      "healthSamples has the stages of both",
      raw.map { "\($0.category ?? "none") \(from($0))" }.sorted(),
      (night.map { "\($0.0) \(us)" }
        + ["inBed", "core", "deep", "awake", "rem", "core"].map { "\($0) \(them)" }).sorted())
  }

  static func mindful(_ c: Checks) async throws {
    try await Plain.store.save(Other.mindful("2025-07-05T08:00:00Z", "2025-07-05T08:20:00Z"))
    let whole = try await buckets("mindfulMinutes", day("2025-07-05", "UTC"))
    c.near("20 and 20 minutes from two apps, 10 of them shared, are 30", whole.map(\.value), [30])
    let raw = try await samples("mindfulMinutes", day("2025-07-05", "UTC"))
    c.same(
      "healthSamples has both", raw.map { "\(text($0.value)) \(from($0))" },
      ["20.0 \(us)", "20.0 \(them)"])
  }

  // MARK: Food, workouts and deleting

  private static func food(_ sample: AHSample) -> String {
    let parts = sample.parts.map { "\($0.type) \($0.value) \($0.unit)" }.sorted()
    return "\(sample.name ?? "none"): \(parts.joined(separator: ", "))"
  }

  private static func workouts() async throws -> [AHWorkout] {
    try await health.workouts(AHWorkoutsQuery(range: day("2025-07-07", "UTC"))).workouts
  }

  private static func numbers(_ workouts: [AHWorkout]) -> [String] {
    workouts.map {
      "\($0.activity) \($0.duration) s, energy \(text($0.energy)), distance \(text($0.distance))"
    }
  }

  static func records(_ c: Checks) async throws {
    let foods = try await samples("food", day("2025-07-06", "UTC"))
    c.same(
      "the second app's food, with every part", foods.map(food),
      ["Oatmeal: caffeine 0.095 g, protein 12.5 g, sugar 9.0 g", "Espresso: caffeine 0.06 g"])
    c.same("and its source", foods.map(from), [them, them])
    let found = try await workouts()
    c.same(
      "the second app's workouts, with every total", numbers(found),
      [
        "running 1800.0 s, energy 320.0, distance 5000.0",
        "cycling 1800.0 s, energy 250.0, distance 9000.0",
      ])
    c.same(
      "and their source", found.map { "\($0.source ?? "none") \($0.apple.sourceBundleId ?? "none")" },
      [them, them])
  }

  private static func ids(_ word: String, start: String) async throws -> [String] {
    guard let type = Other.types[word] else { throw Missing(what: word) }
    return try await Plain.samples(type, matching: nil)
      .filter {
        $0.startDate == at(start) && $0.sourceRevision.source.bundleIdentifier == Other.bundleId
      }
      .map(\.uuid.uuidString)
  }

  static func deleting(_ c: Checks) async throws {
    for (word, start) in Other.deleted.sorted(by: { $0.key < $1.key }) {
      let theirs = try await ids(word, start: start)
      c.same("\(word): one sample of the second app", theirs.count, 1)
      let deleted = try await health.delete(type: word, ids: theirs)
      c.same("\(word): deleting it counts 0", deleted, 0)
      let left = try await ids(word, start: start)
      c.same("\(word): and it is still there", left, theirs)
    }
    let steps = try await ids("steps", start: "2025-07-01T12:00:00Z")
    let own = Plain.quantity(.stepCount, 5, .count(), at("2025-07-02T12:00:00Z"))
    try await Plain.store.save(own)
    let both = try await health.delete(type: "steps", ids: steps + [own.uuid.uuidString])
    let left = try await ids("steps", start: "2025-07-01T12:00:00Z")
    c.same("one of ours and one of theirs in one call counts 1", both, 1)
    c.same("theirs is still there", left, steps)
  }

  // MARK: Changes, over two launches

  private struct Place: Codable {
    var next: String
    var doomed: [String]
  }
  private static let places = Report.folder.appendingPathComponent("places.json")

  /// Keeps a cursor for each type, and the ids that the second app will delete.
  static func remember(_ c: Checks) async throws {
    var kept: [String: Place] = [:]
    for (word, start) in Other.deleted {
      let first = try await drain(word, start: ms("2025-07-01T00:00:00Z"))
      let doomed = try await ids(word, start: start)
      let seen = first.samples.map(\.id) + first.workouts.map(\.id)
      c.same("\(word): the first call has the second app's sample", doomed.filter(seen.contains), doomed)
      kept[word] = Place(next: first.next, doomed: doomed)
    }
    try JSONEncoder().encode(kept).write(to: places)
  }

  static func changes(_ c: Checks) async throws {
    guard let data = try? Data(contentsOf: places) else {
      throw Missing(what: "run -other check first, then -other change in the second app")
    }
    let kept = try JSONDecoder().decode([String: Place].self, from: data)
    for (word, place) in kept.sorted(by: { $0.key < $1.key }) {
      let new = try await drain(word, after: place.next)
      let starts =
        new.samples.map { "\($0.start) \(from($0))" }
        + new.workouts.map { "\($0.start) \($0.source ?? "none") \($0.apple.sourceBundleId ?? "none")" }
      c.same("\(word): what the second app added", starts, ["\(ms(Other.added[word]!)) \(them)"])
      c.same("\(word): what the second app deleted", new.deleted, place.doomed)
    }
    let hours = try await buckets("steps", day("2025-07-01", "UTC"), "PT1H").map(\.value)
    c.near("the totals follow: 12:00 is gone, 13:00 is new", Array(hours[12...13]), [nil, 45])
  }

  // MARK: Partial access

  /// What to ask for before `-other partial`, and what to leave off on Apple's sheet, for reading and
  /// writing. The rest is allowed.
  private static let allowed = ["steps", "workouts", "protein"]
  private static let refused = ["sugar", "weight", "activeEnergy"]
  private static let neverAsked = ["caffeine", "distance"]

  static func partly(_ c: Checks) async throws {
    let status = try await health.status(
      read: allowed + refused + neverAsked, write: allowed + refused)
    let reads = status.types.map { "\($0.type) \($0.read.rawValue) \(text($0.since)) \($0.complete)" }
    c.same(
      "status: a refused read looks like an allowed one", reads,
      (allowed + refused).map { "\($0) unknown none false" }
        + neverAsked.map { "\($0) prompt none false" })
    c.same(
      "status: a refused write is denied", status.writes.map { "\($0.type) \($0.write.rawValue)" },
      allowed.map { "\($0) granted" } + refused.map { "\($0) denied" })
    await c.fails("saving a refused type", .denied) {
      _ = try await health.save([
        AHSampleInit(type: "weight", start: ms("2025-07-09T08:00:00Z"), value: 70, unit: "kg")
      ])
    }

    let steps = try await buckets("steps", day("2025-07-01", "UTC"))
    c.near("steps are allowed: the second app's day", steps.map(\.value), [600])
    let week = span("2025-07-01T00:00:00Z", "2025-07-09T00:00:00Z", "UTC")
    for type in refused {
      let found = try await samples(type, AHRange())
      let total = try await buckets(type, week)
      let changes = try await drain(type)
      c.same(
        "\(type) is refused: nothing to read, and no failure",
        "\(found.count) samples, total \(text(total.first?.value)), \(changes.samples.count) changes",
        "0 samples, total none, 0 changes")
    }
    await c.fails("caffeine was never asked for", .requestHealthAuthorization) {
      _ = try await samples("caffeine", AHRange())
    }

    let foods = try await samples("food", day("2025-07-06", "UTC"))
    c.same(
      "food: only the allowed part, and no food without one", foods.map(food),
      ["Oatmeal: protein 12.5 g"])
    let protein = try await buckets("protein", day("2025-07-06", "UTC"))
    c.near("its protein counts in the day", protein.map(\.value), [12.5])

    // HealthKit counts the totals as part of the workout.
    c.same(
      "a workout keeps its energy and distance, with energy refused and distance never asked for",
      numbers(try await workouts()),
      [
        "running 1800.0 s, energy 320.0, distance 5000.0",
        "cycling 1800.0 s, energy 250.0, distance 9000.0",
      ])
    let plain = try await Plain.samples(
      HKObjectType.workoutType(), at("2025-07-07T00:00:00Z"), at("2025-07-08T00:00:00Z"))
    c.saw(
      "where HealthKit has the energy of these workouts",
      plain.compactMap { $0 as? HKWorkout }.map {
        let own = $0.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()
        return "statistics \(own.map { "\($0)" } ?? "none"), saved total "
          + ($0.totalEnergyBurned.map { "\($0)" } ?? "none")
      }.joined(separator: "; "))
  }

  // MARK: A limited window, iOS 27

  static func window(_ c: Checks) async throws {
    let types = ["steps", "sleep", "weight", "workouts"]
    let status = try await health.status(read: types, write: [])
    c.saw(
      "since, by type",
      status.types.map { type in
        let since = type.since.map { Date(timeIntervalSince1970: $0 / 1000).formatted(.iso8601) }
        return "\(type.type) \(since ?? "none")"
      }.joined(separator: ", "))
    c.same("nothing is called complete", status.types.map(\.complete), types.map { _ in false })
    c.same("nor granted", status.types.map(\.read.rawValue), types.map { _ in "unknown" })
    guard let since = status.types[0].since else {
      return c.line("a limited window", .fail, expected: "a date", got: "none")
    }
    c.same("every type has the same since", status.types.map(\.since), types.map { _ in since })
    let ago = (Date().timeIntervalSince1970 * 1000 - since) / 86_400_000
    c.holds("since is 30 days ago", ago > 29 && ago < 31.1, expected: "29 to 31", got: "\(ago)")

    // HealthKit shows what ends after since, whole.
    let from = Date(timeIntervalSince1970: since / 1000)
    let written = Other.recent().filter { $0.endDate > from }
    func starts(_ type: HKSampleType) -> [Double] {
      written.filter { $0.sampleType == type }.map { ms($0.startDate) }.sorted()
    }
    let first = Other.midnight(daysAgo: Other.days)
    let today = Other.midnight(daysAgo: 0)
    let all = span(first, today)
    let page = try await health.samples(AHSamplesQuery(type: "steps", range: all, limit: 1000))
    let hours = starts(HKQuantityType(.stepCount))
    c.same("steps: from the hour that since cuts, whole", page.samples.map(\.start), hours)
    c.same("steps: the page has since", page.since, since)
    let open = try await drain("steps")
    c.same("changes: the same steps", open.samples.count, hours.count)
    let weights = try await samples("weight", all)
    c.same("weight: the noons since then", weights.map(\.start), starts(HKQuantityType(.bodyMass)))
    let workouts = try await health.workouts(AHWorkoutsQuery(range: all, limit: 500))
    c.same(
      "workouts: the noons since then", workouts.workouts.map(\.start),
      starts(HKObjectType.workoutType()))
    c.same("workouts: the page has since", workouts.since, since)

    let days = try await health.statistics(
      AHStatisticsQuery(type: "steps", range: all, interval: "P1D"))
    c.same("statistics have since", days.since, since)
    c.near(
      "steps by day: none, then part of a day, then 1440", days.buckets.map(\.value),
      days.buckets.map { day in
        let count = hours.filter { $0 >= day.start && $0 < day.end }.count
        return count == 0 ? nil : Double(count) * 60
      })
    let next = Date(timeIntervalSince1970: ((since / 3_600_000).rounded(.down) + 1) * 3600)
    let rest = try await buckets("steps", span(from, next))
    c.near(
      "a bucket that starts at since has only its share of that hour", rest.map(\.value),
      [next.timeIntervalSince(from) / 60], within: 1e-3)

    let nights = try await health.sleep(
      AHSleepQuery(range: span(Other.midnight(daysAgo: 31), today)))
    c.same("sleep has since", nights.since, since)
    c.near(
      "sleep: a night of 10 hours that since cuts has 8, the later nights are whole",
      nights.sessions.map(\.asleepMinutes), [Double?](repeating: 480, count: 29))
    let old = try await health.sleep(
      AHSleepQuery(range: span(Other.midnight(daysAgo: 40), Other.midnight(daysAgo: 35))))
    c.same("sleep before since: no sessions, and since says why", old.sessions.count, 0)
    c.same("since on that empty answer", old.since, since)

    // This app's own data from before the window.
    let day = Other.midnight(daysAgo: 40)
    let end = day.addingTimeInterval(86_400)
    let own = Plain.quantity(.stepCount, 7, .count(), day, day.addingTimeInterval(600))
    try await Plain.store.save(own)
    let raw = try await samples("steps", span(day, end))
    c.near("this app's own 7 steps from before since are a sample", raw.map(\.value), [7])
    let total = try await buckets("steps", span(day, end))
    c.near("and are not in healthStatistics", total.map(\.value), [nil])
    let plain = try await Plain.statistics(.stepCount, .cumulativeSum, day, end)
    c.saw(
      "HealthKit's own total for that day", text(plain?.sumQuantity()?.doubleValue(for: .count())))
    try await Plain.store.delete(own)
  }
}
