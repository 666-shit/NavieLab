import Foundation
import XCTest

@testable import NavieCore

final class Phase3Tests: XCTestCase {
  func workspace() throws -> Store {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
    addTeardownBlock { try FileManager.default.removeItem(at: url) }
    return try Store(url)
  }

  func testCalendarAndSearch() throws {
    let now = try XCTUnwrap(ISO8601DateFormatter().date(from: "2026-03-08T07:30:00Z"))
    let w = DueWindow(
      now: now, days: 2, timeZone: try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles")))
    XCTAssertEqual(w.today, "2026-03-07")
    XCTAssertEqual(w.endExclusive, "2026-03-09")
    XCTAssertFalse(DueWindow.valid("2026-02-29"))
    var task = Entry(.task, "交接")
    task.body = String(repeating: "工作", count: 600) + "🌿 Café 测试"
    XCTAssertTrue(task.hit(for: "cafe")?.snippet.contains("Café") == true)
    XCTAssertNotNil(CommandMatch.rank("bkp", in: "备份", aliases: "backup"))
    task.due = "2026-03-06"
    XCTAssertEqual(w.bucket(for: task), .overdue)
    task.due = w.endExclusive
    XCTAssertTrue(w.reminders(in: [task]).isEmpty)
    task.due = w.today
    task.phase = .done
    XCTAssertNil(w.bucket(for: task))
    task.phase = .active
    task.archived = true
    XCTAssertNil(w.bucket(for: task))
  }

  func testCursorAndMerge() throws {
    let db = try workspace()
    let base = try db.save(Entry(.task, "任务"), by: "A")
    var draft = base
    draft.title = "local"
    var other = base
    other.body = "remote"
    let latest = try db.save(other, by: "B")
    XCTAssertThrowsError(try db.save(draft, by: "A")) { error in
      XCTAssertEqual((error as? RevisionConflict)?.changedFields, ["body"])
    }
    let page = try db.revisions(for: base.id, limit: 1)
    let merge = DraftMerge(base: base, draft: draft, latest: latest)
    XCTAssertTrue(merge.overlap.isEmpty)
    let merged = try db.save(merge.combined(keepLocal: false), by: "A")
    XCTAssertEqual(merged.body, "remote")
    XCTAssertEqual(merged.title, "local")
    XCTAssertEqual(
      try db.revisions(for: base.id, before: XCTUnwrap(page.first).id).map { $0.revision }, [1])
    draft.body = "contradiction"
    XCTAssertTrue(DraftMerge(base: base, draft: draft, latest: latest).overlap.contains(.body))
    XCTAssertEqual(try db.records(includingText: false).first?.body, "")
    XCTAssertEqual(try db.workspaceRead().snapshot.events.first?.entry.body, "")
  }

  func testArchiveAndRollback() throws {
    let db = try workspace()
    let file = db.home.appendingPathComponent("测试.txt")
    let bytes = Data("text".utf8)
    try bytes.write(to: file)
    XCTAssertThrowsError(try db.archiveFiles([file, db.home], by: "Test"))
    XCTAssertTrue(try db.records(includingText: true).isEmpty)
    var saved = try db.archiveFiles([file, file], by: "Test")
    XCTAssertEqual(Set(saved.map { $0.detail }).count, 2)
    for entry in saved {
      XCTAssertTrue(entry.archived)
      XCTAssertEqual(try Data(contentsOf: XCTUnwrap(db.attachment(for: entry))), bytes)
    }
    XCTAssertEqual(try Data(contentsOf: file), bytes)
    saved[0].archived = false
    saved[1].revision += 2
    XCTAssertThrowsError(try db.saveBatch(saved, by: "Test", note: "undo"))
    XCTAssertTrue(try db.get(saved[0].id).archived)
  }
  func testLargeSnapshot() throws {
    let db = try workspace()
    let tasks = (1...1500).map { Entry(.task, "测试 \($0)") }
    _ = try db.saveBatch(tasks, by: "Test", note: "")
    let reader = try Store(db.home, readOnly: true)
    let start = Date()
    let snapshot = try reader.workspaceRead()
    print("1500 tasks snapshot ms", Date().timeIntervalSince(start) * 1000)
    XCTAssertEqual(snapshot.snapshot.items.count, 1500)
  }
}
