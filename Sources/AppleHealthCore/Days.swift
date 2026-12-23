import Foundation

/// A checked range. A side that is nil is open.
struct AHWindow: Sendable, Equatable {
  var start: Date?
  var end: Date?
  var zone: TimeZone
  /// The zone as the caller wrote it, for the answer.
  var zoneName: String

  func closed() throws -> DateInterval {
    guard let start, let end else {
      throw AHFailure(.invalid, "give start and end, or date")
    }
    return DateInterval(start: start, end: end)
  }
}

enum AHDays {
  static let maximumBuckets = 400

  private static let years = 1900...2200
  /// The first moment of 1900 and of 2201, in UTC.
  private static let bounds = -2_208_988_800.0..<7_289_654_400.0

  static func time(_ milliseconds: Double) throws -> Date {
    guard bounds.contains(milliseconds / 1000) else {
      throw AHFailure(.invalid, "a time must be milliseconds since 1970, from year 1900 to 2200")
    }
    return Date(milliseconds: milliseconds)
  }

  /// Abbreviations such as EST are refused, because they carry no daylight saving rules.
  static func zone(_ name: String) throws -> TimeZone {
    guard name.contains("/") || name == "UTC" || name == "GMT", let zone = TimeZone(identifier: name)
    else { throw AHFailure(.invalid, "unknown zone, use an IANA name such as Europe/Paris") }
    return zone
  }

  static func window(_ range: AHRange, device: TimeZone) throws -> AHWindow {
    let zone = try range.zone.map { try Self.zone($0) } ?? device
    let name = range.zone ?? device.identifier
    if let date = range.date {
      guard range.start == nil, range.end == nil else {
        throw AHFailure(.invalid, "give date, or start and end, not both")
      }
      let day = try Self.day(date, in: zone)
      return AHWindow(start: day.start, end: day.end, zone: zone, zoneName: name)
    }
    let start = try range.start.map { try Self.time($0) }
    let end = try range.end.map { try Self.time($0) }
    if let start, let end, start >= end {
      throw AHFailure(.invalid, "start must be before end")
    }
    return AHWindow(start: start, end: end, zone: zone, zoneName: name)
  }

  /// Year, month and day of a date that exists in the calendar.
  static func civil(_ date: String) throws -> DateComponents {
    let bytes = Array(date.utf8)
    let digits = bytes.enumerated().allSatisfy { index, byte in
      index == 4 || index == 7 ? byte == 45 : (48...57).contains(byte)
    }
    let numbers = date.split(separator: "-").compactMap { Int($0) }
    guard bytes.count == 10, digits, numbers.count == 3, years.contains(numbers[0]) else {
      throw AHFailure(.invalid, "a date must be YYYY-MM-DD, from year 1900 to 2200")
    }
    let day = DateComponents(year: numbers[0], month: numbers[1], day: numbers[2])
    guard noon(day, in: .gmt) != nil else { throw AHFailure(.invalid, "\(date) does not exist") }
    return day
  }

  /// Noon of the day in the zone, nil where that date does not exist.
  static func noon(_ day: DateComponents, in zone: TimeZone) -> Date? {
    let calendar = gregorian(zone)
    let parts = DateComponents(year: day.year, month: day.month, day: day.day, hour: 12)
    guard let noon = calendar.date(from: parts) else { return nil }
    let found = calendar.dateComponents([.year, .month, .day], from: noon)
    guard found.year == day.year, found.month == day.month, found.day == day.day else { return nil }
    return noon
  }

  /// From the first moment of the date to the first moment of the next date that exists.
  static func day(_ date: String, in zone: TimeZone) throws -> DateInterval {
    let day = try civil(date)
    guard let start = firstMoment(of: day, in: zone) else {
      throw AHFailure(.invalid, "\(date) does not exist in \(zone.identifier)")
    }
    for step in 1...3 {
      if let next = adding(step, to: day), let end = firstMoment(of: next, in: zone) {
        return DateInterval(start: start, end: end)
      }
    }
    throw AHFailure(.invalid, "\(date) has no next day in \(zone.identifier)")
  }

  /// The local date of a moment, as YYYY-MM-DD.
  static func date(of moment: Date, in zone: TimeZone) -> String {
    let parts = gregorian(zone).dateComponents([.year, .month, .day], from: moment)
    return word(parts)
  }

  static func word(_ day: DateComponents) -> String {
    func padded(_ number: Int?, _ width: Int) -> String {
      let digits = String(number ?? 0)
      return String(repeating: "0", count: max(0, width - digits.count)) + digits
    }
    return "\(padded(day.year, 4))-\(padded(day.month, 2))-\(padded(day.day, 2))"
  }

  /// Bucket edges, strictly increasing, from `start` to `end`. Each is counted from `start`, never
  /// from the edge before it, so months from the 31st do not drift.
  static func edges(
    from start: Date, to end: Date, interval: String?, zone: TimeZone
  ) throws -> [Date] {
    guard let interval else { return [start, end] }
    let step = try Self.step(interval)
    let calendar = gregorian(zone)
    var edges = [start]
    var number = 1
    while true {
      let stepped: Date?
      switch step {
      case .seconds(let seconds): stepped = start.addingTimeInterval(Double(number * seconds))
      case .days(let days): stepped = calendar.date(byAdding: .day, value: number * days, to: start)
      case .months(let months):
        stepped = calendar.date(byAdding: .month, value: number * months, to: start)
      }
      guard let next = stepped else { throw AHFailure(.invalid, "the range cannot be split") }
      number += 1
      // Dates are doubles, so a step that meets the end can miss it by the last bits.
      if next.timeIntervalSince(end) > -0.0005 { return edges + [end] }
      if next <= edges[edges.count - 1] { continue }
      edges.append(next)
      if edges.count > maximumBuckets {
        throw AHFailure(.tooLarge, "at most \(maximumBuckets) buckets")
      }
    }
  }

  /// Joins neighbouring buckets of one length, so that a year of days takes a handful of queries.
  static func runs(_ edges: [Date], since: Date?) -> [AHRun] {
    var runs: [AHRun] = []
    var joinable = false
    for (from, to) in zip(edges, edges.dropFirst()) {
      let seconds = to.timeIntervalSince(from)
      // Two equal steps can differ in the last bits too.
      let whole = abs(seconds - seconds.rounded()) < 0.00001
      let length = max(1, Int(whole ? seconds.rounded() : seconds.rounded(.up)))
      if joinable, whole, let last = runs.last, last.length == length {
        runs[runs.count - 1].count += 1
        runs[runs.count - 1].end = to
      } else {
        runs.append(AHRun(anchor: from, length: length, count: 1, start: from, end: to))
      }
      joinable = whole
    }
    guard let since else { return runs }
    return runs.map { run in
      var run = run
      run.start = min(max(run.start, since), run.end)
      return run
    }
  }

  /// The union of the spans in order. Spans at most `gap` seconds apart become one.
  static func union(_ spans: [DateInterval], gap: TimeInterval = 0) -> [DateInterval] {
    var joined: [DateInterval] = []
    for span in spans.sorted(by: { $0.start < $1.start }) {
      if let last = joined.last, span.start.timeIntervalSince(last.end) <= gap {
        joined[joined.count - 1].end = max(last.end, span.end)
      } else {
        joined.append(span)
      }
    }
    return joined
  }

  private enum Step {
    case seconds(Int), days(Int), months(Int)
  }

  private static func step(_ interval: String) throws -> Step {
    switch interval {
    case "PT15M": return .seconds(900)
    case "PT30M": return .seconds(1800)
    case "PT1H": return .seconds(3600)
    case "P1D": return .days(1)
    case "P1W": return .days(7)
    case "P1M": return .months(1)
    default:
      throw AHFailure(.invalid, "interval must be PT15M, PT30M, PT1H, P1D, P1W or P1M")
    }
  }

  private static func gregorian(_ zone: TimeZone) -> Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = zone
    return calendar
  }

  private static func adding(_ days: Int, to day: DateComponents) -> DateComponents? {
    guard let noon = Self.noon(day, in: .gmt) else { return nil }
    return gregorian(.gmt).dateComponents(
      [.year, .month, .day], from: noon.addingTimeInterval(Double(days) * 86_400))
  }

  /// Midnight can be skipped or happen twice when clocks change. Tries it with the offsets on both
  /// sides of the change and takes the earliest moment that is already in the day.
  private static func firstMoment(of day: DateComponents, in zone: TimeZone) -> Date? {
    guard let local = Self.noon(day, in: zone), let utc = Self.noon(day, in: .gmt) else { return nil }
    let midnight = utc.addingTimeInterval(-43_200)
    var first: Date?
    for near in [local.addingTimeInterval(-86_400), local] {
      let moment = midnight.addingTimeInterval(-Double(zone.secondsFromGMT(for: near)))
      let clock = moment.addingTimeInterval(Double(zone.secondsFromGMT(for: moment)))
      if clock >= midnight, first.map({ moment < $0 }) ?? true { first = moment }
    }
    return first
  }
}
