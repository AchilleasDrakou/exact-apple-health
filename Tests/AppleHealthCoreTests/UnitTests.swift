import Foundation
import HealthKit
import Testing

@testable import AppleHealthCore

private let junk = [
  "", "%", "kg/", "calorie", "count/", "🔥", String(repeating: "k", count: 10_000),
]

@Suite struct UnitTests {
  // Fails if a unit reaches the store before its family is checked against the type.
  @Test func everyBadUnitIsTyped() async {
    let store = FakeStore()
    let health = makeHealth(store)
    let range = AHRange(date: "2026-10-12")
    var wrong: [String] = []
    for type in AHType.all {
      let totals = type.allows(.statistics)
      let samples = type.allows(.samples)
      guard totals || samples else { continue }
      let family = type.unit?.family
      let others = AHUnit.allCases.filter { $0.family != family }.map(\.rawValue)
      for word in others + junk {
        var words: [AHFailure.Word?] = []
        if totals {
          let query = AHStatisticsQuery(type: type.word, range: range, unit: word)
          words.append(await failureWord { try await health.statistics(query) })
        }
        if samples {
          let query = AHSamplesQuery(type: type.word, unit: word)
          words.append(await failureWord { try await health.samples(query) })
          let changes = AHChangesQuery(type: type.word, unit: word)
          words.append(await failureWord { try await health.changes(changes) })
        }
        if words.contains(where: { $0 != .invalid }) {
          wrong.append("\(type.word) \(word.prefix(20))")
        }
      }
      if type.allows(.save), type.identifier != nil {
        for word in others + junk {
          let draft = AHSampleInit(type: type.word, start: october(12), value: 1, unit: word)
          let got = await failureWord { try await health.save([draft]) }
          if got != .invalid { wrong.append("save \(type.word) \(word.prefix(20))") }
        }
      }
    }
    #expect(wrong.isEmpty, "\(wrong.count) accepted, such as \(wrong.prefix(5))")
    #expect(store.log.isEmpty)
  }

  // Fails if a type's unit, or a word in its family, is one HealthKit would raise on.
  @Test func everyAllowedUnitFitsItsType() throws {
    var checked = 0
    for type in AHType.all {
      guard let identifier = type.identifier else { continue }
      let quantity = HKQuantityType(HKQuantityTypeIdentifier(rawValue: identifier))
      let own = try #require(type.unit)
      for unit in AHUnit.allCases where unit.family == own.family {
        #expect(quantity.is(compatibleWith: unit.hk), "\(type.word) in \(unit.rawValue)")
      }
      checked += 1
    }
    #expect(checked == 75)
  }

  // Fails if anything builds a unit from text, which raises an exception Swift cannot catch.
  @Test func noUnitStringParsing() throws {
    var read = 0
    for folder in ["Sources", "apple", "exact3"] {
      let root = repository.appendingPathComponent(folder)
      for path in try FileManager.default.subpathsOfDirectory(atPath: root.path)
      where path.hasSuffix(".swift") {
        let source = try String(contentsOf: root.appendingPathComponent(path), encoding: .utf8)
        #expect(!source.contains("HKUnit(from:"), "\(path)")
        #expect(!source.contains("unitFromString"), "\(path)")
        read += 1
      }
    }
    #expect(read > 5)
  }

  // Fails if `apple.statistics` is passed to HealthKit without checking whether the quantity adds up.
  @Test func statisticsWordMustFitStyle() async {
    let store = FakeStore()
    let health = makeHealth(store)
    let range = AHRange(date: "2026-10-12")
    let cases = [
      ("heartRate", "cumulativeSum"), ("steps", "discreteMin"), ("steps", "discreteAverage"),
      ("steps", "discreteMax"), ("steps", "mostRecent"), ("weight", "median"),
    ]
    for (type, statistics) in cases {
      let query = AHStatisticsQuery(type: type, range: range, appleStatistics: statistics)
      let word = await failureWord { try await health.statistics(query) }
      #expect(word == .invalid, "\(statistics) on \(type)")
    }
    #expect(store.totalsCalls.isEmpty)
  }

  @Test func appleStatisticsPicksWhatValueHolds() async throws {
    let store = FakeStore()
    store.add(
      "heartRate",
      [sample(1, october(12, 8), value: 60), sample(2, october(12, 9), value: 90)])
    let health = makeHealth(store)
    let expected = [
      ("discreteAverage", 75.0), ("discreteMin", 60), ("discreteMax", 90), ("mostRecent", 90),
    ]
    for (statistics, value) in expected {
      let answer = try await health.statistics(
        AHStatisticsQuery(
          type: nil, range: AHRange(date: "2026-10-12"),
          appleQuantityType: "HKQuantityTypeIdentifierHeartRate", appleStatistics: statistics))
      #expect(answer.buckets.first?.value == value, "\(statistics)")
      #expect(answer.type == "HKQuantityTypeIdentifierHeartRate")
    }
  }

  @Test func appleOptionsNameTheQuantityAndUnit() async throws {
    let store = FakeStore()
    let health = makeHealth(store)
    let range = AHRange(date: "2026-10-12")
    let wins = try await health.statistics(
      AHStatisticsQuery(
        type: "steps", range: range,
        appleQuantityType: "HKQuantityTypeIdentifierBodyMass", appleUnit: "lb"))
    #expect(wins.type == "HKQuantityTypeIdentifierBodyMass")
    #expect(wins.unit == "lb")
    #expect(store.totalsCalls.map(\.type) == ["weight"])
    let refused = [
      AHStatisticsQuery(type: "weight", range: range, unit: "kg", appleUnit: "lb"),
      AHStatisticsQuery(type: nil, range: range),
      AHStatisticsQuery(
        type: nil, range: range, appleQuantityType: "HKQuantityTypeIdentifierUVExposure"),
    ]
    for query in refused {
      let word = await failureWord { try await health.statistics(query) }
      #expect(word == .invalid)
    }
  }

  @Test func answersNameTheUnitAndAskTheStoreForIt() async throws {
    let store = FakeStore()
    let health = makeHealth(store)
    let range = AHRange(date: "2026-10-12")
    let canonical = try await health.statistics(
      AHStatisticsQuery(type: "caffeine", range: range))
    #expect(canonical.unit == "g")
    let milligrams = try await health.statistics(
      AHStatisticsQuery(type: "caffeine", range: range, unit: "mg"))
    #expect(milligrams.unit == "mg")
    #expect(store.totalsCalls.map(\.unit) == [.gram, .milligram])
  }
}
