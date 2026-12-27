import Foundation

extension Store {
  public func reopeningProgress(_ id: String) throws -> Int {
    let rows = try db.run(
      """
      SELECT json_extract(data,'$.progress') FROM events
      WHERE entry_id=? AND json_extract(data,'$.phase') IN ('active','review','todo')
      ORDER BY CASE json_extract(data,'$.phase') WHEN 'active' THEN 0 ELSE 1 END,id DESC LIMIT 1
      """, [id])
    return min(99, max(0, Int(rows.first?.first ?? "") ?? 0))
  }

  public func importRecords(_ file: URL, apply: Bool = false) throws -> ImportReport {
    let handle = try FileHandle(forReadingFrom: file)
    defer { try? handle.close() }
    let header = try handle.read(upToCount: 16) ?? Data()
    if header == Data("SQLite format 3\0".utf8) { return try legacy(file, apply: apply) }
    let decoder = JSONDecoder()
    decoder.dateDecodingStrategy = .millisecondsSince1970
    let data = try Data(contentsOf: file, options: .mappedIfSafe)
    guard let entries = try? decoder.decode([Entry].self, from: data) else {
      throw LabError("仅支持旧工作台 workbench.sqlite3 或 Navie Lab 导出的 JSON 数组。Markdown 不能回灌。")
    }
    func requireEmpty() throws {
      guard
        try db.run(
          "SELECT 1 FROM entries UNION ALL SELECT 1 FROM events UNION ALL SELECT 1 FROM messages LIMIT 1"
        ).isEmpty
      else { throw LabError("JSON 仅可导入空工作区，请新建工作区以免覆盖现有记录。") }
    }
    try requireEmpty()
    var ids = Set<String>()
    var legacyIDs = Set<String>()
    let projects = Set(entries.filter { $0.kind == .project }.map(\.id))
    var report = ImportReport()
    report.format = "json"
    for e in entries {
      guard UUID(uuidString: e.id) != nil, ids.insert(e.id).inserted,
        !e.title.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
        e.revision > 0, (0...100).contains(e.progress),
        e.kind == .task || e.priority == nil,
        e.kind.tracks || (e.phase == .todo && e.progress == 0 && e.due.isEmpty),
        e.phase != .todo || e.progress == 0, (e.phase == .done) == (e.progress == 100),
        e.projectID.map({ e.kind != .project && projects.contains($0) }) ?? true,
        e.legacyID.map({ !$0.isEmpty && !$0.utf8.contains(0) && legacyIDs.insert($0).inserted })
          ?? true
      else { throw LabError("JSON 记录无效、ID 重复或项目关联缺失：\(e.id)") }
      report.counts[e.kind.rawValue, default: 0] += 1
    }
    guard apply, !entries.isEmpty else { return report }
    report.backup = try backup().path
    try db.transaction {
      try requireEmpty()
      for var e in entries {
        e.revision = 1
        let encoded = try Codec.encode(e)
        try db.run(
          "INSERT INTO entries VALUES(?,NULLIF(?,''),?)", [e.id, e.legacyID ?? "", encoded])
        try db.run(
          "INSERT INTO events(entry_id,action,note,data) VALUES(?,'导入','JSON 快照',?)",
          [e.id, encoded])
      }
    }
    return report
  }

  public func purge(_ id: String, revision: Int, confirmation: String, actor: String) throws -> URL
  {
    guard !actor.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
      UUID(uuidString: id) != nil, confirmation == id
    else { throw LabError("请指定操作者，并用 --confirm 再次输入完整 ID") }
    func validate() throws {
      let e = try get(id)
      try checkRevision(revision, against: e)
      guard e.archived else { throw LabError("只允许清理已归档的记录") }
      guard
        try db.run(
          """
          SELECT 1 FROM entries WHERE json_extract(data,'$.projectID')=?1
          UNION ALL SELECT 1 FROM decisions WHERE entry_id=?1
          UNION ALL SELECT 1 FROM proofs WHERE entry_id=?1
          UNION ALL SELECT 1 FROM handoffs WHERE entry_id=?1
          UNION ALL SELECT 1 FROM messages WHERE about_entry=?1 OR about_event IN
          (SELECT id FROM events WHERE entry_id=?1) LIMIT 1
          """, [id]
        ).isEmpty,
        !FileManager.default.fileExists(
          atPath: home.appendingPathComponent("Attachments").appendingPathComponent(id).path)
      else { throw LabError("记录仍有关联、协作历史或附件，不能清理") }
    }
    try validate()
    let copy = try backup()
    try db.transaction {
      try validate()
      try db.run("DELETE FROM events WHERE entry_id=?", [id])
      try db.run("DELETE FROM entries WHERE id=?", [id])
    }
    return copy
  }
}
