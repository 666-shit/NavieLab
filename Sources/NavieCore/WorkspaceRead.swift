import Foundation

/// One consistent SQLite read for a UI refresh. The audit list only displays
/// event titles and metadata. Full bodies remain accessible in the inspector.
public struct WorkspaceRead {
  public var proofCounts: [String: Int] = [:]
  public var nextExpiry: Date?
  public var handoffs: [String: Handoff] = [:]
  public var queue: [Decision] = []
  public var snapshot = Snapshot()
  public var pulses: [Pulse] = []
  public var today = Calendar.current.startOfDay(for: Date())
  public var dates = DueWindow()
  public var reminders: [Entry] = []
  public var focus: [Entry] = []
  public var completed: [Entry] = []
  public var actors: Int = 0
  public var overdue: Int = 0
  public var review: Int = 0
  public var messages: [Message] = []
  public var latestEventID: Int? { snapshot.events.first?.id }
  public var latestMessageSeq: Int? { messages.first?.seq }
  public init() {}
}

extension Store {
  public func workspaceRead(now: Date = Date()) throws -> WorkspaceRead {
    var data = WorkspaceRead()
    data.today = Calendar.current.startOfDay(for: now)
    data.dates = DueWindow(now: now)
    try db.transaction(read: true) {
      for r in try db.run(
        "SELECT entry_id,COUNT(*) FROM proofs WHERE state IN ('claimed','evidenced') GROUP BY entry_id"
      ) { data.proofCounts[r[0]] = Int(r[1]) }
      data.handoffs = try handoffIndex()
      data.nextExpiry = data.handoffs.values.filter { !$0.claimedBy.isEmpty }.compactMap {
        $0.leaseUntil
      }.min().map { Date(timeIntervalSince1970: Double($0) / 1000) }
      data.queue = try inbox()
      data.snapshot.items = try records(includingText: true)
      data.snapshot.events = try db.run(
        """
        SELECT id,action,note,json_replace(data,'$.body','','$.detail','')
        FROM events ORDER BY id DESC LIMIT 80
        """
      ).map(Self.decodeEvent)
      let start = Calendar.current.date(byAdding: .day, value: -13, to: data.today) ?? data.today
      data.pulses = try pulses(since: start).sorted { $0.date > $1.date }
      data.messages = try board(limit: 100)
    }
    data.actors = Set(data.pulses.map(\.actor).filter { $0 != "我" && $0 != "旧工作台" }).count
    let tasks = data.snapshot.tasks
    data.reminders = data.dates.reminders(in: tasks)
    data.overdue = data.reminders.filter { $0.due < data.dates.today }.count
    data.review = tasks.filter { $0.phase == .review }.count
    let urgent = Set(data.reminders.map(\.id))
    let rest = tasks.filter { !urgent.contains($0.id) }
    data.focus =
      data.reminders
      + [Phase.review, .active, .todo].flatMap { phase in
        rest.filter { $0.phase == phase }.sorted {
          $0.effectivePriority.rank > $1.effectivePriority.rank
        }
      }
    data.completed = tasks.filter { $0.phase == .done }
    return data
  }
}
