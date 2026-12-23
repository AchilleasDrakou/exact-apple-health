import AppleHealthCore
import Foundation
import HealthKit

/// What the three buttons do.
enum Run {
  private struct Group: Sendable {
    let name: String
    /// A group that takes longer is reported as a failure, and the next one starts.
    var seconds: Double = 30
    let work: @Sendable (Checks) async throws -> Void
  }

  /// In this order: `units` reads what `reading` wrote, `cancelling` what `paging` wrote, and the parity
  /// groups what `lists` wrote.
  private static func groups(tag: String) -> [Group] {
    [
      Group(name: "permissions") { try await StoreChecks.permissions($0) },
      Group(name: "catalogue") { try await QuantityChecks.catalogue($0) },
      Group(name: "quantities: HealthKit writes, we read") { try await QuantityChecks.reading($0) },
      Group(name: "quantities: we write, HealthKit reads") { try await QuantityChecks.writing($0) },
      Group(name: "units") { try await QuantityChecks.units($0) },
      Group(name: "bad units") { try await QuantityChecks.badUnits($0) },
      Group(name: "longest durations") { try await QuantityChecks.durations($0) },
      Group(name: "days and zones") { try await TimeChecks.days($0) },
      Group(name: "months") { try await TimeChecks.months($0) },
      Group(name: "buckets") { try await TimeChecks.edges($0) },
      Group(name: "zero and none") { try await TimeChecks.zero($0) },
      Group(name: "averages") { try await TimeChecks.averages($0) },
      Group(name: "typed-in samples") { try await TimeChecks.manual($0) },
      Group(name: "sleep") { try await RecordChecks.sleep($0) },
      Group(name: "mindful and stand") { try await RecordChecks.mindful($0) },
      Group(name: "blood pressure") { try await RecordChecks.pressure($0, tag: tag) },
      Group(name: "food") { try await RecordChecks.food($0) },
      Group(name: "workouts: HealthKit writes, we read") { try await WorkoutChecks.reading($0) },
      Group(name: "workouts: we write, HealthKit reads") {
        try await WorkoutChecks.writing($0, tag: tag)
      },
      Group(name: "changes") { try await StoreChecks.changes($0) },
      Group(name: "sync versions") { try await StoreChecks.syncing($0, tag: tag) },
      Group(name: "saving and deleting") { try await StoreChecks.batches($0) },
      Group(name: "paging", seconds: 90) { try await StoreChecks.paging($0) },
      Group(name: "cancelling") { try await StoreChecks.cancelling($0) },
      Group(name: "watching") { try await StoreChecks.watching($0) },
      Group(name: "series, rings and profile") { try await StoreChecks.others($0) },
      Group(name: "needs a real iPhone") { try await StoreChecks.beyond($0) },
      Group(name: "parity: lists") { try await ParityChecks.listed($0) },
      Group(name: "parity: one day") { try await ParityChecks.days($0) },
      Group(name: "parity: by the hour") { try await ParityChecks.periods($0) },
      Group(name: "parity: latest") { try await ParityChecks.latest($0) },
      Group(name: "parity: sleep, mindful, blood pressure") { try await ParityChecks.records($0) },
      Group(name: "parity: workouts") { try await ParityChecks.workouts($0) },
      Group(name: "parity: permissions and profile") { try await ParityChecks.status($0) },
      Group(name: "parity: theirs saves") { try await ParityChecks.theirSaves($0) },
      Group(name: "parity: ours saves") { try await ParityChecks.ourSaves($0) },
    ]
  }

  /// `-other <word>` in the first app, once the second one has written. Other.swift has the second's words.
  private static let others: [String: [Group]] = [
    "check": [
      Group(name: "two apps: steps and energy") { try await OtherChecks.amounts($0) },
      Group(name: "two apps: sleep") { try await OtherChecks.sleep($0) },
      Group(name: "two apps: mindful minutes") { try await OtherChecks.mindful($0) },
      Group(name: "two apps: food and workouts") { try await OtherChecks.records($0) },
      Group(name: "two apps: deleting") { try await OtherChecks.deleting($0) },
      Group(name: "two apps: changes, the first call") { try await OtherChecks.remember($0) },
    ],
    "changes": [Group(name: "two apps: changes, the next call") { try await OtherChecks.changes($0) }],
    "partial": [Group(name: "two apps: partial access") { try await OtherChecks.partly($0) }],
    "window": [Group(name: "two apps: a limited window") { try await OtherChecks.window($0) }],
  ]

  // MARK: Ask

  /// Shows Apple's permission sheet. Answers with what to show as the status.
  static func ask(shown: @escaping @Sendable (Line) -> Void) async -> String {
    // Only the first question on an install can show what the API says before it, so that one is kept.
    let first = Plain.store.authorizationStatus(for: HKQuantityType(.stepCount)) == .notDetermined
    let c = Checks(group: "before asking") { line in
      if first { Report.keepAsked(line) }
      shown(line)
    }
    if first {
      Report.forgetAsked()
      await StoreChecks.beforeAsking(c)
    }

    // HealthKit raises when a type may not be written, and names it. Such types are taken out until it
    // agrees, so that our own request below cannot end the app.
    var share = Plain.writable
    var refused: [String] = []
    while true {
      switch await sheet(share) {
      case .finished: break
      case .failed(let message): return "asking failed: \(message)"
      case .raised(let message):
        let words = Set(message.components(separatedBy: CharacterSet.alphanumerics.inverted))
        let named = share.filter { words.contains($0.identifier) }
        if named.isEmpty { return "asking raised: \(message)" }
        share.subtract(named)
        refused += named.map(\.identifier)
        continue
      }
      break
    }
    c.saw(
      "types HealthKit does not let an app write",
      refused.isEmpty ? "none" : refused.sorted().joined(separator: " "))
    let promised = Quantity.all.filter { $0.saves && refused.contains($0.id.rawValue) }.map(\.word)
    c.same("HealthKit lets an app write every type that docs/API.md lists for saving", promised, [])
    if !promised.isEmpty { return "HealthKit refuses types that docs/API.md says can be saved" }
    do {
      let status = try await health.request(
        read: StoreChecks.readWords, write: StoreChecks.writeWords)
      return "asked, state \(status.state.rawValue). Now press Run"
    } catch {
      return "our own request failed: \(text(error))"
    }
  }

  /// The package's own request, for some types only.
  static func ask(only words: [String]) async -> String {
    let writes = words.filter { StoreChecks.writeWords.contains($0) }
    do {
      let status = try await health.request(read: words, write: writes)
      let read = status.types.map { "\($0.type) \($0.read.rawValue)" }
      let write = status.writes.map { "\($0.type) \($0.write.rawValue)" }
      return "read \(read.joined(separator: ", ")); write \(write.joined(separator: ", "))"
    } catch {
      return "asking failed: \(text(error))"
    }
  }

  private enum Sheet: Sendable {
    case finished, failed(String), raised(String)
  }

  private static func sheet(_ share: Set<HKSampleType>) async -> Sheet {
    await withCheckedContinuation { continuation in
      let once = Once<Sheet>(continuation)
      let raised = SCAsk(Plain.store, share, Plain.readable) { finished, error in
        once.resume(finished ? .finished : .failed(error.map { text($0) } ?? "no reason given"))
      }
      if let raised { once.resume(.raised(raised)) }
    }
  }

  // MARK: Run

  static func run(probes: Bool, shown: @escaping @Sendable (Line) -> Void) async -> String {
    let report = Report(shown: shown)
    @Sendable func checks(_ group: String) -> Checks { Checks(group: group) { report.add($0) } }
    let first = checks("before the run")
    guard Plain.mayWrite(.stepCount) else {
      first.line("permission was given", .fail, expected: "yes", got: "no, press Ask first")
      report.save(finished: true)
      return "press Ask first"
    }
    do {
      try await Plain.clean()
      let left = try await Plain.leftOver()
      first.same("Health is empty once this app's samples are deleted", left, [])
      if !left.isEmpty {
        report.save(finished: true)
        return "Health holds other data, use a fresh simulator"
      }
    } catch {
      first.line("cleaning up", .fail, expected: "no failure", got: text(error))
      report.save(finished: true)
      return "cleaning up failed"
    }
    let asked = Report.readAsked()
    if asked.isEmpty {
      checks("before asking").skip(
        "what the API says before the first question", "only known on a fresh install, reinstall to see it")
    }
    for line in asked { report.add(line) }

    // HealthKit remembers a sync id with its version, so every run uses new ones.
    for group in groups(tag: UUID().uuidString) { await finish(group, checks(group.name), report) }
    report.save(finished: true)
    if probes { await crash(checks, report) }
    return "finished"
  }

  static func other(_ word: String, shown: @escaping @Sendable (Line) -> Void) async -> String {
    if Other.isThisApp { return await Other.run(word) }
    if word == "clean" { return await clean() }
    guard let groups = others[word] else {
      return "-other takes check, changes, partial, window or clean in this app"
    }
    if word == "check" {
      do { try await Plain.clean() } catch { return "cleaning up failed: \(text(error))" }
    }
    let report = Report(shown: shown)
    for group in groups { await finish(group, Checks(group: group.name) { report.add($0) }, report) }
    report.save(finished: true)
    return "finished"
  }

  private static func finish(_ group: Group, _ c: Checks, _ report: Report) async {
    report.start(group.name)
    switch await outcome(within: group.seconds, { try await group.work(c) }) {
    case .success?: break
    case .failure(let error)?:
      c.line("the group finishes", .fail, expected: "yes", got: text(error))
    case nil:
      c.line(
        "the group finishes", .fail, expected: "within \(Int(group.seconds)) seconds",
        got: "still running")
    }
    report.save(finished: false)
  }

  /// With `-crashProbes YES`. If the app ends here, the next launch writes that into the report.
  private static func crash(_ checks: (String) -> Checks, _ report: Report) async {
    guard (try? await Plain.clean()) != nil else { return }
    let probe = Group(name: Report.probe + "theirs, the latest of nothing") {
      try await ParityChecks.latestOfNothing($0)
    }
    await finish(probe, checks(probe.name), report)
    report.save(finished: true)
  }

  // MARK: Clean up

  static func clean() async -> String {
    do {
      try await Plain.clean()
      return "deleted what this app saved"
    } catch {
      return "cleaning up failed: \(text(error))"
    }
  }
}
