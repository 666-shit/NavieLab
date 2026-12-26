import NavieCore
import SwiftUI

@MainActor
final class LabModel: ObservableObject {
  @Published var snapshot = Snapshot()
  @Published var home: URL?
  @Published var problem: String?
  @Published var token = UUID()
  private var store: Store?
  private var timestamp: Date?
  private var timer: Timer?

  init() {
    do {
      try open(Workspace.current(), remember: false)
    } catch { problem = error.localizedDescription }
    timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.refresh(ifChanged: true) }
    }
  }
  func open(_ url: URL, remember: Bool = true) throws {
    let candidate = try Store(url)
    let data = try candidate.snapshot()
    if remember { try Workspace.select(url) }
    store = candidate
    home = url
    token = UUID()
    snapshot = data
    timestamp = nil
    problem = nil
  }
  func current() throws -> Store {
    guard let store,
      FileManager.default.fileExists(
        atPath: store.home.appendingPathComponent("navie.sqlite3").path)
    else { throw LabError("工作区离线。请到设置中重新选择目录。") }
    return store
  }
  func refresh(ifChanged: Bool = false) {
    guard let home else { return }
    do {
      let db = try current()
      let date = try home.appendingPathComponent("navie.sqlite3").resourceValues(forKeys: [
        .contentModificationDateKey
      ]).contentModificationDate
      if ifChanged && date != nil && date == timestamp { return }
      snapshot = try db.snapshot()
      timestamp = date
      problem = nil
    } catch { problem = error.localizedDescription }
  }
  func save(_ item: Entry, note: String) throws {
    try current().save(item, by: "我", note: note)
    refresh()
  }
  var cliPath: String {
    let path = Bundle.main.bundleURL.appendingPathComponent("Contents/MacOS/navie").path
    return "'" + path.replacingOccurrences(of: "'", with: "'\\''") + "'"
  }
  func copy(_ s: String) {
    NSPasteboard.general.clearContents()
    NSPasteboard.general.setString(s, forType: .string)
  }
}

enum Page: Hashable {
  case home
  case kind(Kind)
  case agents, archive, log
  var title: String {
    switch self {
    case .home: return "总览"
    case .kind(let k): return k == .milestone ? "成长历程" : k.label
    case .agents: return "智能体"
    case .archive: return "归档"
    case .log: return "活动日志"
    }
  }
  var symbol: String {
    switch self {
    case .home: return "square.grid.2x2"
    case .agents: return "cpu"
    case .archive: return "archivebox"
    case .log: return "clock.arrow.circlepath"
    case .kind(let k):
      switch k {
      case .task: return "checklist"
      case .project: return "folder"
      case .knowledge: return "books.vertical"
      case .idea: return "lightbulb"
      case .prompt: return "text.bubble"
      case .milestone: return "leaf"
      case .note: return "note.text"
      }
    }
  }
  var newKind: Kind {
    if case .kind(let k) = self { return k }
    return .task
  }
}
extension Phase {
  var color: Color {
    switch self {
    case .todo: return .secondary
    case .active: return .blue
    case .review: return .orange
    case .done: return .green
    }
  }
  var symbol: String {
    switch self {
    case .todo: return "circle"
    case .active: return "circle.dotted"
    case .review: return "clock.badge.exclamationmark"
    case .done: return "checkmark.circle.fill"
    }
  }
}
extension Date {
  var stamp: String {
    formatted(.dateTime.locale(Locale(identifier: "zh_CN")).month().day().hour().minute())
  }
}
