import XCTest

@testable import NavieCore

final class PulseTests: XCTestCase {
  func testFullDayAndLinks() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try Store(root)
    let start = Date().addingTimeInterval(-1)
    let p = try store.save(Entry(.project, "测试项目"), by: "我")
    for i in 0..<81 {
      var e = Entry(.task, String(i))
      e.projectID = p.id
      e.phase = .active
      try store.save(e, by: "Tester")
    }
    let rows = try store.pulses(since: start)
    XCTAssertEqual(try store.snapshot().events.count, 80)
    XCTAssertEqual(rows.count, 82)
    XCTAssertTrue(rows.allSatisfy { $0.project == p.id })
    XCTAssertEqual(rows.filter(\.live).count, 81)
    XCTAssertTrue(try store.pulses(since: Date().addingTimeInterval(60)).isEmpty)
  }
  func testRingOnlyOnCurrentRevision() throws {
    let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    defer { try? FileManager.default.removeItem(at: root) }
    let store = try Store(root)
    var e = Entry(.task, "test")
    e.phase = .active
    e = try store.save(e, by: "A")
    e.phase = .review
    e = try store.save(e, by: "B")
    XCTAssertEqual(try store.pulses(since: .distantPast).filter(\.live).map(\.actor), ["B"])
    _ = try store.prove(e.id, rev: e.revision, actor: "B", kind: "commit", ref: "abc")
    _ = try store.adjudicate(e.id, rev: e.revision + 1, accept: true)
    XCTAssertFalse(try store.pulses(since: .distantPast).contains(where: { $0.live }))
  }
}
