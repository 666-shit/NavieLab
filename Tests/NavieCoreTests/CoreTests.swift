import SQLite3
import XCTest

@testable import NavieCore

final class CoreTests: XCTestCase {
  var root: URL!
  var store: Store!
  override func setUpWithError() throws {
    root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    store = try Store(root)
  }
  override func tearDownWithError() throws {
    store = nil
    try FileManager.default.removeItem(at: root)
  }
  func testConflictAndHandoff() throws {
    let other = try Store(root)
    var e = try store.save(Entry(.task, "测试"), by: "A")
    let stale = try other.get(e.id)
    e.phase = .done
    try store.save(e, by: "B", note: "交付")
    XCTAssertThrowsError(try other.save(stale, by: "C"))
    let events = try other.events(for: e.id)
    XCTAssertEqual(events.map { $0.entry.actor }, ["B", "A"])
    XCTAssertEqual(events.first?.note, "交付")
    XCTAssertEqual(events.first?.entry.progress, 100)
    XCTAssertNotNil(events.first?.entry.completed)
  }
  func testReopenAndArchive() throws {
    var e = Entry(.task, "测试")
    e.phase = .done
    e = try store.save(e, by: "A")
    e.phase = .todo
    e.archived = true
    e = try store.save(e, by: "B")
    XCTAssertNil(e.completed)
    XCTAssertEqual(e.progress, 0)
    XCTAssertTrue(try store.snapshot().visible.isEmpty)
    XCTAssertEqual(try store.events(for: e.id).last?.entry.phase, .done)
  }
  func testBadInputs() throws {
    var e = Entry(.task, "  ")
    XCTAssertThrowsError(try store.save(e, by: "A"))
    e.title = "有效"
    e.due = "2026-02-29"
    XCTAssertThrowsError(try store.save(e, by: "A"))
    e.due = ""
    e.projectID = "missing"
    XCTAssertThrowsError(try store.save(e, by: "A"))
    XCTAssertTrue(try store.snapshot().events.isEmpty)
  }
  func testSnapshotRestore() throws {
    let e = try store.save(Entry(.project, "中文 ' 🌿"), by: "A")
    let file = try store.backup()
    let home = root.appendingPathComponent("restored")
    try FileManager.default.createDirectory(at: home, withIntermediateDirectories: true)
    try FileManager.default.copyItem(at: file, to: home.appendingPathComponent("navie.sqlite3"))
    XCTAssertEqual(try Store(home).get(e.id).title, e.title)
  }
  func legacy(_ bad: Bool) throws -> URL {
    let url = root.appendingPathComponent("legacy.db")
    let d = try Database(url)
    for table in ["tasks", "projects", "ideas", "knowledge", "prompts", "notes"] {
      try d.run(
        "CREATE TABLE \(table)(id,title,description,content,category,tags,source,status,due_date,created_at,updated_at)"
      )
      let date = bad && table == "notes" ? "bad" : "2026-01-02 08:00:00"
      try d.run(
        "INSERT INTO \(table) VALUES(1,'原始','说明','正文','分类','标签','出处','已完成','',?,?)", [date, date])
    }
    return url
  }
  func testPreviewImportIdempotency() throws {
    let source = try legacy(false)
    let before = try Data(contentsOf: source)
    XCTAssertEqual(try store.legacy(source).total, 6)
    XCTAssertTrue(try store.snapshot().items.isEmpty)
    XCTAssertEqual(try store.legacy(source, apply: true).total, 6)
    XCTAssertEqual(try store.legacy(source, apply: true).skipped, 6)
    XCTAssertEqual(try store.snapshot().tasks.first?.progress, 100)
    XCTAssertEqual(try store.snapshot().visible.count, 6)
    XCTAssertEqual(before, try Data(contentsOf: source))
  }
  func testRollback() throws {
    let source = try legacy(true)
    XCTAssertThrowsError(try store.legacy(source, apply: true))
    XCTAssertTrue(try store.snapshot().items.isEmpty)
    XCTAssertTrue(try store.snapshot().events.isEmpty)
  }
}
