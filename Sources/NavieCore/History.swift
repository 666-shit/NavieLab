import Foundation

public struct RevisionSummary: Identifiable, Encodable {
  public let id: Int
  public let revision: Int
  public let action, note, actor: String
  public let updated: Date
  public let phase: Phase?
  public let progress: Int?
}

extension Store {
  /// Use event IDs rather than offsets. New writes cannot move the boundary
  /// between two pages of an existing entry's history.
  private func page(for id: String, brief: Bool, limit: Int?, before: Int?) throws -> [[String]] {
    let columns =
      brief
      ? """
      id,action,note,json_extract(data,'$.actor'),json_extract(data,'$.updated'),
      json_extract(data,'$.revision'),json_extract(data,'$.kind'),
      json_extract(data,'$.phase'),json_extract(data,'$.progress')
      """
      : "id,action,note,data"
    var sql = "SELECT \(columns) FROM events WHERE entry_id=?"
    var args = [id]
    if let before {
      guard before > 0 else { throw LabError("--before 应为正整数事件 ID") }
      sql += " AND id < ?"
      args.append(String(before))
    }
    sql += " ORDER BY id DESC"
    if let limit {
      guard limit > 0 else { throw LabError("--limit 应为正整数") }
      sql += " LIMIT ?"
      args.append(String(limit))
    }
    return try db.run(sql, args)
  }

  public func revisions(for id: String, limit: Int? = nil, before: Int? = nil) throws
    -> [RevisionSummary]
  {
    try page(for: id, brief: true, limit: limit, before: before).map { row in
      guard let key = Int(row[0]), let ms = Double(row[4]), let revision = Int(row[5]),
        let kind = Kind(rawValue: row[6]), let phase = Phase(rawValue: row[7]),
        let progress = Int(row[8])
      else { throw LabError("历史记录字段异常") }
      return RevisionSummary(
        id: key, revision: revision, action: row[1], note: row[2],
        actor: row[3], updated: Date(timeIntervalSince1970: ms / 1000),
        phase: kind.tracks ? phase : nil, progress: kind.tracks ? progress : nil)
    }
  }

  public func history(for id: String, limit: Int? = nil, before: Int? = nil) throws -> [Event] {
    try page(for: id, brief: false, limit: limit, before: before).map(Self.decodeEvent)
  }

  static func decodeEvent(_ row: [String]) throws -> Event {
    guard row.count == 4, let eventID = Int(row[0]) else { throw LabError("活动记录编号或字段异常") }
    return Event(id: eventID, action: row[1], note: row[2], entry: try Codec.decode(row[3]))
  }

  public func version(of id: String, revision: Int) throws -> Entry? {
    let sql =
      "SELECT data FROM events WHERE entry_id=? AND json_extract(data,'$.revision')=CAST(? AS INTEGER) ORDER BY id DESC LIMIT 1"
    guard let row = try db.run(sql, [id, String(revision)]).first else { return nil }
    return try Codec.decode(row[0])
  }

  public func checkRevision(_ expected: Int, against current: Entry) throws {
    guard expected != current.revision else { return }
    let base = try version(of: current.id, revision: expected)
    throw RevisionConflict(expected: expected, current: current, base: base)
  }
}

public struct RevisionConflict: LocalizedError, Encodable {
  public let code = "revision_conflict"
  public let id: String
  public let expectedRevision, currentRevision: Int
  public let changedFields: [String]?
  public let actor: String
  public let error: String
  public var errorDescription: String? { error }

  init(expected: Int, current: Entry, base: Entry?) {
    id = current.id
    expectedRevision = expected
    currentRevision = current.revision
    actor = current.actor
    changedFields = base.map { current.changes(since: $0).map(\.rawValue) }
    error = "版本冲突，当前为 v\(current.revision)。请重新读取并核对修改，未写入。"
  }
}

public enum EditField: String, CaseIterable, Hashable {
  case title, body, detail, phase, progress, due, projectID, priority, archived
  public var label: String {
    switch self {
    case .title: return "标题"
    case .body: return "正文"
    case .detail: return "附加信息"
    case .phase: return "状态"
    case .progress: return "进度"
    case .priority: return "优先级"
    case .due: return "截止日期"
    case .projectID: return "所属项目"
    case .archived: return "归档状态"
    }
  }
}

extension Entry {
  public func changes(since other: Entry) -> [EditField] {
    var fields: [EditField] = []
    if title != other.title { fields.append(.title) }
    if body != other.body { fields.append(.body) }
    if detail != other.detail { fields.append(.detail) }
    if phase != other.phase { fields.append(.phase) }
    if progress != other.progress { fields.append(.progress) }
    if priority != other.priority { fields.append(.priority) }
    if due != other.due { fields.append(.due) }
    if projectID != other.projectID { fields.append(.projectID) }
    if archived != other.archived { fields.append(.archived) }
    return fields
  }
}

/// Start with the remote record (including its revision and metadata), then
/// replay only local edits. A stage and its progress are a single decision.
public struct DraftMerge {
  public let external: [EditField]
  public let overlap: Set<EditField>
  private let draft: Entry
  private let latest: Entry
  private let local: Set<EditField>
  private static func grouped(_ fields: [EditField]) -> Set<EditField> {
    var result = Set(fields)
    if result.contains(.phase) || result.contains(.progress) {
      result.formUnion([.phase, .progress])
    }
    return result
  }
  public init(base: Entry, draft: Entry, latest: Entry) {
    self.latest = latest
    self.draft = draft
    external = latest.changes(since: base)
    local = Self.grouped(draft.changes(since: base))
    overlap = local.intersection(Self.grouped(external)).intersection(
      Self.grouped(draft.changes(since: latest)))
  }
  public func combined(keepLocal: Bool) -> Entry {
    var result = latest
    for field in local where keepLocal || !overlap.contains(field) {
      switch field {
      case .title: result.title = draft.title
      case .body: result.body = draft.body
      case .detail: result.detail = draft.detail
      case .phase: result.phase = draft.phase
      case .progress: result.progress = draft.progress
      case .priority: result.priority = draft.priority
      case .due: result.due = draft.due
      case .projectID: result.projectID = draft.projectID
      case .archived: result.archived = draft.archived
      }
    }
    return result
  }
}
