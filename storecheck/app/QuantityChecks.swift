@testable import AppleHealthCore
import Foundation
import HealthKit

// Every type with a number: read, written, in its units, and with units that do not fit.

enum QuantityChecks {
  /// The unit words of docs/API.md, one line for each kind of quantity.
  private static let families = [
    ["count"],
    ["m", "km", "cm", "in", "ft", "mi"],
    ["kg", "g", "mg", "mcg", "lb", "oz", "st"],
    ["kcal", "kJ", "J"],
    ["min", "s", "ms", "hr"],
    ["count/min", "count/s"],
    ["percent", "fraction"],
    ["degC", "degF"],
    ["mmHg", "kPa"],
    ["mg/dL", "mmol/L"],
    ["IU"], ["mL", "L", "fl_oz_us"], ["L/min"], ["ml/(kg*min)"], ["dBASPL"], ["W"],
    ["m/s", "km/hr", "mi/hr"],
  ]

  private static let nonsense = [
    "", " ", "%", "kg/", "count/", "calorie", "cal", "day", "KG", "kg ", "m/s/", "null", "\u{1F34E}",
    String(repeating: "m", count: 10_000),
  ]

  /// The table in Seed.swift is written by hand from docs/API.md. This says when the two part.
  static func catalogue(_ c: Checks) async throws {
    func line(_ word: String, _ id: String, _ unit: String, _ sums: Bool, _ saves: Bool) -> String {
      "\(word) \(id) \(unit) \(sums ? "sum" : "average") \(saves ? "saved" : "read only")"
    }
    var table = Quantity.all.map { line($0.word, $0.id.rawValue, $0.ownUnit, $0.sums, $0.saves) }
    for (word, id) in [
      ("bloodPressureSystolic", HKQuantityTypeIdentifier.bloodPressureSystolic),
      ("bloodPressureDiastolic", HKQuantityTypeIdentifier.bloodPressureDiastolic),
    ] {
      table.append(line(word, id.rawValue, "mmHg", false, false))
    }
    let catalogue = AHType.all.compactMap { type in
      type.identifier.map { line(type.word, $0, type.unit?.rawValue ?? "none", type.sums, type.saves) }
    }
    c.same("the table holds 75 quantities", table.count, 75)
    c.same("the table and the catalogue agree", catalogue.sorted(), table.sorted())
  }

  static func reading(_ c: Checks) async throws {
    let start = at("2025-02-03T08:00:00+01:00")
    let range = day("2025-02-03")
    for row in Quantity.all {
      guard Plain.mayWrite(row.id) else {
        await c.attempt("\(row.word): nothing recorded") {
          let count = try await samples(row.word, range).count
          let value = try await buckets(row.word, range).first?.value
          c.same(
            "\(row.word): nothing recorded reads as nothing", "\(count) samples, value \(text(value))",
            "0 samples, value none")
        }
        c.skip("\(row.word): a known sample", "no app may write this type, needs a real iPhone")
        continue
      }
      await c.attempt("\(row.word): a known sample") {
        let seed = row.sample(at: start)
        try await Plain.store.save(seed)

        let page = try await health.samples(AHSamplesQuery(type: row.word, range: range))
        c.same(
          "\(row.word): id, dates, source and unit",
          "\(page.samples.map(identity)) \(page.unit ?? "none")", "\([identity(seed)]) \(row.ownUnit)")
        c.near("\(row.word): value in \(row.ownUnit)", page.samples.first?.value, row.own)
        if let unit = row.otherUnit {
          let other = try await samples(row.word, range, unit: unit)
          c.near("\(row.word): value in \(unit)", other.first?.value, row.other)
        }
        let totals = try await buckets(row.word, range).map { [$0.value, $0.min, $0.max, $0.latest] }
        let own: [Double?] = [row.own, row.own, row.own, row.own]
        c.near(
          "\(row.word): the day's value, min, max and latest", Array(totals.joined()),
          row.sums ? [row.own, nil, nil, nil] : own)
      }
    }
  }

  private static func identity(_ sample: AHSample) -> String {
    "\(sample.id) \(sample.start) \(sample.end) \(sample.apple.sourceBundleId ?? "none")"
      + " \(sample.source ?? "none") manual \(sample.manual)"
  }

  private static func identity(_ seed: HKSample) -> String {
    let source = HKSource.default()
    return "\(seed.uuid.uuidString) \(ms(seed.startDate)) \(ms(seed.endDate))"
      + " \(source.bundleIdentifier) \(source.name) manual false"
  }

  static func writing(_ c: Checks) async throws {
    let start = at("2025-02-04T08:00:00+01:00")
    for row in Quantity.all where row.saves {
      await c.attempt("\(row.word): saved") {
        let end = start.addingTimeInterval(row.seconds)
        let categories = ["insulin": "basal", "bloodGlucose": "beforeMeal"]
        let ids = try await health.save([
          AHSampleInit(
            type: row.word, start: ms(start), end: ms(end), value: row.other ?? row.own,
            unit: row.otherUnit ?? row.ownUnit, category: categories[row.word], zone: paris,
            manual: true, metadata: [AHMetadata(key: "note", value: "store check")])
        ])
        let found = try await Plain.quantities(row.id, start, start.addingTimeInterval(3600))
        c.same(
          "\(row.word): saved id and dates",
          found.map { "\($0.uuid.uuidString) \(ms($0.startDate)) \(ms($0.endDate))" },
          ids.map { "\($0) \(ms(start)) \(ms(end))" })
        c.near(
          "\(row.word): saved value", found.first?.quantity.doubleValue(for: row.unit), row.value)
        let metadata = found.first?.metadata ?? [:]
        c.same(
          "\(row.word): saved metadata",
          [
            "manual \(metadata[HKMetadataKeyWasUserEntered] as? Bool ?? false)",
            "zone \(metadata[HKMetadataKeyTimeZone] as? String ?? "none")",
            "note \(metadata["note"] as? String ?? "none")",
            "reason \(metadata[HKMetadataKeyInsulinDeliveryReason] as? Int ?? 0)",
            "meal \(metadata[HKMetadataKeyBloodGlucoseMealTime] as? Int ?? 0)",
          ],
          [
            "manual true", "zone Europe/Paris", "note store check",
            "reason \(row.word == "insulin" ? 1 : 0)", "meal \(row.word == "bloodGlucose" ? 1 : 0)",
          ])
      }
    }
  }

  /// The samples that `reading` left on 3 February, in the units it did not ask for.
  static func units(_ c: Checks) async throws {
    let table: [(String, String, Double)] = [
      ("distance", "km", 1.609344), ("distance", "cm", 160_934.4), ("distance", "in", 63_360),
      ("distance", "ft", 5280), ("weight", "g", 80_000), ("weight", "mg", 80_000_000),
      ("weight", "mcg", 80_000_000_000), ("weight", "oz", 2821.916955966433),
      ("weight", "st", 12.597843553421574), ("activeEnergy", "J", 418_400),
      ("runningGroundContactTime", "min", 0.004), ("runningGroundContactTime", "hr", 1.0 / 15_000),
      ("water", "L", 0.25), ("runningSpeed", "mi/hr", 5.592340730136006),
      ("caffeine", "kg", 0.000095), ("caffeine", "mcg", 95_000),
    ]
    for (word, unit, value) in table {
      await c.attempt("\(word) in \(unit)") {
        let found = try await samples(word, day("2025-02-03"), unit: unit)
        c.near("\(word) in \(unit)", found.first?.value, value)
      }
    }
  }

  static func badUnits(_ c: Checks) async throws {
    var types: [(word: String, unit: String?)] = Quantity.all.map { ($0.word, $0.ownUnit) }
    types += [
      ("bloodPressureSystolic", "mmHg"), ("bloodPressureDiastolic", "mmHg"),
      ("mindfulMinutes", "min"), ("standHours", "count"), ("electrocardiogram", "count/min"),
      ("heartbeat", "count"), ("sleep", nil), ("bloodPressure", nil), ("food", nil),
    ]
    for (word, own) in types {
      let allowed = families.first { $0.contains(own ?? "none") } ?? []
      let bad: [String] = families.joined().filter { !allowed.contains($0) } + nonsense
      var wrong: [String] = []
      for unit in bad {
        do {
          _ = try await health.samples(AHSamplesQuery(type: word, unit: unit))
          wrong.append("\(unit.prefix(20)) was taken")
        } catch let failure as AHFailure where failure.word == .invalid {
          continue
        } catch {
          wrong.append("\(unit.prefix(20)) gave \(text(error))")
        }
      }
      c.same("\(word): \(bad.count) units that do not fit are invalid", wrong, [])
    }
    let start = ms("2025-02-05T08:00:00+01:00")
    for (word, unit) in [("weight", "%"), ("weight", "count"), ("steps", "kg"), ("bodyFat", "%")] {
      await c.fails("saving \(word) in \(unit)", .invalid) {
        _ = try await health.save([AHSampleInit(type: word, start: start, value: 1, unit: unit)])
      }
    }
    await c.fails("saving a value without a unit", .invalid) {
      _ = try await health.save([AHSampleInit(type: "weight", start: start, value: 80)])
    }
    await c.fails("statistics of heart rate in kg", .invalid) {
      _ = try await buckets("heartRate", day("2025-02-05"), unit: "kg")
    }
  }

  /// HealthKit's own limits on how long a sample of a type may last.
  static func durations(_ c: Checks) async throws {
    let start = at("2024-05-25T08:00:00+02:00")
    var limited: [String] = []
    for row in Quantity.all where row.saves {
      let type = HKQuantityType(row.id)
      guard type.isMaximumDurationRestricted else { continue }
      limited.append("\(row.word) \(type.maximumAllowedDuration) s")
      await c.fails("\(row.word): longer than HealthKit allows", .invalid) {
        _ = try await health.save([
          AHSampleInit(
            type: row.word, start: ms(start), end: ms(start) + type.maximumAllowedDuration * 1000 + 1000,
            value: row.own, unit: row.ownUnit, category: row.word == "insulin" ? "basal" : nil)
        ])
      }
    }
    c.saw("types with a longest duration", limited.isEmpty ? "none" : limited.joined(separator: ", "))
  }
}
