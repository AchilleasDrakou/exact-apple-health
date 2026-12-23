import AppleHealthCore
import CoreLocation
import Foundation
import HealthKit

// Workouts and routes, read and written.

enum WorkoutChecks {
  private static func event(
    _ type: HKWorkoutEventType, _ start: Date, _ seconds: TimeInterval = 0
  ) -> HKWorkoutEvent {
    HKWorkoutEvent(
      type: type, dateInterval: DateInterval(start: start, duration: seconds), metadata: nil)
  }

  private static func summary(_ workout: AHWorkout) -> String {
    [
      workout.id, workout.activity, "\(workout.start)", "\(workout.end)",
      "indoor \(text(workout.indoor.map { "\($0)" }))", workout.zone ?? "none",
      "manual \(workout.manual)",
    ].joined(separator: " ")
  }

  private static func numbers(_ workouts: [AHWorkout]) -> [Double?] {
    Array(workouts.map { [$0.duration, $0.energy, $0.distance] }.joined())
  }

  private static func read(_ range: AHRange) async throws -> [AHWorkout] {
    try await health.workouts(AHWorkoutsQuery(range: range)).workouts
  }

  static func reading(_ c: Checks) async throws {
    let start = at("2025-04-05T08:00:00+02:00")
    let end = at("2025-04-05T08:40:00+02:00")
    func minute(_ minute: Double) -> Date { start.addingTimeInterval(minute * 60) }
    let route = (0..<5).map { index in
      Plain.point(48.85 + Double(index) * 0.001, 2.35, minute(Double(index) + 1))
    }
    let second = [
      Plain.point(48.86, 2.36, minute(20)),
      Plain.point(48.861, 2.361, minute(21), altitude: 40, vertical: -1, course: -1, speed: -1),
    ]
    let run = try await Plain.run(
      start: start, end: end, kilocalories: 400, metres: 6000,
      events: [
        event(.lap, start, 600), event(.segment, minute(12), 600), event(.marker, minute(35)),
      ], metadata: [HKMetadataKeyTimeZone: paris, HKMetadataKeyIndoorWorkout: false],
      routes: [route, second])
    let id = run.workout.uuid.uuidString

    let page = try await health.workouts(AHWorkoutsQuery(range: day("2025-04-05")))
    c.same(
      "a known run", page.workouts.map(summary),
      ["\(id) running \(ms(start)) \(ms(end)) indoor false Europe/Paris manual false"])
    c.near("its duration, energy and distance", numbers(page.workouts), [2400, 400, 6000])
    c.same(
      "the units of the page", [page.durationUnit, page.energyUnit, page.distanceUnit],
      ["s", "kcal", "m"])
    let events = (page.workouts.first?.events ?? []).sorted { $0.start < $1.start }
    c.same(
      "its events", events.map { "\($0.type) \($0.start) \($0.end)" },
      [
        "lap \(ms(start)) \(ms(minute(10)))", "segment \(ms(minute(12))) \(ms(minute(22)))",
        "marker \(ms(minute(35))) \(ms(minute(35)))",
      ])

    try await points(c, id: id, first: route, second: second)

    // Over midnight, with a pause of ten minutes.
    let late = at("2025-04-06T23:50:00+02:00")
    let paused = try await Plain.run(
      start: late, end: at("2025-04-07T00:30:00+02:00"), kilocalories: 200, metres: 3000,
      events: [
        event(.pause, late.addingTimeInterval(600)), event(.resume, late.addingTimeInterval(1200)),
      ], metadata: [:], routes: [])
    let sixth = try await read(day("2025-04-06"))
    c.same("a run over midnight is on the day it starts", sixth.map(\.id), [paused.workout.uuid.uuidString])
    c.near("a pause is not in the duration", sixth.map(\.duration), [1800])
    c.saw(
      "energy and distance of samples that run through a pause, seeded as 200 and 3000",
      numbers(sixth).dropFirst().map { text($0) }.joined(separator: " and "))

    // Saved the way apps did before workout builders, with totals and no samples.
    let old = HKWorkout(
      activityType: .cycling, start: at("2025-04-07T10:00:00+02:00"),
      end: at("2025-04-07T10:30:00+02:00"), workoutEvents: nil,
      totalEnergyBurned: HKQuantity(unit: .kilocalorie(), doubleValue: 250),
      totalDistance: HKQuantity(unit: .meter(), doubleValue: 5000), metadata: nil)
    try await Plain.store.save(old)
    let seventh = try await read(day("2025-04-07"))
    c.same("the next day has only its own", seventh.map(\.id), [old.uuid.uuidString])
    c.near("an old workout: duration, energy and distance", numbers(seventh), [1800, 250, 5000])
    let stored = try await Plain.samples(
      HKObjectType.workoutType(), old.startDate, old.endDate
    ).first as? HKWorkout
    let energy = stored?.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()
    c.saw("an old workout has statistics of its own", energy == nil ? "no" : "yes")

    for order in ["oldest", "newest"] {
      var ids: [String] = []
      var after: String?
      repeat {
        let page = try await health.workouts(
          AHWorkoutsQuery(
            range: span("2025-04-05T00:00:00+02:00", "2025-04-08T00:00:00+02:00"), order: order,
            limit: 1, after: after))
        ids += page.workouts.map(\.id)
        after = page.next
      } while after != nil && ids.count < 10
      let all = [id, paused.workout.uuid.uuidString, old.uuid.uuidString]
      c.same("pages of one, \(order) first", ids, order == "oldest" ? all : all.reversed())
    }
    c.skip(
      "workout totals when only workouts may be read",
      "an app always sees what it wrote itself, needs data from a second app")
  }

  // MARK: Routes

  private static func line(_ point: AHRoutePoint) -> String {
    let numbers = [
      point.altitudeMeters, point.horizontalAccuracyMeters, point.verticalAccuracyMeters,
      point.metersPerSecond, point.courseDegrees,
    ]
    let position = [point.latitude, point.longitude].map { String(format: "%.6f", $0) }
    return "\(point.part) \(point.at) \(position.joined(separator: " ")) "
      + numbers.map { $0.map { String(format: "%.3f", $0) } ?? "none" }.joined(separator: " ")
  }

  private static func points(
    _ c: Checks, id: String, first: [CLLocation], second: [CLLocation]
  ) async throws {
    let expected =
      first.map { point in
        "0 \(ms(point.timestamp)) \(String(format: "%.6f", point.coordinate.latitude)) 2.350000"
          + " 35.000 5.000 3.000 2.500 90.000"
      } + [
        "1 \(ms(second[0].timestamp)) 48.860000 2.360000 35.000 5.000 3.000 2.500 90.000",
        "1 \(ms(second[1].timestamp)) 48.861000 2.361000 none 5.000 none none none",
      ]
    let whole = try await health.route(id: id, limit: nil, after: nil)
    c.same(
      "a route in two parts, values the sensor marked as not valid are none", whole.points.map(line),
      expected)
    var paged: [String] = []
    var after: String?
    var calls = 0
    repeat {
      let page = try await health.route(id: id, limit: 2, after: after)
      paged += page.points.map(line)
      after = page.next
      calls += 1
    } while after != nil && calls < 20
    c.same("the same route in pages of two", paged, expected)
    c.same("the number of pages", calls, 4)
    await c.fails("the route of an unknown workout", .notFound) {
      _ = try await health.route(id: UUID().uuidString, limit: nil, after: nil)
    }
    await c.fails("an id that is not a UUID", .invalid) {
      _ = try await health.route(id: "first", limit: nil, after: nil)
    }

    let start = at("2025-04-09T08:00:00+02:00")
    do {
      let run = try await Plain.run(
        start: start, end: start.addingTimeInterval(1200), kilocalories: 100, metres: 1500,
        events: [], metadata: [:],
        routes: [[
          Plain.point(48.85, 2.35, start.addingTimeInterval(60)),
          Plain.point(0, 0, start.addingTimeInterval(120), horizontal: -1),
          Plain.point(48.852, 2.35, start.addingTimeInterval(180)),
        ]])
      let route = try await health.route(
        id: run.workout.uuid.uuidString, limit: nil, after: nil)
      c.same(
        "a point without a valid position is left out", route.points.map(\.at),
        [ms(start) + 60_000, ms(start) + 180_000])
    } catch where !(error is AHFailure) {
      c.skip(
        "a point without a valid position", "HealthKit did not store one: " + text(error))
    }
  }

  // MARK: Writing

  static func writing(_ c: Checks, tag: String) async throws {
    let start = at("2025-04-10T09:00:00+02:00")
    let end = at("2025-04-10T09:45:00+02:00")
    func plain() async throws -> [HKWorkout] {
      try await Plain.samples(HKObjectType.workoutType(), start, end).compactMap { $0 as? HKWorkout }
    }
    func parts() async throws -> [Int] {
      [
        try await Plain.quantities(.activeEnergyBurned, start, end).count,
        try await Plain.quantities(.distanceWalkingRunning, start, end).count,
      ]
    }
    func save(energy: Double, version: Double) async throws -> String? {
      try await health.saveWorkout(
        AHWorkoutInit(
          activity: "running", start: ms(start), end: ms(end), energy: energy, distance: 7000,
          indoor: true, zone: paris, manual: true, syncId: "run-\(tag)", syncVersion: version,
          metadata: [AHMetadata(key: "note", value: "store check")]))
    }
    func totals(_ workout: HKWorkout?) -> [Double?] {
      [
        workout?.duration,
        workout?.statistics(for: HKQuantityType(.activeEnergyBurned))?.sumQuantity()?
          .doubleValue(for: .kilocalorie()),
        workout?.statistics(for: HKQuantityType(.distanceWalkingRunning))?.sumQuantity()?
          .doubleValue(for: .meter()),
      ]
    }

    let first = try await save(energy: 320, version: 1)
    var found = try await plain()
    c.same(
      "a saved run",
      found.map {
        "\($0.uuid.uuidString) \($0.workoutActivityType.rawValue) \(ms($0.startDate)) \(ms($0.endDate))"
      }, ["\(first ?? "none") 37 \(ms(start)) \(ms(end))"])
    c.near(
      "duration, energy and distance, whose samples start with the workout", totals(found.first),
      [2700, 320, 7000])
    let metadata = found.first?.metadata ?? [:]
    c.same(
      "its metadata",
      [
        "indoor \(metadata[HKMetadataKeyIndoorWorkout] as? Bool ?? false)",
        "manual \(metadata[HKMetadataKeyWasUserEntered] as? Bool ?? false)",
        "zone \(metadata[HKMetadataKeyTimeZone] as? String ?? "none")",
        "note \(metadata["note"] as? String ?? "none")",
        "sync \(metadata[HKMetadataKeySyncIdentifier] as? String ?? "none")",
      ],
      ["indoor true", "manual true", "zone Europe/Paris", "note store check", "sync run-\(tag)"])

    let second = try await save(energy: 330, version: 2)
    found = try await plain()
    var samples = try await parts()
    c.same("a higher syncVersion replaces the run", found.map(\.uuid.uuidString), [second ?? "none"])
    c.same("and its energy and distance", samples, [1, 1])
    c.near("the new energy", found.map { totals($0)[1] }, [330])

    let deleted = try await health.delete(type: "workouts", ids: [second ?? ""])
    found = try await plain()
    samples = try await parts()
    c.same(
      "deleting it deletes its energy and distance, and counts one", [deleted, found.count] + samples,
      [1, 0, 0, 0])

    for (activity, id) in [
      ("cycling", HKQuantityTypeIdentifier.distanceCycling), ("swimming", .distanceSwimming),
    ] {
      let begin = at("2025-04-11T09:00:00+02:00")
      let finish = begin.addingTimeInterval(1800)
      _ = try await health.saveWorkout(
        AHWorkoutInit(activity: activity, start: ms(begin), end: ms(finish), distance: 1200))
      let saved = try await Plain.quantities(id, begin, finish)
      c.near(
        "\(activity) saves its own kind of distance",
        saved.map { $0.quantity.doubleValue(for: .meter()) }, [1200])
    }
    await c.fails("a distance for yoga", .invalid) {
      _ = try await health.saveWorkout(
        AHWorkoutInit(activity: "yoga", start: ms(start), end: ms(end), distance: 100))
    }
    await c.fails("an unknown activity", .invalid) {
      _ = try await health.saveWorkout(
        AHWorkoutInit(activity: "juggling", start: ms(start), end: ms(end)))
    }
    c.skip("a workout saved while locked", "a simulator does not lock Health data, needs a real iPhone")
  }
}
