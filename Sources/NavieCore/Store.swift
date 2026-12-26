import Foundation

public final class Store {
  public let home: URL
  let db: Database
  public init(_ url: URL) throws {
    home = url
    try FileManager.default.createDirectory(
      at: url, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let file = url.appendingPathComponent("navie.sqlite3")
    db = try Database(file)
    let version = try db.run("PRAGMA user_version")[0][0]
    if version == "0" {
      try db.transaction {
        if try db.run("PRAGMA user_version")[0][0] == "1" { return }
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
        try db.run("PRAGMA user_version=1")
      }
      try FileManager.default.setAttributes([.posixPermissions: 0o600], ofItemAtPath: file.path)
    }
    guard try db.run("PRAGMA application_id")[0][0] == "1312904777",
      try db.run("PRAGMA user_version")[0][0] == "1"
    else { throw LabError("数据库类型或版本不受支持") }
  }
  public func snapshot() throws -> Snapshot {
    try db.transaction(read: true) {
      var s = Snapshot()
      s.items = try db.run("SELECT data FROM entries").map { try Codec.decode($0[0]) }.sorted {
        $0.updated > $1.updated
      }
      s.events = try events()
      return s
    }
  }
  public func events(for id: String? = nil) throws -> [Event] {
    let sql =
      "SELECT id,action,note,data FROM events "
      + (id == nil ? "ORDER BY id DESC LIMIT 80" : "WHERE entry_id=? ORDER BY id DESC")
    return try db.run(sql, id.map { [$0] } ?? []).map {
      Event(id: Int($0[0])!, action: $0[1], note: $0[2], entry: try Codec.decode($0[3]))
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
  func write(_ input: Entry, _ actor: String, _ note: String, importing: Bool = false) throws
    -> Entry
  {
    var e = input
    e.actor = actor.trimmingCharacters(in: .whitespacesAndNewlines)
    e.title = e.title.trimmingCharacters(in: .whitespacesAndNewlines)
    guard (1...80).contains(e.actor.count), !e.title.isEmpty, note.count <= 8000,
      !note.utf8.contains(0)
    else { throw LabError("请填写标题和操作者，交接信息限 8000 字") }
    if !importing {
      guard e.title.count <= 300, e.body.utf8.count <= 1_048_576, e.detail.count <= 4096 else {
        throw LabError("标题限 300 字，正文限 1 MB，附加信息限 4096 字")
      }
      if !e.due.isEmpty {
        let f = DateFormatter()
        f.locale = Locale(identifier: "en_US_POSIX")
        f.dateFormat = "yyyy-MM-dd"
        guard let d = f.date(from: e.due), f.string(from: d) == e.due else {
          throw LabError("截止日期应为 yyyy-MM-dd")
        }
      }
      if let id = e.projectID {
        guard e.kind != .project, try get(id).kind == .project else { throw LabError("请选择有效项目") }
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
    if e.revision == 0 {
      e.author = e.actor
      if !importing {
        e.created = e.updated
        e.legacyID = nil
      }
      e.completed = e.phase == .done ? e.updated : nil
    } else {
      let old = try get(e.id)
      guard old.revision == e.revision, old.kind == e.kind else {
        throw LabError("记录已被修改，请重新读取后再操作")
      }
      e.created = old.created
      e.author = old.author
      e.legacyID = old.legacyID
      e.completed = e.phase == .done ? old.completed ?? e.updated : nil
      action = old.phase == e.phase ? "更新" : e.phase.label
      if old.archived != e.archived { action = e.archived ? "归档" : "恢复" }
    }
    e.revision += 1
    let data = try Codec.encode(e)
    if e.revision == 1 {
      try db.run("INSERT INTO entries VALUES(?,NULLIF(?,''),?)", [e.id, e.legacyID ?? "", data])
    } else {
      try db.run("UPDATE entries SET data=? WHERE id=?", [data, e.id])
    }
    try db.run(
      "INSERT INTO events(entry_id,action,note,data) VALUES(?,?,?,?)", [e.id, action, note, data])
    return e
  }
  public func backup() throws -> URL {
    let folder = home.appendingPathComponent("Backups")
    try FileManager.default.createDirectory(
      at: folder, withIntermediateDirectories: true, attributes: [.posixPermissions: 0o700])
    let url = folder.appendingPathComponent(
      "Navie-\(Int(Date().timeIntervalSince1970))-\(UUID().uuidString.prefix(5)).sqlite3")
    try db.run("VACUUM INTO ?", [url.path])
    guard try Database(url, readOnly: true).run("PRAGMA quick_check")[0][0] == "ok" else {
      throw LabError("备份校验失败")
    }
    return url
  }
}
