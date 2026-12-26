import Foundation
import SQLite3

// A connection is confined to the caller's thread. Transactions serialize writers across processes.
final class Database {
  private let db: OpaquePointer
  init(_ file: URL, readOnly: Bool = false) throws {
    var handle: OpaquePointer?
    let flags = readOnly ? SQLITE_OPEN_READONLY : SQLITE_OPEN_READWRITE | SQLITE_OPEN_CREATE
    guard sqlite3_open_v2(file.path, &handle, flags, nil) == SQLITE_OK, let connection = handle
    else {
      let text = handle.map { String(cString: sqlite3_errmsg($0)) } ?? "无法打开"
      sqlite3_close(handle)
      throw LabError("数据库无法打开：\(file.path) · \(text)")
    }
    db = connection
    sqlite3_busy_timeout(db, 5000)
    try run("PRAGMA trusted_schema=OFF")
  }
  deinit { sqlite3_close(db) }
  var error: LabError { LabError(String(cString: sqlite3_errmsg(db))) }
  @discardableResult
  func run(_ sql: String, _ args: [String] = []) throws -> [[String]] {
    var stmt: OpaquePointer?
    guard sqlite3_prepare_v2(db, sql, -1, &stmt, nil) == SQLITE_OK else { throw error }
    defer { sqlite3_finalize(stmt) }
    for (idx, arg) in args.enumerated() {
      guard !arg.utf8.contains(0),
        sqlite3_bind_text(
          stmt, Int32(idx + 1), arg, -1, unsafeBitCast(-1, to: sqlite3_destructor_type.self))
          == SQLITE_OK
      else { throw error }
    }
    var rows = [[String]]()
    while true {
      switch sqlite3_step(stmt) {
      case SQLITE_ROW:
        rows.append(
          (0..<sqlite3_column_count(stmt)).map { i in
            guard let p = sqlite3_column_text(stmt, i) else { return "" }
            return String(
              decoding: UnsafeBufferPointer(start: p, count: Int(sqlite3_column_bytes(stmt, i))),
              as: UTF8.self)
          })
      case SQLITE_DONE: return rows
      default: throw error
      }
    }
  }
  func transaction<T>(read: Bool = false, _ block: () throws -> T) throws -> T {
    try run(read ? "BEGIN" : "BEGIN IMMEDIATE")
    do {
      let output = try block()
      try run("COMMIT")
      return output
    } catch {
      _ = try? run("ROLLBACK")
      throw error
    }
  }
}
