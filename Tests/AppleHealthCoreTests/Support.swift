import Foundation
import Testing

@testable import AppleHealthCore

let paris = "Europe/Paris"

/// A health object over the fake, on a device in Paris unless told otherwise.
func makeHealth(_ store: FakeStore, device: String = paris) -> AppleHealth {
  let zone = TimeZone(identifier: device)!
  return AppleHealth(store: store, device: { zone })
}

/// Milliseconds since 1970 of a clock time in a zone.
func local(
  _ zone: String, _ year: Int, _ month: Int, _ day: Int, _ hour: Int = 0, _ minute: Int = 0
) -> Double {
  var calendar = Calendar(identifier: .gregorian)
  calendar.timeZone = TimeZone(identifier: zone)!
  let parts = DateComponents(year: year, month: month, day: day, hour: hour, minute: minute)
  return calendar.date(from: parts)!.timeIntervalSince1970 * 1000
}

/// A clock time in Paris in October 2026.
func october(_ day: Int, _ hour: Int = 0, _ minute: Int = 0) -> Double {
  local(paris, 2026, 10, day, hour, minute)
}

func instant(_ milliseconds: Double) -> Date {
  Date(timeIntervalSince1970: milliseconds / 1000)
}

/// Ids whose text order is the order of the numbers.
func uuid(_ number: Int) -> UUID {
  let digits = String(number, radix: 16)
  let tail = String(repeating: "0", count: 12 - digits.count) + digits
  return UUID(uuidString: "00000000-0000-0000-0000-" + tail)!
}

func sample(
  _ number: Int, _ start: Double, _ end: Double? = nil, value: Double? = nil,
  category: String? = nil
) -> AHRow {
  AHRow(
    id: uuid(number), start: instant(start), end: instant(end ?? start), value: value,
    category: category)
}

func workoutRow(_ number: Int, _ start: Double, activity: Int = 37) -> AHRow {
  var row = sample(number, start, start + 600_000)
  row.workout = AHWorkoutFacts(activityType: activity, duration: 600)
  return row
}

/// The word of the failure a call throws, nil when it succeeds. Anything but `AHFailure` is an issue.
func failureWord<T>(
  _ body: () async throws -> T, sourceLocation: SourceLocation = #_sourceLocation
) async -> AHFailure.Word? {
  do {
    _ = try await body()
    return nil
  } catch let failure as AHFailure {
    return failure.word
  } catch {
    Issue.record("not an AHFailure: \(error)", sourceLocation: sourceLocation)
    return nil
  }
}

/// Waits up to two seconds for something another task does.
func eventually(_ condition: () -> Bool) async -> Bool {
  for _ in 0..<2000 {
    if condition() { return true }
    try? await Task.sleep(nanoseconds: 1_000_000)
  }
  return condition()
}
