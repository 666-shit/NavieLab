import NavieCore
import SwiftUI

enum LabRequest: Equatable { case create, review, reminders }

@MainActor
final class LabModel: ObservableObject {
  var hasDraftChanges = false
  @Published var request: LabRequest?
  @Published private(set) var data = WorkspaceRead()
  var snapshot: Snapshot { data.snapshot }
  var pulses: [Pulse] { data.pulses }
  var today: Date { data.today }
  @Published var home: URL?
  @Published var problem: String?
  @Published var token = UUID()
  @Published private(set) var loading = true
  private var store: Store?
  private var timer: Timer?
  private var generation = 0
  private var refreshing = false
  private var stamp: Stamp?

  private struct Stamp: Equatable {
    let modified: Date?
    let inode: Int?
    let day: Date
    init(_ home: URL) throws {
      let file = home.appendingPathComponent("navie.sqlite3")
      let attrs = try FileManager.default.attributesOfItem(atPath: file.path)
      modified = attrs[.modificationDate] as? Date
      inode = (attrs[.systemFileNumber] as? NSNumber)?.intValue
      day = Calendar.current.startOfDay(for: Date())
    }
  }

  init() {
    Task { @MainActor in
      do {
        try open(Workspace.current(), remember: false)
      } catch {
        problem = error.localizedDescription
        loading = false
      }
    }
    timer = Timer.scheduledTimer(withTimeInterval: 2, repeats: true) { [weak self] _ in
      Task { @MainActor in self?.refresh(ifChanged: true) }
    }
  }

  func open(_ url: URL, remember: Bool = true) throws {
    guard !hasDraftChanges else { throw LabError("请先保存或放弃主窗口中尚未保存的修改。") }
    let candidate = try Store(url)
    let newStamp = try Stamp(url)
    let initial = try candidate.workspaceRead()
    if remember { try Workspace.select(url) }
    generation += 1
    refreshing = false
    store = candidate
    home = url
    stamp = newStamp
    token = UUID()
    data = initial
    problem = nil
    loading = false
  }
  func current() throws -> Store {
    guard let store, let stamp, try Stamp(store.home).inode == stamp.inode
    else { throw LabError("工作区离线。请到设置中重新选择目录。") }
    return store
  }

  // Idle ticks do not publish, including repeated failures. Read from a separate
  // connection off the main thread and discard results from superseded reads.
  func refresh(ifChanged: Bool = false) {
    guard let home else {
      if !ifChanged {
        do { try open(Workspace.current(), remember: false) } catch { report(error) }
      }
      return
    }
    if ifChanged && refreshing { return }
    do {
      let next = try Stamp(home)
      let leaseExpired = data.nextExpiry.map { $0 <= Date() } ?? false
      if !leaseExpired && ifChanged && stamp == next && problem == nil { return }
      if next.inode != stamp?.inode { throw LabError("工作区文件已替换，请在设置中重新选择目录。") }
      generation += 1
      let requestID = generation
      refreshing = true
      let read = Task.detached(priority: .userInitiated) {
        try Store(home, readOnly: true).workspaceRead()
      }
      Task { @MainActor in
        let result = await read.result
        guard requestID == generation else { return }
        refreshing = false
        do {
          let fresh = try result.get()
          if leaseExpired || fresh.latestEventID != data.latestEventID
            || fresh.latestMessageSeq != data.latestMessageSeq || next.day != stamp?.day
            || !ifChanged
          {
            data = fresh
          }
          stamp = next
          if problem != nil { problem = nil }
        } catch { report(error) }
      }
    } catch { report(error) }
  }

  private func report(_ error: Error) {
    if problem != error.localizedDescription { problem = error.localizedDescription }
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
  case agents, archive, log, schedule, trend, reminders, board
  var title: String {
    switch self {
    case .reminders: return "到期提醒"
    case .schedule: return "日程"
    case .trend: return "协作历史"
    case .home: return "总览"
    case .kind(let k): return k == .milestone ? "成长历程" : k.label
    case .agents: return "智能体"
    case .archive: return "归档"
    case .log: return "活动日志"
    case .board: return "留言板"
    }
  }
  var symbol: String {
    switch self {
    case .reminders: return "alarm"
    case .schedule: return "calendar"
    case .trend: return "waveform.path.ecg"
    case .home: return "square.grid.2x2"
    case .agents: return "cpu"
    case .archive: return "archivebox"
    case .log: return "clock.arrow.circlepath"
    case .board: return "bubble.left.and.bubble.right"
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
  var isPrimary: Bool {
    switch self {
    case .home, .kind(.project), .kind(.knowledge): return true
    default: return false
    }
  }
  var backPage: Page {
    switch self {
    case .kind(.idea), .kind(.note), .kind(.prompt), .kind(.milestone): return .kind(.knowledge)
    default: return .home
    }
  }
}
extension Date {
  var stamp: String {
    formatted(.dateTime.locale(Locale(identifier: "zh_CN")).month().day().hour().minute())
  }
}
