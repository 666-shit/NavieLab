import Foundation

public struct References: Codable {
  public var branch = "", commit = ""
  public var files: [String] = [], commands: [String] = []
  public init() {}
  enum Keys: String, CodingKey { case branch, commit, files, commands }
  public init(from decoder: Decoder) throws {
    let c = try decoder.container(keyedBy: Keys.self)
    branch = try c.decodeIfPresent(String.self, forKey: .branch) ?? ""
    commit = try c.decodeIfPresent(String.self, forKey: .commit) ?? ""
    files = try c.decodeIfPresent([String].self, forKey: .files) ?? []
    commands = try c.decodeIfPresent([String].self, forKey: .commands) ?? []
  }
}
public struct Handoff: Codable, Identifiable {
  public let id, entryID: String
  public let eventID: Int
  public let fromActor, toActor: String
  public let revision: Int
  public let done, remaining, blockers, nextStep: String
  public let refs: References
  public let failedPaths: String
  public let claimedBy: String
  public let claimedAt, leaseUntil: Int?
  public let created: Int
  init(_ row: [String]) throws {
    id = row[0]
    entryID = row[1]
    eventID = Int(row[2]) ?? 0
    fromActor = row[3]
    toActor = row[4]
    revision = Int(row[5]) ?? 0
    done = row[6]
    remaining = row[7]
    blockers = row[8]
    nextStep = row[9]
    refs = try parseJSON(row[10])
    failedPaths = row[11]
    claimedAt = Int(row[13])
    leaseUntil = Int(row[14])
    created = Int(row[15]) ?? 0
    claimedBy = (leaseUntil ?? 0) > millis() ? row[12] : ""
  }
}
public struct Brief: Encodable {
  public let id, title: String
  public let revision: Int
  public let phase: Phase
  public let priority: TaskPriority
  public let claimedBy: String
  public let leaseUntil: Int?
  public let handoff: Handoff?
  public let proofs: [Proof]
  public let decisions: [Decision]
}
public struct ReadyTask: Encodable {
  public let id, title: String
  public let revision: Int
  public let phase: Phase
  public let priority: TaskPriority
}
extension Store {
  func latestHandoff(_ id: String) throws -> Handoff? {
    try db.run("SELECT * FROM handoffs WHERE entry_id=? ORDER BY event_id DESC LIMIT 1", [id]).first
      .map(Handoff.init)
  }
  public func handoffs(_ id: String) throws -> [Handoff] {
    try requireEntry(id)
    return try db.run(
      "SELECT * FROM handoffs WHERE entry_id=? AND IFNULL(from_actor,'') != '' ORDER BY event_id",
      [id]
    ).map(Handoff.init)
  }
  func blocked(_ id: String) throws -> Bool {
    try !db.run(
      "SELECT 1 FROM decisions WHERE entry_id=? AND blocking=1 AND status='open' LIMIT 1", [id]
    ).isEmpty
  }
  public func brief(_ id: String) throws -> Brief {
    try db.transaction(read: true) {
      let e = try get(id)
      guard e.kind == .task else { throw LabError("仅支持任务") }
      let h = try latestHandoff(id)
      let qs = try db.run(
        "SELECT * FROM decisions WHERE entry_id=? AND status='open' ORDER BY blocking DESC,created",
        [id]
      ).map(Decision.init)
      return Brief(
        id: e.id, title: e.title, revision: e.revision, phase: e.phase,
        priority: e.effectivePriority,
        claimedBy: h?.claimedBy ?? "", leaseUntil: h?.leaseUntil,
        handoff: h?.fromActor == "" ? nil : h, proofs: try proofs(id), decisions: qs)
    }
  }
  public func ready() throws -> [ReadyTask] {
    try db.transaction(read: true) {
      let unavailable = Set(
        try db.run(
          "SELECT entry_id FROM decisions WHERE status='open' AND blocking=1 UNION SELECT entry_id FROM handoffs WHERE claimed_by IS NOT NULL AND lease_until>?",
          [String(millis())]
        ).map { $0[0] })
      return try records(includingText: false).filter {
        $0.kind == .task && !$0.archived && $0.phase != .done && !unavailable.contains($0.id)
      }.map {
        ReadyTask(
          id: $0.id, title: $0.title, revision: $0.revision, phase: $0.phase,
          priority: $0.effectivePriority)
      }
      .sorted { $0.priority.rank > $1.priority.rank }
    }
  }
  public func claim(_ id: String, actor: String, seconds: Int = 7200, release: Bool = false) throws
    -> Handoff
  {
    guard (1...31_536_000).contains(seconds), !actor.isEmpty else {
      throw LabError("租期应在 1 秒至 365 天之间")
    }
    return try db.transaction {
      let e = try task(id)
      let old = try latestHandoff(id)
      let owner = old?.claimedBy ?? ""
      if release {
        guard owner == actor else { throw LabError("仅当前认领者可释放") }
      } else {
        guard owner.isEmpty || owner == actor else { throw LabError("已由 " + owner + " 认领") }
        guard try !blocked(id) else { throw LabError("等待用户决定") }
      }
      let now = millis()
      let event = try record(
        e, actor, release ? "释放" : owner.isEmpty ? "认领" : "续租", release ? "释放任务" : "认领 \(seconds) 秒"
      )
      let key = old?.id ?? UUID().uuidString.lowercased()
      if old == nil {
        try db.run(
          "INSERT INTO handoffs(id,entry_id,event_id,revision,refs,created) VALUES(?,?,?,?,'{}',?)",
          [key, id, String(event), String(e.revision + 1), String(now)])
      }
      if release {
        try db.run(
          "UPDATE handoffs SET claimed_by=NULL,claimed_at=NULL,lease_until=NULL WHERE id=?", [key])
      } else {
        try db.run(
          "UPDATE handoffs SET claimed_by=?,claimed_at=?,lease_until=? WHERE id=?",
          [actor, String(now), String(now + seconds * 1000), key])
      }
      guard let result = try latestHandoff(id) else { throw LabError("未找到认领记录") }
      return result
    }
  }
  public func handoff(
    _ id: String, rev: Int, actor: String, to: String, done: String, remaining: String,
    blockers: String, next: String, refs: References, failed: String
  ) throws -> Handoff {
    try db.transaction {
      let e = try task(id, rev: rev)
      let h = try latestHandoff(id)
      if let h, !h.claimedBy.isEmpty && h.claimedBy != actor { throw LabError("任务已被其他 Agent 认领") }
      let event = try record(e, actor, "交接", done + " · " + next)
      let key = UUID().uuidString.lowercased()
      // Transfer the lease pointer to the newest packet. A handoff alone never claims for another actor.
      if let h {
        try db.run(
          "UPDATE handoffs SET claimed_by=NULL,claimed_at=NULL,lease_until=NULL WHERE id=?", [h.id])
      }
      try db.run(
        "INSERT INTO handoffs VALUES(?,?,?,?,?,?,?,?,?,?,?,?,NULLIF(?,''),NULLIF(?,''),NULLIF(?,''),?)",
        [
          key, id, String(event), actor, to, String(e.revision + 1), done, remaining, blockers,
          next, try Codec.encode(refs), failed, h?.claimedBy ?? "",
          h?.claimedAt.map(String.init) ?? "", h?.leaseUntil.map(String.init) ?? "",
          String(millis()),
        ])
      guard let result = try latestHandoff(id) else { throw LabError("交接失败") }
      return result
    }
  }
  func handoffIndex() throws -> [String: Handoff] {
    let rows = try db.run(
      "SELECT * FROM handoffs WHERE event_id IN (SELECT MAX(event_id) FROM handoffs GROUP BY entry_id)"
    )
    return Dictionary(
      uniqueKeysWithValues: try rows.map {
        let h = try Handoff($0)
        return (h.entryID, h)
      })
  }
}

// A run ends at a handoff. Reuse its references and the author's evidence
// since their previous handoff for this task instead of copying outputs.
public struct RunSummary: Encodable {
  public let goal: String
  public let startedAt, endedAt: Int
  public let handoff: Handoff
  public let proofIDs: [String]
}
extension Store {
  public func runs(_ id: String) throws -> [RunSummary] {
    try db.transaction(read: true) {
      try requireEntry(id)
      let packets = try db.run(
        """
        SELECT h.*,json_extract(e.data,'$.title') FROM handoffs h JOIN events e ON e.id=h.event_id
        WHERE h.entry_id=? AND h.from_actor IS NOT NULL ORDER BY h.event_id
        """, [id])
      var prior: [String: Int] = [:]
      var runs: [RunSummary] = []
      for row in packets {
        let h = try Handoff(row)
        let params = [id, String(prior[h.fromActor] ?? 0), String(h.eventID), h.fromActor]
        let start = try db.run(
          "SELECT json_extract(data,'$.updated') FROM events WHERE entry_id=? AND id>? AND id<=? AND json_extract(data,'$.actor')=? ORDER BY id LIMIT 1",
          params)
        let keys = try db.run(
          "SELECT id FROM proofs WHERE entry_id=? AND event_id>? AND event_id<=? AND actor=? ORDER BY event_id",
          params
        ).map { $0[0] }
        runs.append(
          RunSummary(
            goal: row[16],
            startedAt: start.first.flatMap { Double($0[0]) }.map(Int.init) ?? h.created,
            endedAt: h.created, handoff: h, proofIDs: keys))
        prior[h.fromActor] = h.eventID
      }
      return runs.reversed()
    }
  }
}
