import Foundation
import Testing

@testable import AppleHealthCore

let repository = URL(fileURLWithPath: #filePath)
  .deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent()

private func text(_ path: String) throws -> String {
  try String(contentsOf: repository.appendingPathComponent(path), encoding: .utf8)
}

private func object(_ value: Any?) throws -> [String: Any] {
  try #require(value as? [String: Any])
}

private func json(_ path: String) throws -> [String: Any] {
  try object(JSONSerialization.jsonObject(with: Data(try text(path).utf8)))
}

/// The words of `enum<a|b>` inside a declared type.
private func words(_ declared: Any?) throws -> [String] {
  let type = try #require(declared as? String)
  let open = try #require(type.range(of: "enum<"))
  let close = try #require(type[open.upperBound...].firstIndex(of: ">"))
  return type[open.upperBound..<close].split(separator: "|").map(String.init)
}

private func catalogue(_ use: AHType.Use) -> Set<String> {
  Set(AHType.all.filter { $0.allows(use) }.map(\.word))
}

private func declaredNames() throws -> [String: [String: Any]] {
  let list = try #require(try json("exact.json")["names"] as? [[String: Any]])
  var names: [String: [String: Any]] = [:]
  for entry in list {
    let name = try #require((entry["source"] ?? entry["send"]) as? String)
    names[name] = entry
  }
  return names
}

/// A type as the Exact 3 contract writes it: words are strings and an option ends in "?".
private func contractType(_ declared: Any) throws -> String {
  if let limited = declared as? [String: Any] {
    return try contractType(try #require(limited["type"]))
  }
  var type = try #require(declared as? String)
  var optional = ""
  if type.hasPrefix("option<") {
    type = String(type.dropFirst(7).dropLast())
    optional = "?"
  }
  var list = ""
  if type.hasSuffix("[]") {
    type = String(type.dropLast(2))
    list = "[]"
  }
  if type.hasPrefix("enum<") { type = "string" }
  return type + list + optional
}

private struct Declared: Equatable {
  var arguments: [String: String]
  var answers: String
}

private func contract() throws -> (
  types: [String: [String: String]], operations: [String: Declared], lines: [String]
) {
  var types: [String: [String: String]] = [:]
  var operations: [String: Declared] = [:]
  var current: String?
  let lines = try text("exact3/health/module.contract")
    .split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
  for line in lines {
    if line.hasPrefix("type ") {
      let name = String(line.split(separator: " ")[1])
      current = name
      types[name] = [:]
    } else if line == "}" {
      current = nil
    } else if let current, let colon = line.range(of: ": ") {
      types[current]?[String(line[..<colon.lowerBound])] =
        line[colon.upperBound...].trimmingCharacters(in: CharacterSet(charactersIn: ","))
    } else if line.hasPrefix("async ") || line.hasPrefix("present ") {
      let open = try #require(line.firstIndex(of: "("))
      let close = try #require(line.lastIndex(of: ")"))
      let arrow = try #require(line.range(of: "-> "))
      let name = String(line[..<open].split(separator: " ")[1])
      var arguments: [String: String] = [:]
      for argument in line[line.index(after: open)..<close].split(separator: ",") {
        let pair = argument.split(separator: ":").map { $0.trimmingCharacters(in: .whitespaces) }
        arguments[pair[0]] = pair[1]
      }
      operations[name] = Declared(
        arguments: arguments, answers: String(line[arrow.upperBound...]))
    }
  }
  return (types, operations, lines)
}

/// The backticked words of a piece of the API document.
private func quoted(_ text: Substring) -> [String] {
  text.split(separator: "`", omittingEmptySubsequences: false).enumerated()
    .filter { $0.offset % 2 == 1 }.map { String($0.element) }
}

/// The rows of the error table: our word and the Exact 2 name.
private func errorTable() throws -> [(word: String, name: String)] {
  let api = try text("docs/API.md")
  let start = try #require(api.range(of: "## Errors"))
  let end = try #require(api.range(of: "**Exact 2** fails"))
  return api[start.upperBound..<end.lowerBound].split(separator: "\n")
    .filter { $0.hasPrefix("| `") }
    .map { row in
      let found = quoted(row)
      return (found[0], found[1])
    }
}

@Suite struct DeclarationTests {
  @Test func typeListsInExactJsonMatchTheCatalogue() throws {
    let names = try declaredNames()
    func option(_ name: String, _ key: String) throws -> Set<String> {
      Set(try words(try object(names[name]?["options"])[key]))
    }
    let shapes = try object(try json("exact.json")["shapes"])
    let saved = Set(try words(try object(shapes["HealthSampleInit"])["type"]))
    var lists: [(String, Set<String>, Set<String>)] = [
      ("statistics", try option("healthStatistics", "type"), catalogue(.statistics)),
      ("samples", try option("healthSamples", "type"), catalogue(.samples)),
      ("changes", try option("healthChanges", "type"), catalogue(.changes)),
      ("delete", try option("deleteHealthSamples", "type"), catalogue(.delete)),
      ("series", try option("healthSeries", "type"), ["electrocardiogram", "heartbeat"]),
      ("save", saved, catalogue(.save)),
    ]
    for name in ["healthStatus", "requestHealthAuthorization"] {
      lists.append(("\(name) read", try option(name, "read"), catalogue(.askRead)))
      lists.append(("\(name) write", try option(name, "write"), catalogue(.askWrite)))
    }
    for (name, declared, expected) in lists {
      #expect(declared == expected, "\(name)")
    }
  }

  @Test func wordListsInExactJsonMatchTheCatalogue() throws {
    let shapes = try object(try json("exact.json")["shapes"])
    func field(_ shape: String, _ key: String) throws -> Set<String> {
      Set(try words(try object(shapes[shape])[key]))
    }
    func keys(_ lists: AHWords...) -> Set<String> {
      Set(lists.flatMap { $0.numbers.keys })
    }
    let options = try object(try declaredNames()["saveHealthWorkout"]?["options"])
    let lists: [(String, Set<String>, Set<String>)] = [
      ("activity", try field("HealthWorkout", "activity"), keys(.activity)),
      ("activity to save", Set(try words(options["activity"])), keys(.activity)),
      ("event", try field("HealthWorkoutEvent", "type"), keys(.workoutEvent)),
      (
        "category", try field("HealthSample", "category"),
        keys(.sleep, .stand, .mealTime, .insulinReason, .electrocardiogram)
      ),
      (
        "category to save", try field("HealthSampleInit", "category"),
        keys(.sleep, .mealTime, .insulinReason)
      ),
      ("stage", try field("HealthSleepStage", "stage"), keys(.sleep).subtracting(["inBed"])),
      ("sex", try field("HealthProfile", "sex"), keys(.sex)),
      ("blood type", try field("HealthProfile", "bloodType"), keys(.bloodType)),
    ]
    for (name, declared, expected) in lists {
      #expect(declared == expected, "\(name)")
    }
  }

  @Test func limitsInExactJsonMatchTheCore() throws {
    let names = try declaredNames()
    let limits: [(String, AHLimit)] = [
      ("healthSamples", .samples), ("healthWorkouts", .workouts), ("healthChanges", .changes),
      ("healthRoute", .points), ("healthSeries", .points),
    ]
    for (name, limit) in limits {
      let declared = try object(try object(names[name]?["options"])["limit"])
      #expect(declared["default"] as? Int == limit.standard, "\(name)")
      #expect(declared["max"] as? Int == limit.maximum, "\(name)")
      #expect(declared["min"] as? Int == 1, "\(name)")
    }
    let gap = try object(try object(names["healthSleep"]?["options"])["gapMinutes"])
    #expect(gap["default"] as? Int == 60)
    #expect(gap["min"] as? Int == 0)
    #expect(gap["max"] as? Int == 720)
  }

  @Test func catalogueMatchesTheApiTable() throws {
    let api = try text("docs/API.md")
    let start = try #require(api.range(of: "| Type | Unit | Also |"))
    let end = try #require(api.range(of: "\nNutrients: "))
    let nutrients = quoted(api[end.upperBound...].prefix { $0 != "\n" })
    var listed: Set<String> = []
    for row in api[start.upperBound..<end.lowerBound].split(separator: "\n") {
      let cells = row.split(separator: "|", omittingEmptySubsequences: false)
      guard row.hasPrefix("| `") || row.hasPrefix("| Nutrients") else { continue }
      let canonical = try #require(quoted(cells[2]).first)
      let expected = Set([canonical] + quoted(cells[3]))
      let bucket = cells[4].trimmingCharacters(in: .whitespaces)
      let saves = cells[5].trimmingCharacters(in: .whitespaces) == "yes"
      for word in row.hasPrefix("| `") ? quoted(cells[1]) : nutrients {
        let type = try #require(AHType.all.first { $0.word == word }, "\(word)")
        let unit = try #require(type.unit, "\(word)")
        let allowed = AHUnit.allCases.filter { $0.family == unit.family }.map(\.rawValue)
        #expect(unit.rawValue == canonical, "\(word)")
        #expect(Set(allowed) == expected, "\(word)")
        #expect(type.sums == (bucket != "average"), "\(word)")
        #expect(type.saves == saves, "\(word)")
        listed.insert(word)
      }
    }
    #expect(listed.count == 77)
  }

  @Test func statusWordsMatchTheApiAndBothAdapters() throws {
    let table = try errorTable()
    let all = Set(AHFailure.Word.allCases.map(\.rawValue))
    #expect(Set(table.map(\.word)) == all)

    let exact2 = try text("apple/AppleHealthModule.swift")
    for row in table {
      #expect(exact2.contains(row.name), "Exact 2 never says \(row.name)")
    }
    let exact3 = try text("exact3/health/ios/Provider.swift")
    for source in [exact2, exact3] {
      #expect(source.contains(".rawValue"), "the word must come from AHFailure.Word")
      for match in source.matches(of: #/status"?\s*:\s*"([^"]*)"/#) {
        let word = String(match.1)
        #expect(word == "ok" || all.contains(word), "\(word)")
      }
    }
  }

  @Test func appleExactJsonListsEveryCoreFile() throws {
    let folder = "Sources/AppleHealthCore"
    let files = try FileManager.default.contentsOfDirectory(
      atPath: repository.appendingPathComponent(folder).path
    ).filter { $0.hasSuffix(".swift") }
    let sources = try object(try json("apple/exact.json")["sources"])
    let listed = try #require(sources["swift"] as? [String])
    let prefix = "../" + folder + "/"
    #expect(
      Set(listed.filter { $0.hasPrefix(prefix) }) == Set(files.map { prefix + $0 }))
    #expect(Set(listed).count == listed.count)
    #expect(listed.filter { !$0.hasPrefix(prefix) } == ["AppleHealthModule.swift"])
  }

  @Test func theContractHasTheSameShapes() throws {
    let interface = try json("exact.json")
    var shapes = try object(interface["shapes"])
    for (name, shape) in try object(try json("apple/exact.json")["shapes"]) {
      shapes[name] = shape
    }
    // Only Exact 2 reports the request status.
    shapes["AppleHealthStatus"] = nil
    let answers = Set(try declaredNames().values.compactMap { $0["answers"] as? String })

    var expected: [String: [String: String]] = [:]
    for (name, shape) in shapes {
      var fields = try object(shape).mapValues(contractType)
      if name == "HealthStatus" { fields["apple"] = nil }
      if answers.contains(name) {
        fields["status"] = "string"
        fields["message"] = "string?"
      }
      expected[name] = fields
    }
    // A failed answer has neither.
    expected["HealthChanges"]?["next"] = "string?"
    expected["HealthSeries"]?["start"] = "number?"
    expected["HealthNotice"] = ["type": "string"]

    let found = try contract().types
    #expect(Set(found.keys) == Set(expected.keys))
    for (name, fields) in expected {
      #expect(found[name] == fields, "\(name)")
    }
  }

  @Test func theContractHasTheSameArguments() throws {
    var expected: [String: Declared] = [:]
    for (name, entry) in try declaredNames() {
      let options = try entry["options"].map { try object($0) } ?? [:]
      expected[name] = Declared(
        arguments: try options.mapValues(contractType),
        answers: try #require(entry["answers"] as? String))
    }
    // Exact 3 has no `apple.quantityType`, so the type cannot be left out.
    expected["healthStatistics"]?.arguments["type"] = "string"

    let found = try contract()
    #expect(Set(found.operations.keys) == Set(expected.keys))
    for (name, operation) in expected {
      #expect(found.operations[name] == operation, "\(name)")
    }
    #expect(found.lines.contains("stream healthChanged: HealthNotice lossless(128)"))
  }
}
