import Foundation

public struct ImportReport: Codable {
  public var counts: [String: Int] = [:]
  public var skipped = 0
  public var total: Int { counts.values.reduce(0, +) }
  public var backup: String?
  public var format: String?
}

extension Store {
  public func legacy(_ url: URL, apply: Bool = false) throws -> ImportReport {
    let source = try Database(url, readOnly: true)
    let layouts: [(String, Kind, String, String)] = [
      ("tasks", .task, "description", "status,due_date"),
      ("projects", .project, "description", "status,due_date"),
      ("ideas", .idea, "content", "tags,''"),
      ("knowledge", .knowledge, "content", "source,''"),
      ("prompts", .prompt, "content", "category,''"),
      ("notes", .note, "content", "'',''"),
    ]
    var report = ImportReport()
    if apply { report.backup = try backup().path }
    return try source.transaction(read: true) {
      let tables = try source.run("SELECT name FROM sqlite_master WHERE type='table'").map { $0[0] }
      guard layouts.dropLast().allSatisfy({ tables.contains($0.0) }) else {
        throw LabError("请选择旧工作台 data 目录下的 workbench.sqlite3")
      }
      let f = DateFormatter()
      f.locale = Locale(identifier: "en_US_POSIX")
      f.timeZone = TimeZone(secondsFromGMT: 0)
      f.dateFormat = "yyyy-MM-dd HH:mm:ss"
      return try db.transaction(read: !apply) {
        for (table, kind, body, meta) in layouts where tables.contains(table) {
          let updated = kind == .note ? "created_at" : "updated_at"
          let columns = apply ? "id,title,\(body),\(meta),created_at,\(updated)" : "id"
          let rows = try source.run("SELECT \(columns) FROM \(table) ORDER BY id")
          for row in rows {
            let token = "workbench/\(table)/\(row[0])"
            if try !db.run("SELECT 1 FROM entries WHERE legacy=?", [token]).isEmpty {
              report.skipped += 1
              continue
            }
            report.counts[kind.rawValue, default: 0] += 1
            guard apply else { continue }
            var item = Entry(
              kind,
              row[1].trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "未命名 · " + token : row[1])
            item.legacyID = token
            item.body = row[2]
            item.due = row[4]
            if kind.tracks {
              item.phase = ["进行中": .active, "已完成": .done][row[3]] ?? .todo
              item.detail = "原状态：" + row[3]
            } else {
              item.detail = row[3]
            }
            guard let created = f.date(from: row[5]), let modified = f.date(from: row[6]) else {
              throw LabError("旧版日期格式异常：\(token)")
            }
            item.created = created
            item.updated = modified
            _ = try write(item, "旧工作台", token, importing: true)
          }
        }
        return report
      }
    }
  }
}
