import XCTest

@testable import NavieCore

final class BoardTests: XCTestCase {
  var home: URL!
  var store: Store!
  override func setUpWithError() throws {
    home = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    store = try Store(home)
  }
  override func tearDownWithError() throws {
    store = nil
    try? FileManager.default.removeItem(at: home)
  }
  func testOptionalPostsDoNotTouchRecords() throws {
    XCTAssertNil(try store.workspaceRead().latestMessageSeq)
    let long = String(repeating: "字", count: 800)
    let first = try store.post(actor: "A", body: "随便聊聊", aboutEntry: "不存在的记录")
    let second = try store.post(actor: "B", body: long, after: first.seq)
    XCTAssertEqual(first.seq, 1)
    XCTAssertEqual(second.seq, 2)
    let read = try store.workspaceRead()
    XCTAssertEqual(read.latestMessageSeq, 2)
    XCTAssertEqual(read.messages.count, 2)
    XCTAssertEqual(read.messages.first?.seq, 2)
    XCTAssertEqual(read.messages.first?.truncated, true)
    XCTAssertEqual(read.messages.first?.body.count, 500)
    XCTAssertEqual(try store.message(2)?.body, long)
    XCTAssertNil(try store.message(99))
    XCTAssertTrue(try store.snapshot().events.isEmpty)
    XCTAssertTrue(try store.pulses(since: Date(timeIntervalSince1970: 0)).isEmpty)
    XCTAssertEqual(try store.board(since: 1).map(\.seq), [2])
    XCTAssertEqual(try store.board(actor: "A").map(\.seq), [1])
  }
  func testFreeformLimitsAndAfterCursor() throws {
    XCTAssertThrowsError(try store.post(actor: "", body: "x"))
    XCTAssertThrowsError(try store.post(actor: "A", body: "  \n "))
    XCTAssertThrowsError(try store.post(actor: "A", body: String(repeating: "x", count: 70_000)))
    _ = try store.post(actor: "A", body: "换行\n和 emoji 🎈 都保留")
    XCTAssertEqual(try store.board().first?.body, "换行\n和 emoji 🎈 都保留")
    XCTAssertThrowsError(try store.post(actor: "A", body: "x", after: 0)) { error in
      XCTAssertTrue(error is BoardChanged)
    }
    XCTAssertEqual(try store.board().count, 1)
  }
  func testVersionAndBackupContainMessages() throws {
    XCTAssertEqual(try store.db.run("PRAGMA user_version"), [["3"]])
    _ = try store.post(actor: "A", body: "备份内容")
    let file = try store.backup()
    let snapshot = try Database(file, readOnly: true)
    XCTAssertEqual(try snapshot.run("SELECT body FROM messages"), [["备份内容"]])
    XCTAssertEqual(try snapshot.run("PRAGMA user_version"), [["3"]])
  }
}
