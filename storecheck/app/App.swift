import SwiftUI

@main
struct StoreCheckApp: App {
  @StateObject private var model = Model()

  var body: some Scene {
    WindowGroup { Screen(model: model) }
  }
}

@MainActor
final class Model: ObservableObject {
  @Published private(set) var lines: [Line] = []
  @Published private(set) var status = "ready"
  @Published private(set) var busy = false

  init() {
    if let lines = Report.died() {
      self.lines = lines
      status = "the app ended during the last run"
    }
    // For a run without a tap, once permission was given.
    if UserDefaults.standard.bool(forKey: "run") { run() }
    // The checks with a second app, see README.md: -other write
    if let word = UserDefaults.standard.string(forKey: "other") {
      start("other \(word)") { await Run.other(word, shown: $0) }
    }
    // Asks for some types only, through the package: -ask "sleep steps". A comma starts a second
    // request as soon as the first has answered: -ask "sleep,steps"
    // A plus sends both at once: -ask "sleep+steps"
    if let requests = UserDefaults.standard.string(forKey: "ask") {
      start("asking") { _ in
        var answers: [String] = []
        for words in requests.split(separator: ",") {
          answers += await withTaskGroup(of: String.self) { group in
            for part in words.split(separator: "+") {
              group.addTask { await Run.ask(only: part.split(separator: " ").map(String.init)) }
            }
            return await group.reduce(into: []) { $0.append($1) }
          }
        }
        return answers.joined(separator: " | ")
      }
    }
  }

  var summary: String {
    Line.Result.allCases.map { result in
      "\(lines.filter { $0.result == result }.count) \(result.rawValue)"
    }.joined(separator: ", ")
  }

  func ask() { start("asking") { await Run.ask(shown: $0) } }

  func run() {
    let probes = UserDefaults.standard.bool(forKey: "crashProbes")
    start("running") { await Run.run(probes: probes, shown: $0) }
  }

  func clean() { start("cleaning up") { _ in await Run.clean() } }

  private func start(
    _ word: String, _ work: @escaping @Sendable (@escaping @Sendable (Line) -> Void) async -> String
  ) {
    guard !busy else { return }
    busy = true
    status = word
    lines = []
    Task {
      let (found, more) = AsyncStream.makeStream(of: Line.self)
      let ended = Task.detached { () async -> String in
        let status = await work { more.yield($0) }
        more.finish()
        return status
      }
      for await line in found { lines.append(line) }
      status = await ended.value
      busy = false
    }
  }
}

struct Screen: View {
  @ObservedObject var model: Model

  var body: some View {
    VStack(spacing: 12) {
      HStack(spacing: 12) {
        Button("Ask") { model.ask() }.accessibilityIdentifier("ask")
        Button("Run") { model.run() }.accessibilityIdentifier("run")
        Button("Clean up") { model.clean() }.accessibilityIdentifier("clean")
      }
      .buttonStyle(.bordered)
      .disabled(model.busy)
      Text(model.status).accessibilityIdentifier("status")
      Text(model.summary).font(.headline).accessibilityIdentifier("summary")
      List(Array(model.lines.enumerated().reversed()), id: \.offset) { item in
        let line = item.element
        VStack(alignment: .leading, spacing: 2) {
          Text("\(line.result.rawValue)  \(line.group)").font(.caption).foregroundStyle(color(line))
          Text(line.name).font(.footnote)
          if line.result == .fail {
            Text("expected \(line.expected)").font(.caption2).lineLimit(6)
            Text("got \(line.got)").font(.caption2).lineLimit(6)
          }
        }
      }
      .listStyle(.plain)
    }
    .padding(.top)
  }

  private func color(_ line: Line) -> Color {
    switch line.result {
    case .pass: return .green
    case .fail: return .red
    case .skipped: return .secondary
    }
  }
}
