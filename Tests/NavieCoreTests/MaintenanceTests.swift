import XCTest

@testable import NavieCore

final class MaintenanceTests: XCTestCase {
  func workspace() throws -> Store {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    addTeardownBlock { try FileManager.default.removeItem(at: url) }
    return try Store(url)
  }
  func testReopenAfterApproval() throws {
    let db = try workspace()
    var e = Entry(.task, "恢复进度")
    e.phase = .active
    e.progress = 63
    e = try db.save(e, by: "A")
    e.phase = .review
    e.progress = 95
    e = try db.save(e, by: "A")
    _ = try db.prove(e.id, rev: 2, actor: "A", kind: "test", ref: "ok", exit: 0)
    var done = try db.adjudicate(e.id, rev: 3, accept: true)
    XCTAssertEqual(done.progress, 100)
    XCTAssertEqual(try db.reopeningProgress(e.id), 63)
    done.archived = true
    done = try db.save(done, by: "A")
    XCTAssertThrowsError(
      try db.purge(e.id, revision: done.revision, confirmation: e.id, actor: "A"))
  }
  func testSnapshotRoundTrip() throws {
    let db = try workspace()
    let target = try workspace()
    let p = try db.save(Entry(.project, "资料"), by: "A")
    var item = Entry(.task, "中文和🌿")
    item.projectID = p.id
    item.priority = .high
    item.body = "多行\n正文"
    item = try db.save(item, by: "A")
    item.archived = true
    item = try db.save(item, by: "我")
    let file = db.home.appendingPathComponent("transfer.json")
    func write(_ entries: [Entry]) throws {
      try Codec.encode(entries).write(to: file, atomically: true, encoding: .utf8)
    }
    try write([p, p])
    XCTAssertThrowsError(try target.importRecords(file, apply: true))
    try write([item])
    XCTAssertThrowsError(try target.importRecords(file, apply: true))
    try write([item, p])
    XCTAssertEqual(try target.importRecords(file).total, 2)
    XCTAssertTrue(try target.snapshot().items.isEmpty)
    XCTAssertNotNil(try target.importRecords(file, apply: true).backup)
    item.revision = 1
    XCTAssertEqual(try Codec.encode(target.get(item.id)), try Codec.encode(item))
    XCTAssertThrowsError(try target.importRecords(file, apply: true))
    XCTAssertEqual(try target.snapshot().items.count, 2)
  }
  func testPurgeGuards() throws {
    let db = try workspace()
    func purge(_ item: Entry) throws -> URL {
      try db.purge(item.id, revision: item.revision, confirmation: item.id, actor: "Tester")
    }
    var project = try db.save(Entry(.project, "父项目"), by: "A")
    var child = Entry(.task, "任务")
    child.projectID = project.id
    child.archived = true
    child = try db.save(child, by: "A")
    project.archived = true
    project = try db.save(project, by: "A")
    XCTAssertThrowsError(try purge(project))
    _ = try db.post(actor: "A", body: "有关联", aboutEntry: child.id)
    XCTAssertThrowsError(try purge(child))
    var attachment = Entry(.note, "附件")
    attachment.archived = true
    attachment = try db.save(attachment, by: "A")
    try FileManager.default.createDirectory(
      at: db.home.appendingPathComponent("Attachments/" + attachment.id),
      withIntermediateDirectories: true)
    XCTAssertThrowsError(try purge(attachment))
    XCTAssertEqual(try db.snapshot().items.count, 3)
  }
}
