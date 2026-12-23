import Foundation
import HealthKit

/// Calls react-native-health's exported methods as React Native would, on its own thread and with its
/// own date text.
final class Theirs: @unchecked Sendable {
  enum Answer: @unchecked Sendable {
    case value(Any)
    /// It called back with an error.
    case failed(String)
    /// It raised an exception, which ends an app that does not catch it.
    case raised(String)
    /// It never called back.
    case silent
  }

  private let module = RCTAppleHealthKit()
  private let queue = DispatchQueue(label: "dev.example.storecheck.theirs")

  func ask(
    _ method: String, _ argument: Any, within seconds: Double = 15
  ) async -> Answer {
    let argument = Argument(value: argument)
    let answer = await outcome(within: seconds) { [self] () async throws -> Answer in
      await withCheckedContinuation { continuation in
        // Some of its methods call back twice.
        let once = Once<Answer>(continuation)
        queue.async { [self] in
          let raised = SCCall(module, method, argument.value) { response in
            once.resume(Self.read(response ?? []))
          }
          if let raised { once.resume(.raised(raised)) }
        }
      }
    }
    return (try? answer?.get()) ?? .silent
  }

  /// Six of its methods for food and water never set up its store, and never call back until another
  /// method did.
  func start() async throws {
    _ = try await value("getWeightSamples", ["startDate": Self.text(at("2024-08-05T09:00:00Z"))])
  }

  /// The rows of a method that answers with a list.
  func rows(_ method: String, _ options: [String: Any]) async throws -> [[String: Any]] {
    let answer = try await value(method, options)
    guard let rows = answer as? [[String: Any]] else {
      throw Missing(what: "\(method) answered with \(answer)")
    }
    return rows
  }

  func value(_ method: String, _ argument: Any) async throws -> Any {
    switch await ask(method, argument) {
    case .value(let value): return value
    case .failed(let message): throw Missing(what: "\(method) failed: \(message)")
    case .raised(let text): throw Missing(what: "\(method) raised \(text)")
    case .silent: throw Missing(what: "\(method) never called back")
    }
  }

  /// Its options, or the id that its delete methods take.
  private struct Argument: @unchecked Sendable {
    let value: Any
  }

  private static func read(_ response: [Any]) -> Answer {
    guard let first = response.first else { return .failed("an empty answer") }
    if first is NSNull { return .value(response.count > 1 ? response[1] : NSNull()) }
    let error = first as? [String: Any]
    return .failed(error?["message"] as? String ?? String(describing: first))
  }

  // MARK: Its dates

  private static let format: DateFormatter = {
    let format = DateFormatter()
    format.locale = Locale(identifier: "en_US_POSIX")
    format.timeZone = TimeZone(identifier: "UTC")
    format.dateFormat = "yyyy-MM-dd'T'HH:mm:ss.SSSZ"
    return format
  }()

  static func text(_ date: Date) -> String { format.string(from: date) }

  /// Milliseconds since 1970 of a date in one of its rows.
  static func ms(_ value: Any?) -> Double? {
    (value as? String).flatMap { format.date(from: $0) }.map {
      ($0.timeIntervalSince1970 * 1000).rounded()
    }
  }

  static func number(_ value: Any?) -> Double? { (value as? NSNumber)?.doubleValue }
}
