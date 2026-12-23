import AppleHealthCore
import Foundation

struct Line: Codable, Sendable, Equatable {
  enum Result: String, Codable, Sendable, CaseIterable {
    case pass, fail, skipped
  }

  var name: String
  var group: String
  var result: Result
  var expected: String
  var got: String
}

/// Keeps every result on disk from the moment it is known.
///
/// `report.jsonl` gets one line per check as it happens. `report.json` holds the same lines with counts,
/// and is written after every group and at the end. `running.txt` names the group that is running, so
/// that the next launch can tell when the app died in it.
final class Report: @unchecked Sendable {
  static let folder = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
  private static let lines = folder.appendingPathComponent("report.jsonl")
  private static let whole = folder.appendingPathComponent("report.json")
  private static let running = folder.appendingPathComponent("running.txt")
  /// What was learned around the permission sheet. A run cannot learn it again, so it is kept.
  private static let asked = folder.appendingPathComponent("asked.jsonl")

  private struct Whole: Encodable {
    var finished: Bool
    var counts: [String: Int]
    var groups: [String: [String: Int]]
    var seconds: Double
    var system: String
    var checks: [Line]
  }

  private let lock = NSLock()
  private let began = Date()
  private var checks: [Line] = []
  private let shown: @Sendable (Line) -> Void

  init(shown: @escaping @Sendable (Line) -> Void) {
    self.shown = shown
    try? Data().write(to: Self.lines)
    try? FileManager.default.removeItem(at: Self.whole)
  }

  func add(_ line: Line) {
    lock.withLock {
      checks.append(line)
      Self.append(line, to: Self.lines)
    }
    shown(line)
  }

  func start(_ group: String) {
    try? Data(group.utf8).write(to: Self.running)
  }

  func save(finished: Bool) {
    let checks = lock.withLock { self.checks }
    Self.save(checks, finished: finished, seconds: Date().timeIntervalSince(began))
    if finished { try? FileManager.default.removeItem(at: Self.running) }
  }

  // MARK: Across launches

  /// A group whose name starts so is expected to end the app.
  static let probe = "crash probe: "

  /// The results of a run in which the app died, with a line that says so. Nil when it did not.
  static func died() -> [Line]? {
    guard let data = try? Data(contentsOf: running) else { return nil }
    let group = String(decoding: data, as: UTF8.self)
    let expected = group.hasPrefix(probe)
    let line = Line(
      name: "the app ended while this group ran", group: group, result: expected ? .pass : .fail,
      expected: expected ? "recorded, not judged" : "the group finishes",
      got: "a crash, see the simulator's crash reports")
    append(line, to: lines)
    let checks = read(lines)
    save(checks, finished: expected, seconds: 0)
    try? FileManager.default.removeItem(at: running)
    return checks
  }

  static func keepAsked(_ line: Line) {
    if !FileManager.default.fileExists(atPath: asked.path) { try? Data().write(to: asked) }
    append(line, to: asked)
  }

  static func forgetAsked() { try? FileManager.default.removeItem(at: asked) }

  static func readAsked() -> [Line] { read(asked) }

  private static func read(_ url: URL) -> [Line] {
    guard let data = try? Data(contentsOf: url) else { return [] }
    return data.split(separator: 10).compactMap { try? JSONDecoder().decode(Line.self, from: $0) }
  }

  private static func append(_ line: Line, to url: URL) {
    guard let data = try? JSONEncoder().encode(line), let file = try? FileHandle(forWritingTo: url)
    else { return }
    defer { try? file.close() }
    _ = try? file.seekToEnd()
    try? file.write(contentsOf: data + Data([10]))
  }

  private static func save(_ checks: [Line], finished: Bool, seconds: Double) {
    func counts(_ lines: [Line]) -> [String: Int] {
      var counts = ["total": lines.count]
      for result in Line.Result.allCases {
        counts[result.rawValue] = lines.filter { $0.result == result }.count
      }
      return counts
    }
    let whole = Whole(
      finished: finished, counts: counts(checks),
      groups: Dictionary(grouping: checks, by: \.group).mapValues(counts), seconds: seconds,
      system: ProcessInfo.processInfo.operatingSystemVersionString, checks: checks)
    let encoder = JSONEncoder()
    encoder.outputFormatting = [.prettyPrinted, .sortedKeys, .withoutEscapingSlashes]
    try? encoder.encode(whole).write(to: Self.whole, options: .atomic)
  }
}

/// The checks of one group.
struct Checks: Sendable {
  let group: String
  let add: @Sendable (Line) -> Void

  func line(_ name: String, _ result: Line.Result, expected: String, got: String) {
    add(Line(name: name, group: group, result: result, expected: expected, got: got))
  }

  func same<Value: Equatable>(_ name: String, _ got: Value, _ expected: Value) {
    line(
      name, got == expected ? .pass : .fail, expected: text(expected), got: text(got))
  }

  /// Equal within `share` of the expected number. HealthKit converts units, which costs the last bits.
  func near(_ name: String, _ got: Double?, _ expected: Double?, within share: Double = 1e-6) {
    line(
      name, isNear(got, expected, within: share) ? .pass : .fail, expected: text(expected),
      got: text(got))
  }

  func near(_ name: String, _ got: [Double?], _ expected: [Double?], within share: Double = 1e-6) {
    let equal =
      got.count == expected.count
      && zip(got, expected).allSatisfy { isNear($0, $1, within: share) }
    line(name, equal ? .pass : .fail, expected: text(expected), got: text(got))
  }

  func holds(_ name: String, _ condition: Bool, expected: String, got: String) {
    line(name, condition ? .pass : .fail, expected: expected, got: got)
  }

  /// A fact about HealthKit or react-native-health that nothing promises. It is recorded, not judged.
  func saw(_ name: String, _ got: String) {
    line(name, .pass, expected: "recorded, not judged", got: got)
  }

  func skip(_ name: String, _ why: String) {
    line(name, .skipped, expected: "", got: "skipped: " + why)
  }

  func fails(_ name: String, _ word: AHFailure.Word, _ work: () async throws -> Void) async {
    do {
      try await work()
      line(name, .fail, expected: word.rawValue, got: "no failure")
    } catch let failure as AHFailure {
      line(
        name, failure.word == word ? .pass : .fail, expected: word.rawValue,
        got: "\(failure.word.rawValue) \(failure.detail)")
    } catch {
      line(name, .fail, expected: word.rawValue, got: text(error))
    }
  }

  /// Goes on with the next check when this one throws.
  func attempt(_ name: String, _ work: () async throws -> Void) async {
    do {
      try await work()
    } catch {
      line(name, .fail, expected: "no failure", got: text(error))
    }
  }
}

func isNear(_ got: Double?, _ expected: Double?, within share: Double) -> Bool {
  guard let got, let expected else { return got == nil && expected == nil }
  return abs(got - expected) <= max(abs(expected) * share, 1e-12)
}

func text(_ error: any Error) -> String {
  if let failure = error as? AHFailure { return "\(failure.word.rawValue) \(failure.detail)" }
  let error = error as NSError
  return "\(error.domain) \(error.code) \(error.localizedDescription)"
}

func text<Value>(_ value: Value) -> String {
  if let value = value as? String { return value }
  if let value = value as? [String] { return value.joined(separator: "\n") }
  if let value = value as? Double? { return value.map { "\($0)" } ?? "none" }
  if let values = value as? [Double?] {
    return values.map { $0.map { "\($0)" } ?? "none" }.joined(separator: ", ")
  }
  return String(describing: value)
}

// MARK: Deadlines

/// Resumes a continuation the first time only.
final class Once<Value>: @unchecked Sendable {
  private let lock = NSLock()
  private var continuation: CheckedContinuation<Value, Never>?

  init(_ continuation: CheckedContinuation<Value, Never>) {
    self.continuation = continuation
  }

  func resume(_ value: Value) {
    let first = lock.withLock { () -> CheckedContinuation<Value, Never>? in
      defer { continuation = nil }
      return continuation
    }
    first?.resume(returning: value)
  }
}

/// Nil when `work` takes longer. It is cancelled then and not waited for, since it may never end.
func outcome<Value>(
  within seconds: Double, _ work: @escaping @Sendable () async throws -> Value
) async -> Result<Value, any Error>? {
  await withCheckedContinuation { continuation in
    let once = Once<Result<Value, any Error>?>(continuation)
    let task = Task.detached {
      do {
        once.resume(.success(try await work()))
      } catch {
        once.resume(.failure(error))
      }
    }
    Task.detached {
      try? await Task.sleep(nanoseconds: UInt64(seconds * 1_000_000_000))
      once.resume(nil)
      task.cancel()
    }
  }
}
