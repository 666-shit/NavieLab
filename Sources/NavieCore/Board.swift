import Foundation

/// An optional, append-only note from an agent after it worked. Messages never
/// go through Store.write, so they do not create events, revisions, pulses or
/// approval gates. Content is free-form; only storage limits apply here.
public struct Message: Codable, Equatable {
  public let seq: Int
  public let id: String
  public let actor, body: String
  public let created, bodyBytes: Int
  public let truncated: Bool
  public let afterSeq: Int?
  public let aboutEntry: String?
  public let aboutEvent: Int?

  init(_ row: [String]) throws {
    guard row.count == 10, let seq = Int(row[0]), let created = Int(row[4]),
      let bodyBytes = Int(row[5])
    else { throw LabError("留言记录字段异常") }
    self.seq = seq
    id = row[1]
    actor = row[2]
    body = row[3]
    self.created = created
    self.bodyBytes = bodyBytes
    truncated = row[9] == "1"
    afterSeq = Int(row[6])
    aboutEntry = row[7].isEmpty ? nil : row[7]
    aboutEvent = Int(row[8])
  }
  public var date: Date { Date(timeIntervalSince1970: Double(created) / 1000) }
}

public struct BoardChanged: LocalizedError, Encodable {
  public let code = "board_changed"
  public let latestSeq: Int
  public let error: String
  public var errorDescription: String? { error }
  init(_ latestSeq: Int) {
    self.latestSeq = latestSeq
    error = "留言板在你观察后已有新留言（最新序号 \(latestSeq)），请重新观察再决定是否留言。"
  }
}

extension Store {
  /// All the board tables belong to a single schema version. Existing JSON
  /// and collaboration rows stay untouched.
  func installBoard() throws {
    try db.run(
      """
      CREATE TABLE IF NOT EXISTS messages(
        seq INTEGER PRIMARY KEY AUTOINCREMENT,
        id TEXT NOT NULL UNIQUE,
        actor TEXT NOT NULL,
        body TEXT NOT NULL,
        created INTEGER NOT NULL,
        body_bytes INTEGER NOT NULL,
        after_seq INTEGER,
        about_entry TEXT,
        about_event INTEGER)
      """)
    try db.run("CREATE INDEX IF NOT EXISTS messages_created ON messages(created)")
    try db.run("PRAGMA user_version=3")
  }

  public func latestMessageSeq() throws -> Int? {
    try db.run("SELECT MAX(seq) FROM messages").first.flatMap { Int($0[0]) }
  }

  /// Descending, with a short excerpt by default so the 2-second UI refresh
  /// never loads full bodies. Pass full: true only for explicit reads.
  public func board(
    since: Int = 0, limit: Int = 50, full: Bool = false, actor: String = ""
  ) throws -> [Message] {
    guard since >= 0, (1...200).contains(limit) else {
      throw LabError("--since 应为非负整数，--limit 为 1 至 200")
    }
    let text = full ? "body" : "substr(body,1,500)"
    let clipped = full ? "0" : "LENGTH(body)>500"
    var sql =
      "SELECT seq,id,actor,\(text),created,body_bytes,after_seq,about_entry,about_event,\(clipped) FROM messages WHERE seq>?"
    var args = [String(since)]
    if !actor.isEmpty {
      sql += " AND actor=?"
      args.append(actor)
    }
    sql += " ORDER BY seq DESC LIMIT ?"
    args.append(String(limit))
    return try db.run(sql, args).map(Message.init)
  }

  public func message(_ seq: Int) throws -> Message? {
    guard seq > 0 else { throw LabError("留言序号应为正整数") }
    return try board(since: seq - 1, limit: 1, full: true).first { $0.seq == seq }
  }

  public func post(
    actor: String, body: String, after: Int? = nil, aboutEntry: String? = nil,
    aboutEvent: Int? = nil
  ) throws -> Message {
    let name = actor.trimmingCharacters(in: .whitespacesAndNewlines)
    guard (1...80).contains(name.count) else { throw LabError("操作者应为 1 至 80 字") }
    guard !body.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
      throw LabError("留言正文不能为空")
    }
    guard !body.utf8.contains(0) else { throw LabError("留言正文不能包含空字符") }
    guard body.utf8.count <= 65_536 else { throw LabError("留言正文限 64 KB") }
    return try db.transaction {
      if let after {
        let latest = try latestMessageSeq() ?? 0
        guard latest <= after else { throw BoardChanged(latest) }
      }
      let key = UUID().uuidString.lowercased()
      try db.run(
        "INSERT INTO messages(id,actor,body,created,body_bytes,after_seq,about_entry,about_event) VALUES(?,?,?,?,?,?,?,?)",
        [
          key, name, body, String(millis()), String(body.utf8.count),
          after.map(String.init) ?? "", aboutEntry ?? "", aboutEvent.map(String.init) ?? "",
        ])
      guard let result = try message(Int(try db.run("SELECT last_insert_rowid()")[0][0]) ?? 0)
      else { throw LabError("无法读取留言") }
      return result
    }
  }
}
