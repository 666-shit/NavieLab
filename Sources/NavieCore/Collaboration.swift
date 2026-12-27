import Foundation

extension Store {
  // All three tables belong to a single schema version. Existing JSON stays untouched.
  func installCollaboration() throws {
    try db.run(
      """
      CREATE TABLE decisions(
        id TEXT PRIMARY KEY,entry_id TEXT NOT NULL REFERENCES entries(id),asked_by TEXT NOT NULL,
        question TEXT NOT NULL,options TEXT NOT NULL,recommended TEXT NOT NULL,default_action TEXT,
        risk TEXT CHECK(risk IN ('low','medium','high')),blocking INTEGER CHECK(blocking IN (0,1)),
        status TEXT CHECK(status IN ('open','answered','withdrawn')),answer TEXT,answer_note TEXT,
        answered_at INTEGER,created INTEGER NOT NULL,event_id INTEGER NOT NULL REFERENCES events(id))
      """)
    try db.run("CREATE INDEX decision_queue ON decisions(status,entry_id)")
    try db.run(
      """
      CREATE TABLE proofs(
        id TEXT PRIMARY KEY,entry_id TEXT NOT NULL REFERENCES entries(id),event_id INTEGER NOT NULL REFERENCES events(id),
        actor TEXT NOT NULL,kind TEXT CHECK(kind IN ('commit','file','url','screenshot','test','build')),
        ref TEXT NOT NULL,command TEXT,exit_code INTEGER,output TEXT,sha256 TEXT,verified_at INTEGER,
        state TEXT CHECK(state IN ('claimed','evidenced','accepted','rejected')),created INTEGER NOT NULL,attachment TEXT)
      """)
    try db.run("CREATE INDEX proof_task ON proofs(entry_id,event_id)")
    try db.run(
      """
      CREATE TABLE handoffs(
        id TEXT PRIMARY KEY,entry_id TEXT NOT NULL REFERENCES entries(id),event_id INTEGER NOT NULL REFERENCES events(id),
        from_actor TEXT,to_actor TEXT,revision INTEGER,done TEXT,remaining TEXT,blockers TEXT,next_step TEXT,
        refs TEXT,failed_paths TEXT,claimed_by TEXT,claimed_at INTEGER,lease_until INTEGER,created INTEGER NOT NULL)
      """)
    try db.run("CREATE INDEX handoff_task ON handoffs(entry_id,event_id)")
    try db.run("PRAGMA user_version=2")
  }

  func upgrade() throws {
    let watermark = try db.run("PRAGMA data_version")
    _ = try backup()
    try db.transaction {
      let version = try db.run("PRAGMA user_version")[0][0]
      if version == "3" { return }
      guard try db.run("PRAGMA data_version") == watermark else {
        throw LabError("备份期间工作区发生变化，请重新打开后升级")
      }
      if version == "1" { try installCollaboration() }
      try installBoard()
    }
  }

  func task(_ id: String, rev: Int? = nil) throws -> Entry {
    let e = try get(id)
    guard e.kind == .task, !e.archived, e.phase != .done else { throw LabError("需要未归档、未完成的任务") }
    if let rev { try checkRevision(rev, against: e) }
    return e
  }

  func record(_ task: Entry, _ actor: String, _ action: String, _ note: String) throws -> Int {
    _ = try write(task, actor, note, actionName: action)
    guard let event = Int(try db.run("SELECT last_insert_rowid()")[0][0]) else {
      throw LabError("无法读取事件编号")
    }
    return event
  }
}
func millis() -> Int { Int(Date().timeIntervalSince1970 * 1000) }
func parseJSON<T: Decodable>(_ raw: String) throws -> T {
  try JSONDecoder().decode(T.self, from: Data(raw.utf8))
}

public struct DecisionOption: Codable {
  public let key, label, pros, cons: String
  public init(key: String, label: String, pros: String = "", cons: String = "") {
    self.key = key
    self.label = label
    self.pros = pros
    self.cons = cons
  }
}
public struct Decision: Codable, Identifiable {
  public let id, entryID, askedBy, question: String
  public let options: [DecisionOption]
  public let recommended, defaultAction, risk: String
  public let blocking: Bool
  public let status, answer, answerNote: String
  public let answeredAt: Int?
  public let created, eventID: Int
  init(_ r: [String]) throws {
    id = r[0]
    entryID = r[1]
    askedBy = r[2]
    question = r[3]
    options = try parseJSON(r[4])
    recommended = r[5]
    defaultAction = r[6]
    risk = r[7]
    blocking = r[8] == "1"
    status = r[9]
    answer = r[10]
    answerNote = r[11]
    answeredAt = Int(r[12])
    created = Int(r[13]) ?? 0
    eventID = Int(r[14]) ?? 0
  }
}
extension Store {
  public func inbox(open: Bool = true) throws -> [Decision] {
    let filter =
      open
      ? "WHERE status='open' AND entry_id IN (SELECT id FROM entries WHERE NOT json_extract(data,'$.archived'))"
      : ""
    return try db.run("SELECT * FROM decisions \(filter) ORDER BY blocking DESC,created").map(
      Decision.init)
  }
  func decision(_ id: String) throws -> Decision {
    guard let r = try db.run("SELECT * FROM decisions WHERE id=?", [id]).first else {
      throw LabError("问题不存在")
    }
    return try Decision(r)
  }
  public func decisions(since: Int) throws -> [Decision] {
    try db.run(
      "SELECT * FROM decisions WHERE event_id>? AND (status='answered' OR answer='undo') ORDER BY event_id",
      [String(since)]
    ).map(Decision.init)
  }
  public func ask(
    _ id: String, actor: String, question: String, options: [DecisionOption], recommend: String,
    risk: String, blocking: Bool = true, fallback: String = ""
  ) throws -> Decision {
    guard !question.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty, options.count >= 2,
      Set(options.map(\.key)).count == options.count,
      options.allSatisfy({
        !$0.label.isEmpty && !$0.key.isEmpty
          && !["edit", "respond", "return", "undo"].contains($0.key)
      }),
      options.contains(where: { $0.key == recommend }), ["low", "medium", "high"].contains(risk)
    else { throw LabError("请提供有效问题、至少两个不同选项、推荐项及风险级别") }
    return try db.transaction {
      var e = try task(id)
      if blocking { e.phase = .review }
      let event = try record(e, actor, "提问", question)
      let key = UUID().uuidString.lowercased()
      try db.run(
        "INSERT INTO decisions VALUES(?,?,?,?,?,?,?,?,?,'open',NULL,NULL,NULL,?,?)",
        [
          key, id, actor, question, try Codec.encode(options), recommend, fallback, risk,
          blocking ? "1" : "0", String(millis()), String(event),
        ])
      return try decision(key)
    }
  }
  public func answer(
    _ id: String, choose: String, note: String = "", expected: Int? = nil, revision: Int? = nil
  ) throws -> Decision {
    try db.transaction {
      let d = try decision(id)
      guard d.status == "open", expected == nil || expected == d.eventID else {
        throw LabError("问题已更新，请刷新")
      }
      guard
        d.options.contains(where: { $0.key == choose }) || choose == "return"
          || (["edit", "respond"].contains(choose)
            && !note.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
      else { throw LabError("答复无效") }
      var e = try task(d.entryID, rev: revision)
      if choose == "return",
        try db.run(
          "SELECT id FROM decisions WHERE entry_id=? AND id<>? AND blocking=1 AND status='open'",
          [e.id, d.id]
        ).isEmpty
      {
        e.phase = .active
      }
      let event = try record(e, "我", "已决定", "\(d.question) · \(choose) \(note)")
      try db.run(
        "UPDATE decisions SET status='answered',answer=?,answer_note=?,answered_at=?,event_id=? WHERE id=?",
        [choose, note, String(millis()), String(event), id])
      return try decision(id)
    }
  }
  public func undoAnswer(_ answered: Decision, previous: Entry) throws {
    try db.transaction {
      let d = try decision(answered.id)
      guard d.status == "answered", d.eventID == answered.eventID, d.entryID == previous.id else {
        throw LabError("决定已变化")
      }
      var e = try task(d.entryID, rev: previous.revision + 1)
      e.phase = previous.phase
      let event = try record(e, "我", "撤销决定", d.question)
      try db.run(
        "UPDATE decisions SET status='open',answer='undo',answer_note=NULL,answered_at=NULL,event_id=? WHERE id=?",
        [String(event), d.id])
    }
  }
}
