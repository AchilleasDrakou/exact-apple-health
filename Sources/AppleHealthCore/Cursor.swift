import Foundation

/// An opaque page marker. `scope` says which question it belongs to, and it opens for no other.
struct AHCursor<Place: Codable>: Codable {
  var version = 1
  let scope: [String]
  let place: Place

  func sealed() throws -> String {
    try JSONEncoder().encode(self).base64EncodedString()
      .replacingOccurrences(of: "+", with: "-")
      .replacingOccurrences(of: "/", with: "_")
      .replacingOccurrences(of: "=", with: "")
  }

  static func open(_ text: String, scope: [String]) throws -> Place {
    var base64 = text.replacingOccurrences(of: "-", with: "+")
      .replacingOccurrences(of: "_", with: "/")
    base64 += String(repeating: "=", count: (4 - base64.utf8.count % 4) % 4)
    guard let data = Data(base64Encoded: base64),
      let cursor = try? JSONDecoder().decode(AHCursor<Place>.self, from: data),
      cursor.version == 1, cursor.scope == scope
    else { throw AHFailure(.cursorStale) }
    return cursor.place
  }
}

/// A date kept bit for bit, so that a row's exact start can be asked for again.
struct AHInstant: Codable, Sendable, Equatable {
  let date: Date

  init(_ date: Date) {
    self.date = date
  }

  init(from decoder: any Decoder) throws {
    let container = try decoder.singleValueContainer()
    let seconds = Double(bitPattern: try container.decode(UInt64.self))
    guard seconds.isFinite else {
      throw DecodingError.dataCorruptedError(in: container, debugDescription: "not a date")
    }
    date = Date(timeIntervalSinceReferenceDate: seconds)
  }

  func encode(to encoder: any Encoder) throws {
    var container = encoder.singleValueContainer()
    try container.encode(date.timeIntervalSinceReferenceDate.bitPattern)
  }
}

/// The last row of a page.
struct AHPlace: Codable, Sendable, Equatable {
  let at: AHInstant
  let id: UUID
}

/// `skip` counts the points already given at exactly `at`. It is unsigned so that a forged cursor
/// cannot make it negative.
struct AHRoutePlace: Codable, Sendable, Equatable {
  let part: UUID
  let at: AHInstant
  let skip: UInt32
}

struct AHSeriesPlace: Codable, Sendable, Equatable {
  let skip: UInt32
}

struct AHChangesPlace: Codable, Sendable, Equatable {
  let start: AHInstant?
  let anchor: Data
}
