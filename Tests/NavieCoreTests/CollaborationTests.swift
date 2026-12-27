import XCTest

@testable import NavieCore

final class CollaborationTests: XCTestCase {
  func testMigration() throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: home) }
    let v1 = try Store(home)
    _ = try v1.save(Entry(.task, "旧任务"), by: "A")
    for table in ["decisions", "proofs", "handoffs", "messages"] {
      try v1.db.run("DROP TABLE " + table)
    }
    try v1.db.run("PRAGMA user_version=1")
    let old = try v1.db.run("SELECT * FROM entries")
    let events = try v1.db.run("SELECT * FROM events")
    let folder = home.appendingPathComponent("Backups")
    try Data().write(to: folder)
    XCTAssertThrowsError(try Store(home))
    XCTAssertEqual(try v1.db.run("PRAGMA user_version"), [["1"]])
    try FileManager.default.removeItem(at: folder)
    let upgraded = try Store(home)
    XCTAssertEqual(try upgraded.db.run("PRAGMA user_version"), [["3"]])
    XCTAssertEqual(try upgraded.db.run("SELECT COUNT(*) FROM messages"), [["0"]])
    let backup = try XCTUnwrap(
      FileManager.default.contentsOfDirectory(at: folder, includingPropertiesForKeys: nil).first)
    let snapshot = try Database(backup, readOnly: true)
    XCTAssertEqual(try snapshot.run("PRAGMA user_version"), [["1"]])
    XCTAssertTrue(try snapshot.run("SELECT name FROM sqlite_master WHERE name='messages'").isEmpty)
    for db in [snapshot, upgraded.db] {
      XCTAssertEqual(try db.run("SELECT * FROM entries"), old)
      XCTAssertEqual(try db.run("SELECT * FROM events"), events)
    }
  }
}

extension CollaborationTests {
  func testRejectAndResubmit() throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: home) }
    let store = try Store(home)
    var item = Entry(.task, "验收")
    item.phase = .review
    item = try store.save(item, by: "A")
    _ = try store.prove(item.id, rev: 1, actor: "A", kind: "test", ref: "failed", exit: 1)
    var returned = try store.adjudicate(item.id, rev: 2, accept: false)
    XCTAssertEqual(returned.phase, .active)
    returned.phase = .done
    let resubmitted = try store.save(returned, by: "A")
    XCTAssertEqual(resubmitted.phase, .review)
    XCTAssertThrowsError(try store.adjudicate(item.id, rev: 4, accept: true))
    _ = try store.prove(item.id, rev: 4, actor: "A", kind: "test", ref: "fixed", exit: 0)
    let options = [DecisionOption(key: "A", label: "a"), DecisionOption(key: "B", label: "b")]
    let d = try store.ask(
      item.id, actor: "A", question: "q", options: options, recommend: "A", risk: "low")
    XCTAssertThrowsError(try store.adjudicate(item.id, rev: 6, accept: true))
    let base = try store.get(item.id)
    let a = try store.answer(d.id, choose: "A")
    try store.undoAnswer(a, previous: base)
    XCTAssertEqual(try store.inbox().count, 1)
    _ = try store.answer(d.id, choose: "B")
    var done = try store.adjudicate(item.id, rev: 9, accept: true)
    XCTAssertEqual(try store.proofs(item.id).map { $0.state }, ["accepted", "rejected"])
    var reopen = done
    reopen.phase = .todo
    reopen.progress = 0
    let opened = try store.save(reopen, by: "我")
    done.revision = opened.revision
    try store.undoUserChange([done])
    XCTAssertEqual(try store.get(item.id).phase, .done)
  }

  func testHandoffLogOrder() throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: home) }
    let store = try Store(home)
    let item = try store.save(Entry(.task, "交接日志"), by: "我")
    _ = try store.claim(item.id, actor: "A")
    var current = try store.get(item.id)
    _ = try store.handoff(
      item.id, rev: current.revision, actor: "A", to: "B", done: "第一步", remaining: "其余",
      blockers: "无", next: "第二步", refs: References(), failed: "")
    current = try store.get(item.id)
    _ = try store.claim(item.id, actor: "A", release: true)
    _ = try store.claim(item.id, actor: "B")
    current = try store.get(item.id)
    _ = try store.handoff(
      item.id, rev: current.revision, actor: "B", to: "A", done: "第二步完成", remaining: "无",
      blockers: "无", next: "验收", refs: References(), failed: "")
    XCTAssertEqual(try store.handoffs(item.id).map(\.done), ["第一步", "第二步完成"])
  }

  func testUndoAcceptanceRestoresReview() throws {
    let home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: home) }
    let store = try Store(home)
    var item = Entry(.task, "撤销验收")
    item.phase = .review
    item.progress = 60
    item = try store.save(item, by: "我")
    _ = try store.prove(item.id, rev: item.revision, actor: "我", kind: "test", ref: "pass", exit: 0)
    _ = try store.prove(item.id, rev: item.revision + 1, actor: "我", kind: "commit", ref: "abc")
    let accepted = try store.adjudicate(item.id, rev: item.revision + 2, accept: true)
    XCTAssertEqual(accepted.phase, .done)
    XCTAssertEqual(accepted.progress, 100)
    XCTAssertEqual(Set(try store.proofs(item.id).map(\.state)), ["accepted"])

    let undone = try store.undoAdjudicate(accepted.id, rev: accepted.revision)
    XCTAssertEqual(undone.phase, .review)
    XCTAssertEqual(undone.progress, 60)
    XCTAssertNil(undone.completed)
    XCTAssertEqual(undone.actor, "我")
    XCTAssertEqual(try store.get(item.id).phase, .review)
    let proofs = try store.proofs(item.id)
    XCTAssertEqual(Set(proofs.map(\.state)), ["evidenced", "claimed"])
    XCTAssertTrue(proofs.allSatisfy { $0.verifiedAt == nil })
    XCTAssertEqual(try store.events(for: item.id).first?.action, "撤销验收")
    XCTAssertThrowsError(try store.undoAdjudicate(accepted.id, rev: accepted.revision))

    // The restored proofs are still eligible, so the task can be accepted again.
    let again = try store.adjudicate(item.id, rev: undone.revision, accept: true)
    XCTAssertEqual(again.phase, .done)
  }
}
