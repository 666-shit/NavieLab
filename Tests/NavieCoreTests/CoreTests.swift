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
  func testArchivedProjectLinks() throws {
    var parent = try store.save(Entry(.project, "项目"), by: "A")
    var task = Entry(.task, "已关联")
    task.projectID = parent.id
    task = try store.save(task, by: "A")
    var note = try store.save(Entry(.note, "独立笔记"), by: "B")
    parent.archived = true
    parent = try store.save(parent, by: "B")
    note.projectID = parent.id
    XCTAssertThrowsError(try store.save(note, by: "A"))
    var newTask = Entry(.task, "新任务")
    newTask.projectID = parent.id
    XCTAssertThrowsError(try store.save(newTask, by: "A"))
    XCTAssertEqual(try store.snapshot().items.count, 3)
    task.phase = .done
    XCTAssertEqual(try store.save(task, by: "A").projectID, parent.id)
    parent.archived = false
    try store.save(parent, by: "B")
    XCTAssertEqual(try store.save(newTask, by: "A").projectID, parent.id)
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
    XCTAssertEqual(events.first?.entry.phase, .review)
    XCTAssertNil(events.first?.entry.completed)
  }
  func testReopenAndArchive() throws {
    var e = Entry(.task, "测试")
    e.phase = .done
    e = try store.save(e, by: "A")
    XCTAssertThrowsError(try store.adjudicate(e.id, rev: e.revision, accept: true))
    _ = try store.prove(e.id, rev: e.revision, actor: "A", kind: "test", ref: "unit", exit: 0)
    e = try store.adjudicate(e.id, rev: e.revision + 1, accept: true)
    XCTAssertEqual(e.progress, 100)
    XCTAssertNotNil(e.completed)
    XCTAssertEqual(try store.proofs(e.id).first?.state, "accepted")
    e.phase = .todo
    e.archived = true
    e = try store.save(e, by: "B")
    XCTAssertNil(e.completed)
    XCTAssertEqual(e.progress, 0)
    XCTAssertTrue(try store.snapshot().visible.isEmpty)
    XCTAssertEqual(try store.events(for: e.id)[1].entry.phase, .done)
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
