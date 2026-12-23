import Foundation

/// Turns raw sleep rows into whole sessions. Works in whole milliseconds, so minutes add up exactly.
enum AHSleepRules {
  /// Stages win only from a source that saw this share of the longest sleep.
  private static let enough = 0.75

  private static let staged: Set<String> = ["core", "deep", "rem"]
  private static let asleep: Set<String> = ["core", "deep", "rem", "unspecified"]

  /// Where rows overlap, the first of these wins.
  private static let strength = ["awake", "deep", "rem", "core", "unspecified", "inBed"]

  /// The sessions that end in the window. The rows must reach further than the window on both sides.
  static func sessions(
    _ rows: [AHRow], endingIn window: DateInterval, zone: TimeZone, gapMinutes: Double
  ) -> [AHSleepSession] {
    let gap = gapMinutes * 60_000
    let rows = rows.filter { $0.end.milliseconds > $0.start.milliseconds }.sorted(by: isEarlier)
    let sources = Dictionary(
      grouping: rows.filter { asleep.contains($0.category ?? "") || $0.category == "awake" },
      by: { $0.sourceBundleId ?? "" })
    var records = winners(
      sources.values.flatMap { groups($0, gap: gap).compactMap { Record(sleep: $0) } })

    for bed in groups(rows.filter { $0.category == "inBed" }, gap: gap).map({ Record(bed: $0) }) {
      let shared = records.map { $0.asleep > 0 ? $0.overlap(with: bed) : 0 }
      if let most = shared.max(), most > 0, let index = shared.firstIndex(of: most) {
        records[index].inBed = (records[index].inBed ?? 0) + (bed.inBed ?? 0)
      } else {
        records.append(bed)
      }
    }

    let ends = window.start.milliseconds..<window.end.milliseconds
    return records.filter { ends.contains($0.end) }
      .sorted { $0.start < $1.start }
      .map { session($0, zone: zone) }
  }

  private struct Piece {
    let word: String
    let start: Double
    var end: Double
  }

  /// What one source recorded without a break, from first asleep to last asleep, or a time in bed.
  private struct Record {
    let rows: [AHRow]
    /// In order and not overlapping. Never empty.
    let pieces: [Piece]
    let start: Double
    let end: Double
    let asleep: Double
    let hasStages: Bool
    let source: String
    var inBed: Double?

    /// Nil when nobody slept.
    init?(sleep rows: [AHRow]) {
      let all = AHSleepRules.pieces(rows)
      guard let first = all.firstIndex(where: { $0.word != "awake" }),
        let last = all.lastIndex(where: { $0.word != "awake" })
      else { return nil }
      self.init(rows, Array(all[first...last]), inBed: nil)
    }

    init(bed rows: [AHRow]) {
      let all = AHSleepRules.pieces(rows)
      self.init(rows, all, inBed: AHSleepRules.length(all, of: ["inBed"]))
    }

    private init(_ rows: [AHRow], _ pieces: [Piece], inBed: Double?) {
      self.rows = rows
      self.pieces = pieces
      self.inBed = inBed
      start = pieces[0].start
      end = pieces[pieces.count - 1].end
      asleep = AHSleepRules.length(pieces, of: AHSleepRules.asleep)
      hasStages = rows.contains { AHSleepRules.staged.contains($0.category ?? "") }
      source = rows[0].sourceBundleId ?? ""
    }

    func overlap(with other: Record) -> Double {
      max(0, min(end, other.end) - max(start, other.start))
    }
  }

  private static func isEarlier(_ left: AHRow, _ right: AHRow) -> Bool {
    if left.start != right.start { return left.start < right.start }
    if left.end != right.end { return left.end < right.end }
    return left.id.uuidString < right.id.uuidString
  }

  /// Splits sorted rows wherever nothing was recorded for longer than `gap`.
  private static func groups(_ rows: [AHRow], gap: Double) -> [[AHRow]] {
    var groups: [[AHRow]] = []
    var end = 0.0
    for row in rows {
      if groups.isEmpty || row.start.milliseconds - end > gap {
        groups.append([row])
        end = row.end.milliseconds
      } else {
        groups[groups.count - 1].append(row)
        end = max(end, row.end.milliseconds)
      }
    }
    return groups
  }

  /// Gives every moment that a row covers to the strongest word there, once.
  private static func pieces(_ rows: [AHRow]) -> [Piece] {
    var changes: [(at: Double, word: Int, step: Int)] = []
    for row in rows {
      guard let word = strength.firstIndex(of: row.category ?? "") else { continue }
      changes.append((at: row.start.milliseconds, word: word, step: 1))
      changes.append((at: row.end.milliseconds, word: word, step: -1))
    }
    changes.sort { $0.at < $1.at }

    var open = [Int](repeating: 0, count: strength.count)
    var pieces: [Piece] = []
    for (change, next) in zip(changes, changes.dropFirst()) {
      open[change.word] += change.step
      guard change.at < next.at, let word = open.firstIndex(where: { $0 > 0 }) else { continue }
      if let last = pieces.last, last.word == strength[word], last.end == change.at {
        pieces[pieces.count - 1].end = next.at
      } else {
        pieces.append(Piece(word: strength[word], start: change.at, end: next.at))
      }
    }
    return pieces
  }

  private static func length(_ pieces: [Piece], of words: Set<String>) -> Double {
    pieces.reduce(0) { sum, piece in
      words.contains(piece.word) ? sum + piece.end - piece.start : sum
    }
  }

  /// Keeps one source wherever sources overlap.
  private static func winners(_ records: [Record]) -> [Record] {
    var left = records.sorted { $0.start < $1.start }
    var winners: [Record] = []
    while let first = left.first {
      var reach = first.end
      var rivals: [Record] = []
      for record in left {
        guard record.start < reach else { break }
        reach = max(reach, record.end)
        rivals.append(record)
      }
      let longest = rivals.map { $0.asleep }.max() ?? 0
      let best = rivals.filter { $0.asleep >= enough * longest }.min(by: isBetter) ?? first
      winners.append(best)
      left.removeAll { $0.overlap(with: best) > 0 }
    }
    return winners.sorted { $0.start < $1.start }
  }

  private static func isBetter(_ left: Record, _ right: Record) -> Bool {
    if left.hasStages != right.hasStages { return left.hasStages }
    if left.asleep != right.asleep { return left.asleep > right.asleep }
    return left.source < right.source
  }

  private static func session(_ record: Record, zone: TimeZone) -> AHSleepSession {
    let slept = record.asleep > 0
    // A source with neither stages nor awake does not track waking, so 0 would be a guess.
    let tracksWaking = record.hasStages || record.rows.contains { $0.category == "awake" }
    func minutes(_ words: Set<String>, if known: Bool) -> Double? {
      known ? length(record.pieces, of: words) / 60_000 : nil
    }
    let first = record.rows[0]
    return AHSleepSession(
      date: AHDays.date(of: Date(milliseconds: record.end), in: zone),
      start: record.start, end: record.end,
      asleepMinutes: minutes(asleep, if: slept),
      awakeMinutes: minutes(["awake"], if: tracksWaking),
      coreMinutes: minutes(["core"], if: record.hasStages),
      deepMinutes: minutes(["deep"], if: record.hasStages),
      remMinutes: minutes(["rem"], if: record.hasStages),
      unspecifiedMinutes: minutes(["unspecified"], if: slept),
      inBedMinutes: record.inBed.map { $0 / 60_000 },
      stages: slept
        ? record.pieces.map { AHSleepStage(stage: $0.word, start: $0.start, end: $0.end) } : [],
      zone: record.rows.last(where: { $0.zone != nil })?.zone,
      source: first.source,
      apple: AHAppleSample(sourceBundleId: first.sourceBundleId, device: first.device))
  }
}
