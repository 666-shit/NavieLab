import Foundation

public final class Store {
  public let home: URL
  let db: Database
  public init(_ url: URL, readOnly: Bool = false) throws {
    home = url
    if !readOnly {
      try FileManager.default.createDirectory(
        at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    }
    let file = url.appendingPathComponent("navie.sqlite3")
    db = try Database(file, readOnly: readOnly)
    let version = try db.run("PRAGMA user_version")[0][0]
    if version == "0" && !readOnly {
      try db.transaction {
        if try db.run("PRAGMA user_version")[0][0] != "0" { return }
        guard try db.run("SELECT name FROM sqlite_master WHERE type='table'").isEmpty else {
          throw LabError("该文件不是 Navie 数据库")
        }
        try db.run(
          "CREATE TABLE entries(id TEXT PRIMARY KEY, legacy TEXT UNIQUE, data TEXT NOT NULL)")
        try db.run(
          "CREATE TABLE events(id INTEGER PRIMARY KEY, entry_id TEXT NOT NULL, action TEXT NOT NULL, note TEXT NOT NULL, data TEXT NOT NULL)"
        )
        try db.run("CREATE INDEX events_by_entry ON events(entry_id,id)")
        try db.run("PRAGMA application_id=1312904777")
        try installCollaboration()
        try installBoard()
      }
      try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
    guard try db.run("PRAGMA application_id")[0][0] == "1312904777",
      ["1", "2", "3"].contains(try db.run("PRAGMA user_version")[0][0])
    else { throw LabError("数据库类型或版本不受支持") }
    if try db.run("PRAGMA user_version")[0][0] != "3" {
      guard !readOnly else { throw LabError("工作区需先升级") }
      try upgrade()
    }
  }
  public func snapshot() throws -> Snapshot {
    try db.transaction(read: true) {
      var s = Snapshot()
      s.items = try records(includingText: true)
      s.events = try events()
      return s
    }
  }
  public func events(for id: String? = nil) throws -> [Event] {
    if let id { return try history(for: id) }
    return try db.run("SELECT id,action,note,data FROM events ORDER BY id DESC LIMIT 80").map(
      Self.decodeEvent)
  }
  public func requireEntry(_ id: String) throws {
    guard try !db.run("SELECT 1 FROM entries WHERE id=?", [id]).isEmpty else {
      throw LabError("未找到记录 \(id)")
    }
  }
  public func get(_ id: String) throws -> Entry {
    guard let row = try db.run("SELECT data FROM entries WHERE id=?", [id]).first else {
      throw LabError("未找到记录 \(id)")
    }
    return try Codec.decode(row[0])
  }
  @discardableResult
  public func save(_ value: Entry, by actor: String, note: String = "") throws -> Entry {
    try db.transaction { try write(value, actor, note) }
  }
  public func undoUserChange(_ items: [Entry]) throws {
    try db.transaction {
      for item in items {
        // Only restore the immediately preceding completed version, never a caller-supplied done state.
        if item.kind == .task && item.phase == .done {
          let latest = try get(item.id)
          try checkRevision(item.revision, against: latest)
          guard latest.actor == "我",
            var saved = try version(of: item.id, revision: item.revision - 1), saved.phase == .done
          else { throw LabError("只能恢复上一个已完成版本") }
          saved.revision = item.revision
          _ = try write(saved, "我", "撤销上一次操作", approved: true)
        } else {
          _ = try write(item, "我", "撤销上一次操作")
        }
      }
    }
  }

  func write(
    _ input: Entry, _ actor: String, _ note: String, importing: Bool = false,
    actionName: String? = nil, approved: Bool = false
  ) throws
    -> Entry
  {
    var e = input
    e.actor = actor.trimmingCharacters(in: .whitespacesAndNewlines)
    e.title = e.title.trimmingCharacters(in: .whitespacesAndNewlines)
    let old = e.revision > 0 ? try get(e.id) : nil
    if let old {
      try checkRevision(e.revision, against: old)
      guard old.kind == e.kind else { throw LabError("记录类型不可修改") }
    }
    guard (1...80).contains(e.actor.count) else { throw LabError("操作者应为 1 至 80 字") }
    guard e.kind == .task || e.priority == nil else { throw LabError("仅任务支持优先级") }
    guard !e.title.isEmpty else { throw LabError("标题不能为空") }
    guard note.count <= 8000, !note.utf8.contains(0) else { throw LabError("交接信息限 8000 字且不能包含空字符") }
    if !importing && !approved && needsApproval(e, previous: old) {
      e.phase = .review
      e.progress = min(e.progress, 99)
    }
    if !importing {
      guard e.title.count <= 300 else { throw LabError("标题限 300 字") }
      guard e.body.utf8.count <= 1_048_576 else { throw LabError("正文限 1 MB") }
      guard e.detail.count <= 4096 else { throw LabError("附加信息限 4096 字") }
      guard e.due.isEmpty || DueWindow.valid(e.due) else { throw LabError("截止日期应为 yyyy-MM-dd") }
      if let id = e.projectID {
        let parent = try get(id)
        guard e.kind != .project, parent.kind == .project else { throw LabError("请选择有效项目") }
        // Keep historical links editable, but never create a link to an archived project.
        if parent.archived {
          guard old?.projectID == id else {
            throw LabError("不能关联已归档项目，请先恢复项目")
          }
        }
      }
    }
    guard (0...100).contains(e.progress) else { throw LabError("进度范围为 0 至 100") }
    if !e.kind.tracks {
      guard e.phase == .todo, e.progress == 0, e.due.isEmpty else {
        throw LabError("仅项目和任务有进度、状态与截止日期")
      }
    } else {
      if e.phase == .done { e.progress = 100 }
      if e.phase == .todo { e.progress = 0 }
      if e.phase != .done && e.progress == 100 { throw LabError("100% 需要设为 done") }
    }
    var action = importing ? "导入" : "新建"
    if !importing { e.updated = Date() }
    if let old {
      e.created = old.created
      e.author = old.author
      e.legacyID = old.legacyID
      e.completed = e.phase == .done ? old.completed ?? e.updated : nil
      action = old.phase == e.phase ? "更新" : e.phase.label
      if old.archived != e.archived { action = e.archived ? "归档" : "恢复" }
    } else {
      e.author = e.actor
      if !importing {
        e.created = e.updated
        e.legacyID = nil
      }
      e.completed = e.phase == .done ? e.updated : nil
    }
    e.revision += 1
    let data = try Codec.encode(e)
    if e.revision == 1 {
      try db.run("INSERT INTO entries VALUES(?,NULLIF(?,''),?)", [e.id, e.legacyID ?? "", data])
    } else {
      try db.run("UPDATE entries SET data=? WHERE id=?", [data, e.id])
    }
    try db.run(
      "INSERT INTO events(entry_id,action,note,data) VALUES(?,?,?,?)",
      [e.id, actionName ?? action, note, data])
    return e
  }
  public func backup() throws -> URL {
    let folder = home.appendingPathComponent("Backups")
    try FileManager.default.createDirectory(
      at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let url = folder.appendingPathComponent(
      "Navie-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(5)).sqlite3")
    try db.run("VACUUM INTO ?", [url.path])
    try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: url.path)
    guard try Database(url, readOnly: true).run("PRAGMA quick_check")[0][0] == "ok" else {
      throw LabError("备份校验失败")
    }
    return url
  }
}
