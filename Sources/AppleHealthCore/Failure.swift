import Foundation

/// The only error the facade throws.
public struct AHFailure: Error, Sendable, Equatable {
  public enum Word: String, Sendable, CaseIterable {
    case unavailable
    case requestHealthAuthorization
    case denied
    case restricted
    case locked
    case invalid
    case tooLarge = "too-large"
    case notFound = "not-found"
    case cursorStale = "cursor-stale"
    case cancelled
    case failed
  }

  public let word: Word
  public let detail: String

  public init(_ word: Word, _ detail: String = "") {
    self.word = word
    self.detail = detail
  }

  public init(wrapping error: any Error) {
    if let failure = error as? AHFailure {
      self = failure
    } else if error is CancellationError {
      self.init(.cancelled)
    } else {
      self.init(.failed, error.localizedDescription)
    }
  }
}
