import Foundation
import NavieCore

struct QueryOptions {
  let options: [String: String]
  init(_ values: [String: String]) { options = values }
  func positive(_ key: String) throws -> Int? {
    guard let raw = options[key] else { return nil }
    guard let n = Int(raw), n > 0 else { throw LabError("\(key) 应为正整数") }
    return n
  }

  func history(_ db: Store, id: String) throws {
    let limit = try positive("--limit")
    let before = try positive("--before")
    try db.requireEntry(id)
    if options["--brief"] != nil {
      try output(db.revisions(for: id, limit: limit, before: before))
    } else {
      try output(db.history(for: id, limit: limit, before: before))
    }
  }

  func list(_ db: Store, kindName: String, reminders: Bool) throws {
    let kind = reminders ? .task : Kind(rawValue: kindName)
    guard kindName.isEmpty || kind != nil else { throw LabError("未知类型") }
    let days = try positive("--days") ?? 7
    guard days <= 3650 else { throw LabError("--days 不能超过 3650") }
    let window = DueWindow(days: days)
    let limit = try positive("--limit")
    let query = options["--query"] ?? ""
    let overdue = options["--overdue"] != nil
    let archived = options["--archived"] != nil
    let before = options["--due-before"]
    if let before, !DueWindow.valid(before) { throw LabError("--due-before 应为 yyyy-MM-dd") }
    if overdue && (archived || (kind != nil && kind != .task)) {
      throw LabError("--overdue 仅适用于未归档任务")
    }
    let sort = options["--sort"] ?? (reminders || overdue ? "due" : "updated")
    guard ["due", "updated", "priority"].contains(sort) else {
      throw LabError("--sort 仅支持 due、updated 或 priority")
    }
    let priority = try options["--priority"].map(TaskPriority.parse)
    let fields = try Summary.selection(options["--fields"])
    let records = try db.records(includingText: !query.isEmpty)
    let projects = Dictionary(
      uniqueKeysWithValues: records.filter { $0.kind == .project }.map { ($0.id, $0.title) })
    var filtered = records.filter { e in
      if e.archived != archived || (kind != nil && kind != e.kind) { return false }
      if let phase = options["--phase"], !e.kind.tracks || e.phase.rawValue != phase {
        return false
      }
      if let priority, e.kind != .task || e.effectivePriority != priority { return false }
      if let project = options["--project"], (e.projectID ?? "") != project { return false }
      if let before, !DueWindow.valid(e.due) || e.due >= before { return false }
      if overdue && window.bucket(for: e) != .overdue { return false }
      return true
    }
    if sort == "priority" {
      filtered.sort { $0.effectivePriority.rank > $1.effectivePriority.rank }
    }
    if reminders { filtered = window.reminders(in: filtered) }
    if sort == "due" && !reminders { filtered.sort(by: DueWindow.earlier) }
    var results: [Summary] = []
    for e in filtered {
      let hit = e.hit(for: query)
      guard query.isEmpty || hit != nil else { continue }
      results.append(
        Summary(
          entry: e, projectTitle: e.projectID.flatMap { projects[$0] }, hit: hit,
          bucket: window.bucket(for: e), fields: fields))
      if results.count == limit { break }
    }
    try output(results)
  }
}

struct Summary: Encodable {
  enum Field: String, CodingKey, CaseIterable {
    case id, title, kind, actor, author, revision, phase, progress, due, projectID, projectTitle,
      matched, snippet, dueState, updated, priority
  }
  let entry: Entry
  let projectTitle: String?
  let hit: SearchHit?
  let bucket: DueWindow.Bucket?
  let fields: Set<Field>
  static func selection(_ raw: String?) throws -> Set<Field> {
    guard let raw else { return Set(Field.allCases).subtracting([.author, .updated]) }
    let names = raw.split(separator: ",", omittingEmptySubsequences: false)
    return try Set(
      names.map { name in
        guard let f = Field(rawValue: name.trimmingCharacters(in: .whitespaces)) else {
          throw LabError("--fields 包含未知字段：\(name)")
        }
        return f
      })
  }
  func encode(to encoder: Encoder) throws {
    var c = encoder.container(keyedBy: Field.self)
    for field in fields {
      switch field {
      case .id: try c.encode(entry.id, forKey: field)
      case .kind: try c.encode(entry.kind, forKey: field)
      case .priority:
        if entry.kind == .task { try c.encode(entry.effectivePriority, forKey: field) }
      case .title: try c.encode(entry.title, forKey: field)
      case .actor: try c.encode(entry.actor, forKey: field)
      case .author: try c.encode(entry.author, forKey: field)
      case .revision: try c.encode(entry.revision, forKey: field)
      case .updated: try c.encode(entry.updated, forKey: field)
      case .phase: if entry.kind.tracks { try c.encode(entry.phase, forKey: field) }
      case .progress: if entry.kind.tracks { try c.encode(entry.progress, forKey: field) }
      case .due: try c.encode(entry.due, forKey: field)
      case .dueState: try c.encodeIfPresent(bucket?.rawValue, forKey: field)
      case .projectID: try c.encodeIfPresent(entry.projectID, forKey: field)
      case .projectTitle: try c.encodeIfPresent(projectTitle, forKey: field)
      case .matched: try c.encodeIfPresent(hit?.field, forKey: field)
      case .snippet: try c.encodeIfPresent(hit?.snippet, forKey: field)
      }
    }
  }
}

struct RecordDetails: Encodable {
  let entry: Entry
  let projectTitle: String?
  init(_ db: Store, id: String) throws {
    entry = try db.get(id)
    projectTitle = try db.projectTitle(for: entry)
  }
  enum Key: String, CodingKey { case projectTitle, priority }
  func encode(to encoder: Encoder) throws {
    try entry.encode(to: encoder)
    var c = encoder.container(keyedBy: Key.self)
    if entry.kind == .task { try c.encode(entry.effectivePriority, forKey: .priority) }
    try c.encodeIfPresent(projectTitle, forKey: .projectTitle)
  }
}
