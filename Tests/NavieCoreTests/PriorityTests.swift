import Foundation
import XCTest

@testable import NavieCore

final class PriorityTests: XCTestCase {
  func testLegacyAndRename() throws {
    var old = try Codec.decode(Codec.encode(Entry(.task, "【最高】整合")))
    XCTAssertEqual(old.effectivePriority, .highest)
    XCTAssertEqual(old.displayTitle, "整合")
    XCTAssertEqual(old.title, "【最高】整合")
    old.editTitle("新的标题")
    XCTAssertEqual(old.effectivePriority, .highest)
    old.setPriority(.none)
    XCTAssertEqual(old.title, "新的标题")
    XCTAssertEqual(old.effectivePriority, .none)
    XCTAssertEqual(Entry(.task, "【P1-Step3】标题").displayTitle, "【P1-Step3】标题")
    XCTAssertEqual(Entry(.note, "【高】原文").displayTitle, "【高】原文")
  }

  func testPriorityAndProject() throws {
    let url = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: url) }
    let db = try Store(url)
    let p = try db.save(Entry(.project, "新项目"), by: "我")
    var t = Entry(.task, "检查")
    t.projectID = p.id
    t.setPriority(.highest)
    let first = try db.save(t, by: "我")
    _ = try db.save(Entry(.task, "【中】另一项"), by: "我")
    XCTAssertEqual(try db.workspaceRead().focus.first?.id, first.id)
    XCTAssertEqual(try db.ready().first?.id, first.id)
    XCTAssertEqual(try db.brief(first.id).priority, .highest)
    XCTAssertEqual(try db.projectTitle(for: first), "新项目")
    var draft = first
    draft.setPriority(.low)
    var remote = first
    remote.body = "新内容"
    let saved = try db.save(remote, by: "Tester")
    let merge = DraftMerge(base: first, draft: draft, latest: saved)
    XCTAssertTrue(merge.overlap.isEmpty)
    let result = try db.save(merge.combined(keepLocal: false), by: "我")
    XCTAssertEqual(result.body, "新内容")
    XCTAssertEqual(result.effectivePriority, .low)
    XCTAssertEqual(try db.version(of: first.id, revision: 1)?.effectivePriority, .highest)
    remote.setPriority(.medium)
    XCTAssertTrue(DraftMerge(base: first, draft: draft, latest: remote).overlap.contains(.priority))
    var bad = p
    bad.setPriority(.low)
    XCTAssertThrowsError(try db.save(bad, by: "我"))
  }
}
